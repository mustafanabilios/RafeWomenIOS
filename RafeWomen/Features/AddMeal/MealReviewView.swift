//
//  MealReviewView.swift
//  RafeWomen
//
//  The single review screen every input method converges into. The
//  analysis is shown as an editable suggestion — changing any field
//  marks the meal as user-edited, and nothing is saved until the user
//  confirms here. When the entry was opened for a past day, the target
//  day is stated explicitly so the save destination is never a surprise.
//

import SwiftUI
import SwiftData
import UIKit

struct MealReviewView: View {

    @State private var draft: MealDraft
    @State private var base: ServingBase
    @State private var multiplier: Double
    @State private var servingEntranceActive = false
    /// Each food as it was before she touched its amount.
    @State private var originals: [FoodItem.ID: FoodItem] = [:]
    /// The food she just took out, and where it stood.
    @State private var takenOut: (food: FoodItem, index: Int)?
    @State private var askTask: Task<Void, Never>?
    @State private var isAskingAgain = false
    @State private var stillNoAnswer = false
    #if DEBUG
    @State private var showRoutingTrace = false
    @State private var routingTraceText = ""
    #endif
    var onSave: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.rafeStage) private var stage
    @ObservedObject private var gk = Gatekeeper.shared

    init(initialDraft: MealDraft, onSave: @escaping () -> Void) {
        let initialMultiplier = ServingMath.steps[ServingMath.index(initialDraft.servingMultiplier)]
        _draft = State(initialValue: initialDraft)
        _multiplier = State(initialValue: initialMultiplier)
        _base = State(initialValue: ServingBase(draft: initialDraft, multiplier: initialMultiplier))
        self.onSave = onSave
    }

    private struct ServingBase {
        var calories: Int
        var protein: Int
        var carbohydrates: Int
        var fat: Int
        var fiber: Int?

        init(draft: MealDraft, multiplier: Double) {
            let safeMultiplier = multiplier.isFinite && multiplier > 0 ? multiplier : 1
            calories = Int((draft.calories / safeMultiplier).rounded())
            protein = Int((draft.proteinGrams / safeMultiplier).rounded())
            carbohydrates = Int((draft.carbohydrateGrams / safeMultiplier).rounded())
            fat = Int((draft.fatGrams / safeMultiplier).rounded())
            fiber = draft.fiberGrams.map { Int(($0 / safeMultiplier).rounded()) }
        }

        init(analysis: MealAnalysisResult) {
            calories = Int(analysis.calories.rounded())
            protein = Int(analysis.proteinGrams.rounded())
            carbohydrates = Int(analysis.carbohydrateGrams.rounded())
            fat = Int(analysis.fatGrams.rounded())
            fiber = analysis.fiberGrams.map { Int($0.rounded()) }
        }
    }

    private var scaledCalories: Int { ServingMath.scaled(base.calories, multiplier) }
    private var scaledProtein: Int { ServingMath.scaled(base.protein, multiplier) }
    private var scaledCarbohydrates: Int { ServingMath.scaled(base.carbohydrates, multiplier) }
    private var scaledFat: Int { ServingMath.scaled(base.fat, multiplier) }
    private var scaledFiber: Double? { base.fiber.map { Double(ServingMath.scaled($0, multiplier)) } }

    private var scaledItems: [FoodItem] {
        draft.items.map { item in
            var scaled = item
            if multiplier != 1, let portion = item.portionDescription, !portion.isEmpty {
                scaled.portionDescription = FoodAmount(portion).times(multiplier).text
            }
            scaled.calories = Double(ServingMath.scaled(Int(item.calories.rounded()), multiplier))
            scaled.proteinGrams = Double(ServingMath.scaled(Int(item.proteinGrams.rounded()), multiplier))
            scaled.carbohydrateGrams = Double(ServingMath.scaled(Int(item.carbohydrateGrams.rounded()), multiplier))
            scaled.fatGrams = Double(ServingMath.scaled(Int(item.fatGrams.rounded()), multiplier))
            scaled.fiberGrams = item.fiberGrams.map { Double(ServingMath.scaled(Int($0.rounded()), multiplier)) }
            return scaled
        }
    }

    private var draftForCurrentServing: MealDraft {
        var result = draft
        result.calories = Double(scaledCalories)
        result.proteinGrams = Double(scaledProtein)
        result.carbohydrateGrams = Double(scaledCarbohydrates)
        result.fatGrams = Double(scaledFat)
        result.fiberGrams = scaledFiber
        result.servingMultiplier = multiplier
        return result
    }

    private var draftForBaseServing: MealDraft {
        var result = draft
        result.calories = Double(base.calories)
        result.proteinGrams = Double(base.protein)
        result.carbohydrateGrams = Double(base.carbohydrates)
        result.fatGrams = Double(base.fat)
        result.fiberGrams = base.fiber.map(Double.init)
        result.servingMultiplier = 1
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: stage.sectionGap) {
                    RafeSectionHeader(
                        title: "Review your meal",
                        subtitle: stage.isShort
                            ? "Everything below is editable."
                            : "Everything below is editable — you know your meal best."
                    )

                    if draft.isRoughGuess {
                        roughCard
                    } else if draft.analysisStatus == .analyzed {
                        statusCard
                    } else {
                        statusRow
                    }

                    if let entryDate = draft.entryDate {
                        RafeInfoNote(
                            iconName: "calendar",
                            text: "This meal will be logged for \(entryDate.formatted(date: .long, time: .omitted))."
                        )
                    }

                    if draft.analysisStatus != .analyzed, let summary = draft.analysisSummary {
                        RafeInfoNote(iconName: "sparkles", text: summary)
                    }

                    if !draft.items.isEmpty {
                        MealBreakdownView(
                            items: scaledItems,
                            totalCalories: Double(scaledCalories),
                            proteinGrams: Double(scaledProtein),
                            carbohydrateGrams: Double(scaledCarbohydrates),
                            fatGrams: Double(scaledFat),
                            onStep: step,
                            onTakeOut: takeOut,
                            takenOut: takenOut?.food.name,
                            onPutBack: putBack
                        )
                        .id(draft.analysisRefreshToken)
                        .transition(.opacity)
                    }

                    ServingSizeCard(
                        multiplier: $multiplier,
                        baseKcal: base.calories,
                        referenceDescription: servingReferenceDescription,
                        referenceKcalLabel: servingReferenceKcalLabel,
                        referenceKind: servingReferenceKind,
                        onEntranceChange: { servingEntranceActive = $0 }
                    )

                    SectionDivider(variant: .review)
                    fields
                    SectionDivider(variant: .review)

                    RafeInfoNote(
                        iconName: "leaf",
                        text: "Estimates are educational, not medical advice. Your edits are kept."
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.top, stage.sectionGap - RafeSpacing.xs)
                .padding(.bottom, RafeSpacing.l)
            }

            HStack(alignment: .center, spacing: RafeSpacing.s) {
                SaveToPantryButton(
                    isSaved: MealRepository(modelContext: modelContext).isSaved(draftForCurrentServing),
                    onSave: {
                        gk.gated(.savedMeals) {
                            do {
                                try MealRepository(modelContext: modelContext).saveToPantry(
                                    draftForBaseServing, countSlot: !gk.premium
                                )
                            }
                            catch { }
                        }
                    },
                    onRelease: {
                        let repository = MealRepository(modelContext: modelContext)
                        guard let saved = repository.savedMeal(matching: draft) else { return }
                        do {
                            if try repository.releaseFromPantry(saved) {
                                gk.releaseSavedMealSlot()
                            }
                        } catch { }
                    }
                )
                .disabled(!canSave)
                Spacer(minLength: 0)
                RafePrimaryButton(title: "Save meal", iconName: "checkmark") {
                    save()
                }
                .disabled(!canSave)
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.bottom, RafeSpacing.m)
        }
        #if DEBUG
        .task {
            // The check saves a meal too, to see the day take it in.
            guard RafeRehearsal.screen == .saving else { return }
            try? await Task.sleep(for: .seconds(1))
            save()
        }
        #endif
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RafeColor.background.ignoresSafeArea())
        .onChange(of: multiplier) { _, _ in
            synchronizeDraftNumbers()
        }
        .onChange(of: draft) { previous, updated in
            // A producer refresh and the card's entrance motion are not user edits.
            guard previous.analysisRefreshToken == updated.analysisRefreshToken,
                  !servingEntranceActive else { return }
            if updated.analysisStatus == .analyzed {
                draft.userEditedAfterAnalysis = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeAnalysisRefined)
            .receive(on: DispatchQueue.main)) { notification in
                guard let published = notification.object as? AnalysisRefinement else { return }
                let update = AnalysisRefinementStore.shared.take(published.id) ?? published
                applyRefinement(update)
            }
        .onAppear { consumePendingRefinement() }
        .onDisappear { askTask?.cancel() }
        .glimpsedOnHome(draftForCurrentServing, from: .review)
        #if DEBUG
        .alert("Routing trace", isPresented: $showRoutingTrace) {
            Button("Copy") { UIPasteboard.general.string = routingTraceText }
            Button("Done", role: .cancel) {}
        } message: {
            Text(routingTraceText)
                .font(.system(.footnote, design: .monospaced))
        }
        #endif
    }

    private func consumePendingRefinement() {
        guard let id = draft.analysisRefinementID,
              let update = AnalysisRefinementStore.shared.take(id) else { return }
        applyRefinement(update)
    }

    private func applyRefinement(_ update: AnalysisRefinement) {
        guard update.id == draft.analysisRefinementID, !draft.userEditedAfterAnalysis else { return }
        show(update.analysis)
    }

    /// Rafe's answer in place of what is on the page.
    private func show(_ analysis: MealAnalysisResult) {
        base = ServingBase(analysis: analysis)
        originals = [:]
        takenOut = nil
        var refreshed = draft
        refreshed.title = analysis.title
        refreshed.calories = analysis.calories
        refreshed.proteinGrams = analysis.proteinGrams
        refreshed.carbohydrateGrams = analysis.carbohydrateGrams
        refreshed.fatGrams = analysis.fatGrams
        refreshed.fiberGrams = analysis.fiberGrams
        refreshed.analysisSummary = analysis.summary
        refreshed.analysisConfidence = analysis.confidence
        refreshed.analysisIsModelGenerated = analysis.isModelGenerated ?? false
        refreshed.analysisStatus = analysis.status
        refreshed.analysisRefinementID = nil
        refreshed.isRoughGuess = false
        refreshed.wordsToAskAgain = nil
        refreshed.userEditedAfterAnalysis = false
        refreshed.analysisRefreshToken = UUID()

        var previousItems = draft.items
        refreshed.items = analysis.items.map { incoming in
            var item = incoming
            if let index = previousItems.firstIndex(where: { RootNorm.key($0.name) == RootNorm.key(incoming.name) }) {
                item.id = previousItems.remove(at: index).id
            }
            return item
        }
        withAnimation(.smooth(duration: 0.25)) {
            draft = refreshed
            synchronizeDraftNumbers()
        }
    }

    // MARK: - One food at a time

    private func step(_ id: FoodItem.ID, more: Bool) {
        guard let index = draft.items.firstIndex(where: { $0.id == id }) else { return }
        let food = draft.items[index]
        let amount = FoodAmount(food.portionDescription)
        guard let next = more ? amount.more : amount.less else { return }
        let original = originals[id] ?? food
        originals[id] = original
        var foods = draft.items
        foods[index] = PlateMath.food(original, at: next)
        takenOut = nil
        RafeFeedback.haptic(.selection)
        replaceFoods(with: foods)
    }

    private func takeOut(_ id: FoodItem.ID) {
        guard draft.items.count > 1, let index = draft.items.firstIndex(where: { $0.id == id }) else { return }
        var foods = draft.items
        takenOut = (foods.remove(at: index), index)
        RafeFeedback.haptic(.light(0.8))
        replaceFoods(with: foods)
    }

    private func putBack() {
        guard let (food, index) = takenOut else { return }
        var foods = draft.items
        foods.insert(food, at: min(index, foods.count))
        takenOut = nil
        RafeFeedback.haptic(.light(0.8))
        replaceFoods(with: foods)
    }

    /// The foods changed, so the meal's totals follow, at one serving.
    private func replaceFoods(with foods: [FoodItem]) {
        let before = draft.items
        func follow(_ current: Int, _ part: (FoodItem) -> Double) -> Int {
            PlateMath.total(current, before: before.map(part), after: foods.map(part))
        }
        base.calories = follow(base.calories, \.calories)
        base.protein = follow(base.protein, \.proteinGrams)
        base.carbohydrates = follow(base.carbohydrates, \.carbohydrateGrams)
        base.fat = follow(base.fat, \.fatGrams)
        if let fiber = base.fiber {
            base.fiber = follow(fiber) { $0.fiberGrams ?? 0 }
        }
        let joined = { (list: [FoodItem]) in list.map(\.name).joined(separator: " + ") }
        withAnimation(.snappy(duration: 0.25)) {
            // A title that only lists the foods goes on listing them.
            if draft.title == joined(before) { draft.title = joined(foods) }
            draft.items = foods
            synchronizeDraftNumbers()
        }
    }

    // MARK: - Asking again

    private func askAgain() {
        guard !isAskingAgain, let words = draft.wordsToAskAgain else { return }
        isAskingAgain = true
        stillNoAnswer = false
        askTask = Task {
            do {
                let analysis = try await AIServiceFactory.makePipeline().analyzeMealText(words, options: .askAgain)
                guard !Task.isCancelled else { return }
                RafeFeedback.haptic(.success)
                show(analysis)
            } catch {
                guard !Task.isCancelled else { return }
                RafeFeedback.haptic(.warning)
                withAnimation(.smooth(duration: 0.25)) { stillNoAnswer = true }
            }
            isAskingAgain = false
        }
    }

    private var servingReferenceDescription: String {
        if draft.imageLocalIdentifier != nil {
            return "The photo showed a full plate — tell Rafe what yours was."
        }
        if draft.analysisStatus == .analyzed {
            return "Rafe's estimate starts with one serving — tell Rafe how much you had."
        }
        return "One serving is a starting point — tell Rafe how much you had."
    }

    private var servingReferenceKcalLabel: String {
        if draft.imageLocalIdentifier != nil { return "in the photo" }
        return draft.analysisStatus == .analyzed ? "in the estimate" : "per serving"
    }

    private var servingReferenceKind: String {
        if draft.imageLocalIdentifier != nil { return "photo" }
        if draft.analysisStatus == .analyzed { return "the estimate" }
        return draft.source == .saved ? "your saved serving" : "your entry"
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && scaledCalories > 0
    }

    // MARK: - Sections

    private var statusRow: some View {
        HStack(spacing: RafeSpacing.m) {
            AnalysisStatusBadge(status: draft.analysisStatus)
                #if DEBUG
                .onLongPressGesture(minimumDuration: 0.55) {
                    guard draft.analysisStatus == .analyzed else { return }
                    routingTraceText = AnalysisPipeline.lastRoutingTraceJSON() ?? "No routing trace is stored yet."
                    showRoutingTrace = true
                }
                #endif
            Spacer(minLength: 0)
            if let identifier = draft.imageLocalIdentifier {
                MealPhotoThumbnail(identifier: identifier)
            }
        }
    }

    private var statusCard: some View {
        HStack(alignment: .top, spacing: 12) {
            // أيقونة صغيرة
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .padding(.top, 2)

            // المحتوى
            VStack(alignment: .leading, spacing: 4) {
                Text("Analyzed estimate")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)

                Text(draft.analysisSummary ?? "Estimated from familiar pantry foods — review portions and adjust what feels right.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
            if let identifier = draft.imageLocalIdentifier {
                MealPhotoThumbnail(identifier: identifier)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.rafeBrand.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.rafeBrand.opacity(0.15), lineWidth: 1)
        )
        #if DEBUG
        .onLongPressGesture(minimumDuration: 0.55) {
            routingTraceText = AnalysisPipeline.lastRoutingTraceJSON() ?? "No routing trace is stored yet."
            showRoutingTrace = true
        }
        #endif
    }

    /// Nobody answered. She sees that this is a guess, and one tap asks again.
    private var roughCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.onPetal)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text("A rough guess for now")
                        .font(.rafeBody.weight(.semibold))
                    Text(stillNoAnswer
                         ? "Still no answer. Change the amounts below, or try once more in a moment."
                         : "Rafe couldn't reach its analyst. \(draft.analysisSummary ?? "")")
                        .font(.rafeFootnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.onPetal)
                Spacer(minLength: 0)
            }
            if draft.wordsToAskAgain != nil {
                Button(action: askAgain) {
                    HStack(spacing: 8) {
                        if isAskingAgain {
                            ProgressView().tint(Theme.onPrimary)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(isAskingAgain ? "Asking…" : "Try again")
                    }
                    .font(.rafeBody.weight(.semibold))
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(Theme.primaryFill))
                    .contentShape(Capsule())
                }
                .buttonStyle(.rafePress)
                .disabled(isAskingAgain)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.petal.opacity(0.45))
        )
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            RafeField(label: "Title") {
                TextField("What was it?", text: $draft.title)
                    .font(.rafeBody)
            }

            VStack(alignment: .leading, spacing: RafeSpacing.xs) {
                Text("Meal type")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                Picker("Meal type", selection: $draft.mealType) {
                    ForEach(MealType.allCases) { type in
                        Text(type.title).tag(type)
                    }
                }
                .pickerStyle(.segmented)
            }

            RafeMealNumberField(
                label: "Calories",
                value: servingBinding(\.calories, draftValue: $draft.calories),
                suffix: "kcal"
            )

            HStack(spacing: RafeSpacing.m) {
                RafeMealNumberField(
                    label: "Protein",
                    value: servingBinding(\.protein, draftValue: $draft.proteinGrams),
                    suffix: "g"
                )
                RafeMealNumberField(
                    label: "Carbs",
                    value: servingBinding(\.carbohydrates, draftValue: $draft.carbohydrateGrams),
                    suffix: "g"
                )
                RafeMealNumberField(
                    label: "Fat",
                    value: servingBinding(\.fat, draftValue: $draft.fatGrams),
                    suffix: "g"
                )
            }

            RafeField(label: "Notes") {
                TextField("Anything worth remembering (optional)", text: $draft.notes, axis: .vertical)
                    .font(.rafeBody)
                    .lineLimit(2...4)
            }
        }
        .padding(RafeSpacing.m)
        .background(RafeColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(RafeColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
    }

    private func servingBinding(
        _ keyPath: WritableKeyPath<ServingBase, Int>,
        draftValue: Binding<Double>
    ) -> Binding<Double> {
        Binding(
            get: { Double(ServingMath.scaled(base[keyPath: keyPath], multiplier)) },
            set: { editedValue in
                base[keyPath: keyPath] = ServingMath.base(
                    fromEdited: Int(editedValue.rounded()), multiplier
                )
                draftValue.wrappedValue = Double(ServingMath.scaled(base[keyPath: keyPath], multiplier))
            }
        )
    }

    private func synchronizeDraftNumbers() {
        draft.calories = Double(scaledCalories)
        draft.proteinGrams = Double(scaledProtein)
        draft.carbohydrateGrams = Double(scaledCarbohydrates)
        draft.fatGrams = Double(scaledFat)
        draft.fiberGrams = scaledFiber
        draft.servingMultiplier = multiplier
    }

    // MARK: - Save

    /// One-tap logging from Add meal's answer card (layout B): the same save
    /// as this screen's at the analyzed serving, with the same donation.
    static func quickLog(_ draft: MealDraft, in modelContext: ModelContext) throws {
        let meal = draft.makeMeal()
        try log(meal, in: modelContext)
        DonationService.recordModelMeal(meal: meal, draft: draft)
    }

    static func log(_ meal: Meal, in modelContext: ModelContext) throws {
        try MealRepository(modelContext: modelContext).add(meal)
        MealGlimpse.shared.land()
        NotificationCenter.default.post(name: .rafeMealLogged, object: meal.id)
        AddMealSession.mealLogged(source: meal.source)
    }

    private func save() {
        let savedDraft = draftForCurrentServing
        do {
            let meal = savedDraft.makeMeal()
            try Self.log(meal, in: modelContext)
            RafeFeedback.moment(.light(0.8), .save)
            rememberBarcodeMeal(using: savedDraft)
            DonationService.recordModelMeal(meal: meal, draft: savedDraft)
        } catch {
            // Persistence failures surface through the disabled save
            // state staying available; the draft is not lost.
        }
        onSave()
    }

    private func rememberBarcodeMeal(using savedDraft: MealDraft) {
        guard let code = savedDraft.barcodeCode else { return }
        let itemGrams = savedDraft.items.compactMap { item in
            item.portionDescription.flatMap { RootNorm.grams(in: $0) }
        }.reduce(0, +)
        let grams = RootNorm.grams(in: savedDraft.notes)
            ?? RootNorm.grams(in: savedDraft.title)
            ?? savedDraft.barcodeGrams
            ?? (itemGrams > 0 ? itemGrams : 100)
        guard grams > 0, grams.isFinite else { return }
        BarcodeMemory.remember(code, .init(
            name: savedDraft.title,
            kcalPer100: savedDraft.calories * 100 / grams,
            p: savedDraft.proteinGrams * 100 / grams,
            c: savedDraft.carbohydrateGrams * 100 / grams,
            f: savedDraft.fatGrams * 100 / grams,
            grams: grams
        ))
    }
}

// MARK: - Status badge

struct AnalysisStatusBadge: View {
    let status: AnalysisStatus

    private var title: String {
        switch status {
        case .analyzed: return "Analyzed estimate"
        case .analyzing: return "Analyzing…"
        case .notAnalyzed: return "Added by you"
        case .failed: return "Analysis failed"
        }
    }

    private var iconName: String {
        switch status {
        case .analyzed: return "sparkles"
        case .analyzing: return "hourglass"
        case .notAnalyzed: return "pencil.line"
        case .failed: return "exclamationmark.triangle"
        }
    }

    private var foreground: Color {
        switch status {
        case .analyzed: return Theme.accent
        case .analyzing, .notAnalyzed: return Theme.textSecondary
        case .failed: return Theme.onBerry
        }
    }

    private var background: Color {
        switch status {
        case .failed: return Theme.berryAlert
        default: return Theme.surfaceInset
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: iconName)
                .font(.caption.weight(.semibold))
            Text(title)
                .font(.rafeFootnote.weight(.semibold))
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, RafeSpacing.m)
        .padding(.vertical, 7)
        .background(background)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(RafeColor.border.opacity(0.6), lineWidth: 1))
        .accessibilityLabel(Text(title))
    }
}

// MARK: - Photo thumbnail

private struct MealPhotoThumbnail: View {
    let identifier: String

    var body: some View {
        if let image = UIImage(contentsOfFile: ImageStorageService().url(for: identifier).path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(RafeColor.border, lineWidth: 1)
                )
                .accessibilityLabel(Text("Meal photo, stored on this device"))
        }
    }
}

// MARK: - Fields

struct RafeField<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.xs) {
            Text(label)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
            content()
        }
    }
}

struct RafeMealNumberField: View {
    let label: String
    @Binding var value: Double
    var suffix: String = ""

    var body: some View {
        RafeField(label: label) {
            HStack(spacing: RafeSpacing.xs) {
                TextField("0", value: $value, format: .number)
                    .font(.rafeHeadline)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .keyboardType(.decimalPad)
                if !suffix.isEmpty {
                    Text(suffix)
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }
            }
            .padding(.horizontal, RafeSpacing.m)
            .padding(.vertical, RafeSpacing.s)
            .background(RafeColor.background)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(RafeColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

#Preview {
    MealReviewView(
        initialDraft: MealDraft(
            analysis: MealAnalysisResult(
                title: "Chicken and rice bowl",
                calories: 540,
                proteinGrams: 42,
                carbohydrateGrams: 52,
                fatGrams: 18,
                summary: "Estimated from your description. Review the values and edit anything that looks off.",
                items: [
                    FoodItem(name: "Grilled chicken breast", portionDescription: "180 g", calories: 300, proteinGrams: 56, carbohydrateGrams: 0, fatGrams: 7),
                    FoodItem(name: "Steamed rice", portionDescription: "1 cup cooked", calories: 170, proteinGrams: 4, carbohydrateGrams: 37, fatGrams: 1),
                    FoodItem(name: "Olive oil drizzle", portionDescription: "1 tbsp", calories: 70, proteinGrams: 0, carbohydrateGrams: 0, fatGrams: 8)
                ]
            ),
            source: .text
        ),
        onSave: {}
    )
    .modelContainer(for: Meal.self, inMemory: true)
}
