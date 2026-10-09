//
//  BodyDataStepView.swift
//  RafeWomen
//
//  Body data entry with keyboard-friendly numeric fields.
//

import SwiftUI

struct BodyDataStepView: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "A little about your body",
            subtitle: "Used only to calculate your personal energy target. It stays on this device."
        ) {
            VStack(spacing: RafeSpacing.s) {
                RafeNumberField(
                    label: "Age",
                    unit: "years",
                    placeholder: "e.g. 29",
                    text: Binding(
                        get: { model.draft.ageText },
                        set: { model.draft.ageText = $0 }
                    ),
                    isValid: model.draft.age != nil || model.draft.ageText.isEmpty
                )

                RafeNumberField(
                    label: "Height",
                    unit: "cm",
                    placeholder: "e.g. 165",
                    text: Binding(
                        get: { model.draft.heightText },
                        set: { model.draft.heightText = $0 }
                    ),
                    isValid: model.draft.heightCentimeters != nil || model.draft.heightText.isEmpty
                )

                RafeNumberField(
                    label: "Weight",
                    unit: "kg",
                    placeholder: "e.g. 64",
                    text: Binding(
                        get: { model.draft.weightText },
                        set: { model.draft.weightText = $0 }
                    ),
                    isValid: model.draft.currentWeightKilograms != nil || model.draft.weightText.isEmpty
                )
            }

            RafeInfoNote(
                text: "Rafe never sends your body data anywhere. It is stored locally on your device only."
            )
        } footer: {
            RafePrimaryButton(
                title: "Continue",
                action: model.advance
            )
            .disabled(!model.canContinue)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Labeled numeric field row used across onboarding.
struct RafeNumberField: View {
    let label: String
    var unit: String?
    var placeholder: String
    @Binding var text: String
    var isValid: Bool = true

    var body: some View {
        HStack(spacing: RafeSpacing.m) {
            Text(label)
                .font(.rafeHeadline)
                .foregroundStyle(RafeColor.textPrimary)
            Spacer()
            TextField(placeholder, text: $text)
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .font(.rafeBody)
                .foregroundStyle(RafeColor.textPrimary)
                .frame(width: 110)
            if let unit {
                Text(unit)
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .frame(minWidth: 28, alignment: .leading)
            }
        }
        .rafeCard()
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(isValid ? Color.clear : RafeColor.coral, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}
