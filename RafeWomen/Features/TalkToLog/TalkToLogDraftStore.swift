//
//  TalkToLogDraftStore.swift
//  RafeWomen
//
//  A live plate of independently resolving foods. Every item uses the same
//  text analyzer as typed meals; failed items stay visible but never block a save.
//

import Foundation
import SwiftData
import SwiftUI

struct TalkItem: Identifiable, Equatable {
    enum State: Equatable {
        case analyzing
        case ready(TalkToLogAnalysis.Source)
        case manual
        case failed
    }

    let id: UUID
    var name: String
    var portion: String?
    var food: FoodItem?
    var previous: FoodItem?
    var grams: Double?
    var multiplier: Double = 1
    var state: State
    var generation: Int = 0
    var addedAt: Date

    var statusDescription: String {
        switch state {
        case .analyzing: "analyzing"
        case .ready, .manual: "ready"
        case .failed: "failed"
        }
    }
}

@MainActor
final class TalkToLogDraftStore: ObservableObject {

    enum Phase: Equatable {
        case idle
        case listening
        case thinking
        case speaking
        case paused
        case failed(String)
        case saved
    }

    struct ItemChange: Equatable {
        var itemID: UUID?
        var itemCount: Int
        var status: String
    }

    struct ConfirmResult: Equatable {
        enum Status: Equatable {
            case saved
            case empty
            case saveFailed
            case alreadySaved
        }
        var status: Status
        var mealID: UUID?
        var excluded: [String]
    }

    struct Clarification: Equatable {
        var prompt: String
        var options: [String]
        var itemID: UUID?
    }

    struct RemovedItem: Equatable {
        var item: TalkItem
        var index: Int
    }

    typealias Saver = (Meal) throws -> Void

    @Published private(set) var draft: MealDraft
    @Published private(set) var items: [TalkItem] = []
    @Published private(set) var caption: String = ""
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var inputLevel: Double = 0
    @Published private(set) var outputLevel: Double = 0
    @Published private(set) var clarification: Clarification?
    @Published private(set) var lastRemoved: RemovedItem?
    @Published private(set) var draftStartedAt: Date?

    private let analyzer: TalkToLogAnalyzing
    private let saver: Saver
    private let entryDate: Date?
    private var analysisTasks: [UUID: Task<Void, Never>] = [:]
    private var undoTask: Task<Void, Never>?
    /// Set while a save is running or done, so Save + "خلص" can never store the meal twice.
    private var isConfirming = false
    /// After a reconnect the companion is re-told the plate; any addItem for a food
    /// already on it during this window is treated as a replay, not a new food.
    private var replayGuardUntil: Date?
    /// The slot she picked in the footer; used when the companion saves by voice.
    private var preferredMealType: MealType?
    /// Same food added again this soon is the model repeating itself, not a second serving.
    static let duplicateWindow: TimeInterval = 30

    init(analyzer: TalkToLogAnalyzing, entryDate: Date? = nil, saver: @escaping Saver) {
        self.analyzer = analyzer
        self.entryDate = entryDate
        self.saver = saver
        self.draft = MealDraft(source: .voice)
        self.draft.entryDate = entryDate
    }

    static func live(modelContext: ModelContext, entryDate: Date? = nil) -> TalkToLogDraftStore {
        TalkToLogDraftStore(
            analyzer: TalkToLogLiveAnalyzer(pipeline: AIServiceFactory.makePipeline()),
            entryDate: entryDate,
            saver: { meal in
                try MealReviewView.log(meal, in: modelContext)
            }
        )
    }

    // MARK: - Lifecycle

    func begin() {
        analysisTasks.values.forEach { $0.cancel() }
        analysisTasks.removeAll()
        undoTask?.cancel()
        undoTask = nil
        draft = MealDraft(source: .voice)
        draft.entryDate = entryDate
        items = []
        caption = ""
        inputLevel = 0
        outputLevel = 0
        clarification = nil
        lastRemoved = nil
        draftStartedAt = nil
        isConfirming = false
        replayGuardUntil = nil
        phase = .idle
    }

    /// Called by the session right after it reconnects and re-sends the plate.
    func beginReplayGuard(seconds: TimeInterval = 25) {
        replayGuardUntil = Date().addingTimeInterval(seconds)
    }

    func setPreferredMealType(_ type: MealType) {
        preferredMealType = type
    }

    func setCaption(_ text: String) {
        caption = String(text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(220))
    }

    func appendCaption(_ delta: String) {
        caption = String((caption + delta).suffix(220))
    }

    func setClarification(_ value: Clarification?) {
        clarification = value
        if let value { setCaption(value.prompt) }
    }

    func setPhase(_ newValue: Phase) { phase = newValue }

    func pause() { phase = .paused }
    func resume() { phase = .listening }

    func setLevels(input: Double? = nil, output: Double? = nil) {
        // Small changes are not published: every publish re-renders the whole screen.
        if let input {
            let value = min(max(input, 0), 1)
            if value == 0 || abs(value - inputLevel) >= 0.03 { inputLevel = value }
        }
        if let output {
            let value = min(max(output, 0), 1)
            if value == 0 || abs(value - outputLevel) >= 0.03 { outputLevel = value }
        }
    }

    var hasItems: Bool { !items.isEmpty }
    var isAddingUp: Bool { items.contains { $0.state == .analyzing } }
    var excludedCount: Int { items.filter { $0.state == .failed }.count }

    var savableItems: [FoodItem] {
        items.compactMap { item in
            switch item.state {
            case .ready, .manual: item.food
            case .analyzing, .failed: nil
            }
        }
    }

    // MARK: - Items

    @discardableResult
    func addItem(name: String, portion: String?) -> ItemChange {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return ItemChange(itemID: nil, itemCount: items.count, status: "failed")
        }
        let trimmedPortion = cleanedPortion(portion)
        // Duplicate guard: the live model can repeat a call (interruptions, reconnects).
        let key = RootNorm.key(trimmedName)
        if !key.isEmpty, let index = items.firstIndex(where: { RootNorm.key($0.name) == key }) {
            let existing = items[index]
            let now = Date()
            let isReplay = replayGuardUntil.map { now < $0 } ?? false
            let isRepeat = now.timeIntervalSince(existing.addedAt) < Self.duplicateWindow
            if isReplay || isRepeat {
                let samePortion = trimmedPortion == nil
                    || RootNorm.key(trimmedPortion ?? "") == RootNorm.key(existing.portion ?? "")
                if samePortion || isReplay {
                    return ItemChange(itemID: existing.id, itemCount: items.count, status: "already_added")
                }
                // Same food, new amount, seconds later: she is correcting it.
                return updateItem(id: existing.id.uuidString, portion: trimmedPortion)
            }
        }
        let item = TalkItem(
            id: UUID(), name: trimmedName, portion: trimmedPortion,
            food: nil, previous: nil, grams: nil, state: .analyzing, addedAt: .now
        )
        if draftStartedAt == nil { draftStartedAt = item.addedAt }
        items.append(item)
        recomputeTotals()
        resolve(item.id)
        return ItemChange(itemID: item.id, itemCount: items.count, status: "analyzing")
    }

    @discardableResult
    func updateItem(id: String? = nil, name: String? = nil, portion: String? = nil) -> ItemChange {
        guard let index = indexOfItem(id: id, name: name) else {
            return ItemChange(itemID: nil, itemCount: items.count, status: "failed")
        }
        let itemID = items[index].id
        if let name {
            let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { items[index].name = cleaned }
        }
        if let portion { items[index].portion = cleanedPortion(portion) }
        items[index].previous = items[index].food ?? items[index].previous
        items[index].food = nil
        items[index].state = .analyzing
        draft.userEditedAfterAnalysis = true
        resolve(itemID)
        recomputeTotals()
        return ItemChange(itemID: itemID, itemCount: items.count, status: "analyzing")
    }

    func reanalyze(id: UUID, text: String, multiplier: Double) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let parts = text.split(maxSplits: 1, omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == "،" })
        let name = parts.first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { return }
        let portion: String?
        if parts.count > 1 {
            portion = cleanedPortion(String(parts[1]))
        } else {
            portion = nil
        }
        items[index].name = name
        items[index].portion = portion
        items[index].multiplier = [0.5, 1, 2, 3].contains(multiplier) ? multiplier : 1
        items[index].previous = items[index].food ?? items[index].previous
        items[index].food = nil
        items[index].state = .analyzing
        draft.userEditedAfterAnalysis = true
        resolve(id, fresh: true)
        recomputeTotals()
    }

    func setManualCalories(id: UUID, kcal: Double) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        analysisTasks[id]?.cancel()
        analysisTasks[id] = nil
        items[index].generation += 1
        let old = items[index].food ?? items[index].previous
        let oldCalories = old?.calories ?? 0
        let calories = max(0, kcal)
        let scale = oldCalories > 0 ? calories / oldCalories : 0
        items[index].food = FoodItem(
            id: old?.id ?? UUID(),
            name: items[index].name,
            portionDescription: items[index].portion ?? old?.portionDescription,
            calories: calories,
            proteinGrams: (old?.proteinGrams ?? 0) * scale,
            carbohydrateGrams: (old?.carbohydrateGrams ?? 0) * scale,
            fatGrams: (old?.fatGrams ?? 0) * scale,
            fiberGrams: old?.fiberGrams.map { $0 * scale }
        )
        items[index].previous = nil
        items[index].state = .manual
        draft.userEditedAfterAnalysis = true
        recomputeTotals()
    }

    @discardableResult
    func removeItem(id: String? = nil, name: String? = nil) -> ItemChange {
        guard let index = indexOfItem(id: id, name: name) else {
            return ItemChange(itemID: nil, itemCount: items.count, status: "removed")
        }
        undoTask?.cancel()
        lastRemoved = nil
        var removed = items[index]
        removed.generation += 1
        analysisTasks[removed.id]?.cancel()
        analysisTasks[removed.id] = nil
        items.remove(at: index)
        lastRemoved = RemovedItem(item: removed, index: index)
        draft.userEditedAfterAnalysis = true
        recomputeTotals()

        let removedID = removed.id
        undoTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self, self.lastRemoved?.item.id == removedID else { return }
            self.lastRemoved = nil
        }
        return ItemChange(itemID: removed.id, itemCount: items.count, status: "removed")
    }

    @discardableResult
    func undoRemove() -> Bool {
        guard let removed = lastRemoved else { return false }
        undoTask?.cancel()
        undoTask = nil
        lastRemoved = nil
        let index = min(max(removed.index, 0), items.count)
        items.insert(removed.item, at: index)
        if removed.item.state == .analyzing {
            resolve(removed.item.id)
        }
        recomputeTotals()
        return true
    }

    func retry(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].state == .failed else { return }
        items[index].previous = items[index].food ?? items[index].previous
        items[index].food = nil
        items[index].state = .analyzing
        recomputeTotals()
        resolve(id)
    }

    // MARK: - Confirmation

    func confirm(mealType: MealType? = nil) async -> ConfirmResult {
        // One meal per session: Save tapped twice, or Save + the companion's confirmMeal.
        guard !isConfirming, phase != .saved else {
            return ConfirmResult(status: .alreadySaved, mealID: nil, excluded: [])
        }
        isConfirming = true
        let deadline = Date().addingTimeInterval(4)
        while isAddingUp && Date() < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }

        let excluded = items.filter { $0.state == .failed }.map(\.name)
        let foods = savableItems
        guard !foods.isEmpty else {
            isConfirming = false
            return ConfirmResult(status: .empty, mealID: nil, excluded: excluded)
        }

        // Totals come only from what is saved. recomputeTotals() also counts the old
        // numbers of items still re-analyzing, which would not match the saved items.
        let totals = TalkToLogNutrition.totals(of: foods)
        draft.items = foods
        draft.calories = totals.calories
        draft.proteinGrams = totals.protein
        draft.carbohydrateGrams = totals.carbohydrates
        draft.fatGrams = totals.fat
        draft.fiberGrams = totals.fiber
        draft.mealType = mealType ?? preferredMealType ?? MealDraft.guessedMealType(for: entryDate ?? .now)
        draft.title = Self.title(for: foods, mealType: draft.mealType)
        draft.entryDate = entryDate
        draft.source = .voice
        draft.analysisStatus = analysisStatus

        do {
            let meal = draft.makeMeal()
            try saver(meal)
            phase = .saved
            return ConfirmResult(status: .saved, mealID: meal.id, excluded: excluded)
        } catch {
            isConfirming = false
            return ConfirmResult(status: .saveFailed, mealID: nil, excluded: excluded)
        }
    }

    // MARK: - Resolution

    private func resolve(_ id: UUID, fresh: Bool = false) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        analysisTasks[id]?.cancel()
        items[index].generation += 1
        let generation = items[index].generation
        let name = items[index].name
        let portion = items[index].portion
        let multiplier = items[index].multiplier
        let analyzer = self.analyzer

        analysisTasks[id] = Task { [weak self, analyzer] in
            var resolved: TalkToLogAnalysis?
            for attempt in 0..<2 {
                do {
                    // A fresh first attempt; the retry may use the cache/pantry so an
                    // offline Re-analyze still lands on a number instead of failing.
                    resolved = try await analyzer.analyze(name: name, portion: portion, fresh: fresh && attempt == 0)
                    break
                } catch {
                    guard attempt == 0 else { break }
                    do {
                        try await Task.sleep(nanoseconds: 1_200_000_000)
                    } catch {
                        return
                    }
                }
            }
            guard !Task.isCancelled, let self,
                  let currentIndex = self.items.firstIndex(where: { $0.id == id }),
                  self.items[currentIndex].generation == generation else { return }
            self.analysisTasks[id] = nil
            if let resolved {
                self.items[currentIndex].food = Self.scaled(resolved.item, by: multiplier)
                self.items[currentIndex].grams = resolved.grams.map { $0 * multiplier }
                self.items[currentIndex].previous = nil
                self.items[currentIndex].state = .ready(resolved.source)
            } else {
                self.items[currentIndex].state = .failed
            }
            self.recomputeTotals()
        }
    }

    private var analysisStatus: AnalysisStatus {
        items.contains { item in
            if case .ready(.model) = item.state { return true }
            if case .ready(.cache) = item.state { return true }
            return false
        } ? .analyzed : .notAnalyzed
    }

    private func recomputeTotals() {
        let counted = items.compactMap { item -> FoodItem? in
            switch item.state {
            case .ready, .manual: item.food
            case .analyzing: item.previous
            case .failed: nil
            }
        }
        draft.items = counted
        let totals = TalkToLogNutrition.totals(of: counted)
        draft.calories = totals.calories
        draft.proteinGrams = totals.protein
        draft.carbohydrateGrams = totals.carbohydrates
        draft.fatGrams = totals.fat
        draft.fiberGrams = totals.fiber
    }

    private func indexOfItem(id: String?, name: String?) -> Int? {
        if let id, let uuid = UUID(uuidString: id),
           let index = items.firstIndex(where: { $0.id == uuid }) {
            return index
        }
        guard let name else { return nil }
        let key = RootNorm.key(name)
        guard !key.isEmpty else { return nil }
        return items.firstIndex { RootNorm.key($0.name) == key }
    }

    private func cleanedPortion(_ value: String?) -> String? {
        guard let value else { return nil }
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func scaled(_ food: FoodItem, by multiplier: Double) -> FoodItem {
        FoodItem(
            id: food.id,
            name: food.name,
            portionDescription: food.portionDescription,
            calories: food.calories * multiplier,
            proteinGrams: food.proteinGrams * multiplier,
            carbohydrateGrams: food.carbohydrateGrams * multiplier,
            fatGrams: food.fatGrams * multiplier,
            fiberGrams: food.fiberGrams.map { $0 * multiplier }
        )
    }

    static func title(for items: [FoodItem], mealType: MealType) -> String {
        let names = items
            .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = names.first else { return mealType.title }
        if names.count == 1 { return first }
        if names.count == 2 { return "\(first) + \(names[1])" }
        return "\(first) + \(names.count - 1) more"
    }
}
