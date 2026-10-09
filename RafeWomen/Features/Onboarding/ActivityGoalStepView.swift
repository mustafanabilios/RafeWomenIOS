//
//  ActivityGoalStepView.swift
//  RafeWomen
//
//  Activity level and nutrition goal selection.
//

import SwiftUI

struct ActivityGoalStepView: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "Your days and your aim",
            subtitle: "This keeps your target honest without pushing you."
        ) {
            VStack(alignment: .leading, spacing: RafeSpacing.m) {
                Text("How active are most days?")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)

                VStack(spacing: RafeSpacing.s) {
                    ForEach(ActivityLevel.allCases) { level in
                        RafeSelectionCard(
                            title: level.title,
                            subtitle: level.description,
                            iconName: iconName(for: level),
                            isSelected: model.draft.activityLevel == level
                        ) {
                            model.draft.activityLevel = level
                        }
                    }
                }

                Text("What are you aiming for?")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)
                    .padding(.top, RafeSpacing.s)

                VStack(spacing: RafeSpacing.s) {
                    ForEach(NutritionGoal.allCases) { goal in
                        RafeSelectionCard(
                            title: goal.title,
                            subtitle: goal.description,
                            iconName: iconName(for: goal),
                            isSelected: model.draft.nutritionGoal == goal
                        ) {
                            model.draft.nutritionGoal = goal
                        }
                    }
                }
            }
        } footer: {
            RafePrimaryButton(
                title: "Continue",
                action: model.advance
            )
            .disabled(!model.canContinue)
        }
    }

    private func iconName(for level: ActivityLevel) -> String {
        switch level {
        case .sedentary: return "figure.mind.and.body"
        case .lightlyActive: return "figure.walk"
        case .moderatelyActive: return "figure.run"
        case .veryActive: return "figure.stairs"
        }
    }

    private func iconName(for goal: NutritionGoal) -> String {
        switch goal {
        case .loseWeight: return "arrow.down.right"
        case .maintainHealth: return "equal.circle"
        case .gainMuscle: return "arrow.up.right"
        }
    }
}
