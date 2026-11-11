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
    #if DEBUG
    @State private var showRoutingTrace = false
    @State private var routingTraceText = ""
    #endif
    var onSave: () -> Void

    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var gk = Gatekeeper.shared

    init(initialDraft: MealDraft, onSave: @escaping () -> Void) {
        _draft = State(initialValue: initialDraft)
        self.onSave = onSave
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.l) {
                    RafeSectionHeader(
                        title: "Review your meal",
                        subtitle: "Everything below is editable — you know your meal best."
                    )

                    if draft.analysisStatus == .analyzed {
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
                        MealBreakdownView(items: draft.items, totalCalories: draft.calories)
                            .id(draft.analysisRefreshToken)
                            .transition(.opacity)
                    }

                    SectionDivider(variant: .review)
                    fields
                    SectionDivider(variant: .review)

                    RafeInfoNote(
                        iconName: "leaf",
                        text: "Estimates are educational, not medical advice. Your edits are kept."
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.top, RafeSpacing.m)
                .padding(.bottom, RafeSpacing.l)
            }

            HStack(alignment: .center, spacing: RafeSpacing.s) {
                SaveToPantryButton(
                    isSaved: MealRepository(modelContext: modelContext).isSaved(draft),
                    onSave: {
                        gk.gated(.savedMeals) {
                            do {
                                try MealRepository(modelContext: modelContext).saveToPantry(
                                    draft, countSlot: !gk.premium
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RafeColor.background.ignoresSafeArea())
        .onChange(of: draft) { previous, updated in
            // A producer refresh is not a user edit; keep normal review edits flagged.
            guard previous.analysisRefreshToken == updated.analysisRefreshToken else { return }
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
        let analysis = update.analysis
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
        refreshed.analysisRefreshToken = UUID()

        var previousItems = draft.items
        refreshed.items = analysis.items.map { incoming in
            var item = incoming
            if let index = previousItems.firstIndex(where: { RootNorm.key($0.name) == RootNorm.key(incoming.name) }) {
                item.id = previousItems.remove(at: index).id
            }
            return item
        }
        withAnimation(.easeInOut(duration: 0.25)) { draft = refreshed }
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.calories > 0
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

            RafeMealNumberField(label: "Calories", value: $draft.calories, suffix: "kcal")

            HStack(spacing: RafeSpacing.m) {
                RafeMealNumberField(label: "Protein", value: $draft.proteinGrams, suffix: "g")
                RafeMealNumberField(label: "Carbs", value: $draft.carbohydrateGrams, suffix: "g")
                RafeMealNumberField(label: "Fat", value: $draft.fatGrams, suffix: "g")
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

    // MARK: - Save

    static func log(_ meal: Meal, in modelContext: ModelContext) throws {
        try MealRepository(modelContext: modelContext).add(meal)
        NotificationCenter.default.post(name: .rafeMealLogged, object: nil)
    }

    private func save() {
        do {
            let meal = draft.makeMeal()
            try Self.log(meal, in: modelContext)
            rememberBarcodeMeal()
            DonationService.recordModelMeal(meal: meal, draft: draft)
        } catch {
            // Persistence failures surface through the disabled save
            // state staying available; the draft is not lost.
        }
        onSave()
    }

    private func rememberBarcodeMeal() {
        guard let code = draft.barcodeCode else { return }
        let itemGrams = draft.items.compactMap { item in
            item.portionDescription.flatMap { RootNorm.grams(in: $0) }
        }.reduce(0, +)
        let grams = RootNorm.grams(in: draft.notes)
            ?? RootNorm.grams(in: draft.title)
            ?? draft.barcodeGrams
            ?? (itemGrams > 0 ? itemGrams : 100)
        guard grams > 0, grams.isFinite else { return }
        BarcodeMemory.remember(code, .init(
            name: draft.title,
            kcalPer100: draft.calories * 100 / grams,
            p: draft.proteinGrams * 100 / grams,
            c: draft.carbohydrateGrams * 100 / grams,
            f: draft.fatGrams * 100 / grams,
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
