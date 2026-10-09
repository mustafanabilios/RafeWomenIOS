//
//  TargetExplanationStepView.swift
//  RafeWomen
//
//  Final onboarding screen: the computed daily target with a fully
//  transparent explanation, framed as an educational estimate. Saving
//  here marks hasSeenTargetExplanation and completes onboarding.
//

import SwiftUI

struct TargetExplanationStepView: View {
    let model: OnboardingModel
    var onComplete: () -> Void

    private var target: DailyTarget { model.target }

    var body: some View {
        OnboardingStepContainer(
            title: "Your daily target",
            subtitle: "Here is how Rafe arrived at your number — nothing hidden."
        ) {
            VStack(alignment: .leading, spacing: RafeSpacing.l) {
                VStack(spacing: RafeSpacing.xs) {
                    Text("\(Int(target.estimatedCalories.rounded()))")
                        .font(.system(.largeTitle, design: .serif).weight(.bold))
                        .foregroundStyle(RafeColor.coral)
                    Text("kcal per day")
                        .rafeEyebrow()
                        .foregroundStyle(RafeColor.textSecondary)
                    Text("for \(target.activeLifeStage.title.lowercased()) stage")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .rafeCard()

                HStack(spacing: RafeSpacing.s) {
                    RafeMetricCard(
                        title: "Protein",
                        value: "\(Int(target.proteinTargetGrams)) g",
                        iconName: "fork.knife"
                    )
                    RafeMetricCard(
                        title: "Carbs",
                        value: "\(Int(target.carbohydrateTargetGrams)) g",
                        iconName: "leaf"
                    )
                    RafeMetricCard(
                        title: "Fat",
                        value: "\(Int(target.fatTargetGrams)) g",
                        iconName: "drop"
                    )
                }

                VStack(alignment: .leading, spacing: RafeSpacing.s) {
                    Text("How this was calculated")
                        .rafeEyebrow()
                        .foregroundStyle(RafeColor.textSecondary)
                    ForEach(explanationLines, id: \.self) { line in
                        Text(line)
                            .font(.rafeSubheadline)
                            .foregroundStyle(RafeColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .rafeCard()

                RafeInfoNote(
                    iconName: "cross.case",
                    text: "This is an educational estimate, not a medical prescription. If your clinician has given you different guidance, their target always wins."
                )
            }
        } footer: {
            RafePrimaryButton(
                title: "Save and continue",
                iconName: "checkmark",
                action: onComplete
            )
        }
    }

    /// The calculator's explanation, split into readable lines.
    private var explanationLines: [String] {
        target.explanation
            .split(separator: "\n")
            .map(String.init)
    }
}
