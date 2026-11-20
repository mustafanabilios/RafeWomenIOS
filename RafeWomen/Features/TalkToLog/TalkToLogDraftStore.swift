//
//  TalkToLogDraftStore.swift
//  RafeWomen
//
//  The live meal she is building by talking. Tools mutate this store; the
//  sheet in PART 2 observes it. Totals are always the sum of the resolved
//  items, and an item Rafe cannot resolve is kept but never given invented
//  numbers — it blocks the save until the companion sorts it out.
//

import Foundation
import SwiftData
import SwiftUI

@MainActor
final class TalkToLogDraftStore: ObservableObject {

    enum Phase: Equatable {
        case idle
        case listening
        case speaking
        case failed(String)
        case saved
    }

    /// What one tool call did to the draft.
    struct ItemChange: Equatable {
        var resolved: Bool
        var itemID: UUID?
        var itemCount: Int
    }

    struct ConfirmResult: Equatable {
        enum Status: Equatable {
            case saved
            case needsResolution
            case empty
            case saveFailed
        }
        var status: Status
        var mealID: UUID?
        var unresolved: [String]
    }

    typealias Saver = (Meal) throws -> Void

    @Published private(set) var draft: MealDraft
    @Published private(set) var caption: String = ""
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var inputLevel: Double = 0
    @Published private(set) var outputLevel: Double = 0
    /// Items Rafe could not resolve. They are shown, never numbered.
    @Published private(set) var unresolvedItemIDs: Set<UUID> = []

    private let saver: Saver
    private let pantryProvider: () -> [Meal]
    private let entryDate: Date?
    private var itemSources: [UUID: TalkToLogNutritionSource] = [:]

    init(
        entryDate: Date? = nil,
        pantryProvider: @escaping () -> [Meal] = { [] },
        saver: @escaping Saver
    ) {
        self.entryDate = entryDate
        self.pantryProvider = pantryProvider
        self.saver = saver
        self.draft = MealDraft(source: .voice)
        self.draft.entryDate = entryDate
    }

    /// The real saver: the same repository call and the same meal-logged
    /// notification the review screen posts.
    static func live(modelContext: ModelContext, entryDate: Date? = nil) -> TalkToLogDraftStore {
        TalkToLogDraftStore(
            entryDate: entryDate,
            pantryProvider: {
                (try? MealRepository(modelContext: modelContext).savedMeals()) ?? []
            },
            saver: { meal in
                try MealReviewView.log(meal, in: modelContext)
            }
        )
    }

    // MARK: - Lifecycle

    /// A fresh conversation. Nothing is carried over from an earlier one.
    func begin() {
        draft = MealDraft(source: .voice)
        draft.entryDate = entryDate
        itemSources = [:]
        unresolvedItemIDs = []
        caption = ""
        inputLevel = 0
        outputLevel = 0
        phase = .listening
    }

    func setCaption(_ text: String) {
        caption = String(text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(220))
    }

    func appendCaption(_ delta: String) {
        let combined = caption + delta
        caption = String(combined.suffix(220))
    }

    func setPhase(_ newValue: Phase) {
        phase = newValue
    }

    func setLevels(input: Double? = nil, output: Double? = nil) {
        if let input { inputLevel = min(max(input, 0), 1) }
        if let output { outputLevel = min(max(output, 0), 1) }
    }

    var hasItems: Bool { !draft.items.isEmpty }
    var hasUnresolvedItems: Bool { !unresolvedItemIDs.isEmpty }

    // MARK: - Tools

    func addItem(name: String, portion: String?) -> ItemChange {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ItemChange(resolved: false, itemID: nil, itemCount: draft.items.count)
        }
        let spokenPortion = portion?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let resolved = TalkToLogNutrition.resolve(
            name: trimmed,
            portion: spokenPortion,
            pantry: pantryProvider()
        ) {
            draft.items.append(resolved.item)
            itemSources[resolved.item.id] = resolved.source
            recomputeTotals()
            return ItemChange(resolved: true, itemID: resolved.item.id, itemCount: draft.items.count)
        }

        let placeholder = FoodItem(
            name: trimmed,
            portionDescription: spokenPortion,
            calories: 0,
            proteinGrams: 0,
            carbohydrateGrams: 0,
            fatGrams: 0
        )
        draft.items.append(placeholder)
        unresolvedItemIDs.insert(placeholder.id)
        recomputeTotals()
        return ItemChange(resolved: false, itemID: placeholder.id, itemCount: draft.items.count)
    }

    @discardableResult
    func updateItem(id: String? = nil, name: String? = nil, portion: String? = nil) -> ItemChange {
        guard let index = indexOfItem(id: id, name: name) else {
            return ItemChange(resolved: false, itemID: nil, itemCount: draft.items.count)
        }
        let current = draft.items[index]
        let spokenName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let newName = (spokenName?.isEmpty == false ? spokenName! : current.name)
        let spokenPortion = portion?.trimmingCharacters(in: .whitespacesAndNewlines)
        let newPortion = spokenPortion?.isEmpty == false ? spokenPortion : current.portionDescription

        draft.userEditedAfterAnalysis = true

        if let resolved = TalkToLogNutrition.resolve(
            name: newName,
            portion: newPortion,
            pantry: pantryProvider()
        ) {
            var item = resolved.item
            item.id = current.id
            draft.items[index] = item
            itemSources[current.id] = resolved.source
            unresolvedItemIDs.remove(current.id)
        } else {
            var item = current
            item.name = newName
            item.portionDescription = newPortion
            item.calories = 0
            item.proteinGrams = 0
            item.carbohydrateGrams = 0
            item.fatGrams = 0
            item.fiberGrams = nil
            draft.items[index] = item
            itemSources[current.id] = nil
            unresolvedItemIDs.insert(current.id)
        }

        recomputeTotals()
        return ItemChange(
            resolved: !unresolvedItemIDs.contains(current.id),
            itemID: current.id,
            itemCount: draft.items.count
        )
    }

    @discardableResult
    func removeItem(id: String? = nil, name: String? = nil) -> ItemChange {
        guard let index = indexOfItem(id: id, name: name) else {
            return ItemChange(resolved: true, itemID: nil, itemCount: draft.items.count)
        }
        let removed = draft.items.remove(at: index)
        itemSources[removed.id] = nil
        unresolvedItemIDs.remove(removed.id)
        draft.userEditedAfterAnalysis = true
        recomputeTotals()
        return ItemChange(resolved: true, itemID: removed.id, itemCount: draft.items.count)
    }

    /// Builds and stores the meal. Only a fully resolved draft may save, so a
    /// meal can never be stored with invented or missing numbers.
    func confirm(mealType: MealType? = nil) -> ConfirmResult {
        guard !draft.items.isEmpty else {
            return ConfirmResult(status: .empty, mealID: nil, unresolved: [])
        }
        let unresolved = draft.items
            .filter { unresolvedItemIDs.contains($0.id) }
            .map(\.name)
        guard unresolved.isEmpty else {
            return ConfirmResult(status: .needsResolution, mealID: nil, unresolved: unresolved)
        }

        recomputeTotals()
        draft.mealType = mealType ?? MealDraft.guessedMealType(for: entryDate ?? .now)
        draft.title = Self.title(for: draft.items, mealType: draft.mealType)
        draft.entryDate = entryDate
        draft.source = .voice
        draft.analysisStatus = analysisStatus

        do {
            let meal = draft.makeMeal()
            try saver(meal)
            phase = .saved
            return ConfirmResult(status: .saved, mealID: meal.id, unresolved: [])
        } catch {
            return ConfirmResult(status: .saveFailed, mealID: nil, unresolved: [])
        }
    }

    // MARK: - Internals

    /// Honest status: a meal built from her own saved servings was never
    /// analysed by a model, so it is not marked analyzed.
    private var analysisStatus: AnalysisStatus {
        itemSources.values.contains(.localMatch) ? .analyzed : .notAnalyzed
    }

    private func recomputeTotals() {
        let totals = TalkToLogNutrition.totals(of: draft.items)
        draft.calories = totals.calories
        draft.proteinGrams = totals.protein
        draft.carbohydrateGrams = totals.carbohydrates
        draft.fatGrams = totals.fat
        draft.fiberGrams = totals.fiber
    }

    private func indexOfItem(id: String?, name: String?) -> Int? {
        if let id, let uuid = UUID(uuidString: id),
           let index = draft.items.firstIndex(where: { $0.id == uuid }) {
            return index
        }
        guard let name else { return nil }
        let key = RootNorm.key(name)
        guard key.count >= 2 else { return nil }
        if let index = draft.items.firstIndex(where: { RootNorm.key($0.name) == key }) {
            return index
        }
        return draft.items.firstIndex { item in
            let itemKey = RootNorm.key(item.name)
            guard itemKey.count >= 3 else { return false }
            return itemKey.contains(key) || key.contains(itemKey)
        }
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
