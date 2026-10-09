//
//  LifeStageStepView.swift
//  RafeWomen
//
//  Life-stage selection using RafeSelectionCard for the four stages.
//

import SwiftUI

struct LifeStageStepView: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "What season of life are you in?",
            subtitle: "Rafe shapes its guidance around your stage. You can change this any time."
        ) {
            VStack(spacing: RafeSpacing.s) {
                ForEach(LifeStage.allCases) { stage in
                    RafeSelectionCard(
                        title: stage.title,
                        subtitle: stage.shortDescription,
                        iconName: stage.iconName,
                        isSelected: model.draft.lifeStage == stage
                    ) {
                        model.draft.lifeStage = stage
                    }
                    .accessibilityHint(Text(stage.accessibilityDescription))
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
}
