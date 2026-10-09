//
//  ClinicianTargetStepView.swift
//  RafeWomen
//
//  Optional clinician-provided calorie target override, with clear
//  educational framing. Rafe never replaces medical advice.
//

import SwiftUI

struct ClinicianTargetStepView: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "A target from your clinician?",
            subtitle: "If your doctor, midwife or dietitian gave you a calorie target, Rafe will honor it exactly."
        ) {
            VStack(spacing: RafeSpacing.s) {
                Toggle(isOn: Binding(
                    get: { model.draft.usesClinicianTarget },
                    set: { model.draft.usesClinicianTarget = $0 }
                )) {
                    Text("I have a target from my clinician")
                        .font(.rafeSubheadline)
                        .foregroundStyle(RafeColor.textPrimary)
                }
                .tint(RafeColor.coral)
                .padding(RafeSpacing.m)
                .background(RafeColor.surface)
                .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                        .stroke(RafeColor.border, lineWidth: 1)
                )

                if model.draft.usesClinicianTarget {
                    RafeNumberField(
                        label: "Daily target",
                        unit: "kcal",
                        placeholder: "e.g. 2000",
                        text: Binding(
                            get: { model.draft.clinicianTargetText },
                            set: { model.draft.clinicianTargetText = $0 }
                        ),
                        isValid: model.draft.clinicianProvidedTarget != nil
                    )
                    .transition(.opacity)
                }
            }

            RafeInfoNote(
                text: "This is entirely optional. If you skip it, Rafe uses a gentle educational estimate — and a clinician's target always takes precedence over anything Rafe computes."
            )
        } footer: {
            RafePrimaryButton(
                title: model.draft.usesClinicianTarget ? "Use this target" : "Skip for now",
                action: model.advance
            )
            .disabled(!model.canContinue)
        }
        .animation(.easeInOut(duration: 0.2), value: model.draft.usesClinicianTarget)
        .scrollDismissesKeyboard(.interactively)
    }
}
