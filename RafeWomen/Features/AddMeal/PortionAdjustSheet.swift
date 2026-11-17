//
//  PortionAdjustSheet.swift
//  RafeWomen
//
//  The serving slider as a sheet, plus the edit flow that reopens it for a
//  meal that is already logged. The stored numbers are the eaten amounts, so
//  the per-serving base is recovered by dividing by the logged multiplier.
//

import SwiftUI
import SwiftData

/// The slider and a confirm button, shared by the portion edit sheet and the
/// re-log sheet. It closes itself once the choice is confirmed.
struct PortionPickerSheet: View {
    let title: String
    var subtitle: String?
    let baseKcal: Int
    let initialMultiplier: Double
    let confirmTitle: String
    /// The edit flow greys the button out until something moves; re-logging the
    /// original amount is a valid choice, so that sheet leaves it enabled.
    var confirmDisabledWhenUnchanged = true
    let onConfirm: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var multiplier: Double

    init(
        title: String,
        subtitle: String? = nil,
        baseKcal: Int,
        initialMultiplier: Double,
        confirmTitle: String,
        confirmDisabledWhenUnchanged: Bool = true,
        onConfirm: @escaping (Double) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.baseKcal = baseKcal
        self.initialMultiplier = initialMultiplier
        self.confirmTitle = confirmTitle
        self.confirmDisabledWhenUnchanged = confirmDisabledWhenUnchanged
        self.onConfirm = onConfirm
        _multiplier = State(initialValue: ServingMath.steps[ServingMath.index(initialMultiplier)])
    }

    private var isUnchanged: Bool {
        abs(multiplier - ServingMath.steps[ServingMath.index(initialMultiplier)]) < 0.001
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: title,
                subtitle: subtitle,
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(spacing: RafeSpacing.l) {
                    ServingSizeCard(
                        multiplier: $multiplier,
                        baseKcal: baseKcal,
                        referenceDescription: "The calories and macros follow your slide.",
                        referenceKcalLabel: "one serving",
                        referenceKind: "the reference serving",
                        showsEntranceSweep: false
                    )

                    RafePrimaryButton(title: confirmTitle, iconName: "checkmark") {
                        onConfirm(multiplier)
                        dismiss()
                    }
                    .disabled(confirmDisabledWhenUnchanged && isUnchanged)
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }
}

struct PortionAdjustSheet: View {
    let meal: Meal

    @Environment(\.modelContext) private var modelContext

    private var baseMultiplier: Double { meal.portionMultiplier }
    private var baseKcal: Int { Int((meal.calories / baseMultiplier).rounded()) }

    var body: some View {
        PortionPickerSheet(
            title: "How much did you eat?",
            subtitle: "One serving is \(baseKcal) kcal — slide to match your plate.",
            baseKcal: baseKcal,
            initialMultiplier: baseMultiplier,
            confirmTitle: "Save portion"
        ) { multiplier in
            save(multiplier)
        }
    }

    private func save(_ multiplier: Double) {
        guard abs(multiplier - baseMultiplier) > 0.001 else { return }
        let scale = multiplier / baseMultiplier
        meal.calories = (meal.calories * scale).rounded()
        meal.proteinGrams = (meal.proteinGrams * scale).rounded()
        meal.carbohydrateGrams = (meal.carbohydrateGrams * scale).rounded()
        meal.fatGrams = (meal.fatGrams * scale).rounded()
        meal.fiberGrams = meal.fiberGrams.map { ($0 * scale).rounded() }
        meal.servingMultiplier = multiplier
        meal.userEditedAfterAnalysis = true
        try? MealRepository(modelContext: modelContext).update(meal)
        RafeFeedback.haptic(.light(0.8))
    }
}
