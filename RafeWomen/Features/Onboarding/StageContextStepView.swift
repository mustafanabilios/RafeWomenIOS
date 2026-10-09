//
//  StageContextStepView.swift
//  RafeWomen
//
//  Contextual follow-up questions, shown only for the stage the user
//  selected: cycle, pregnancy, or breastfeeding.
//

import SwiftUI

struct StageContextStepView: View {
    let model: OnboardingModel

    var body: some View {
        switch model.draft.lifeStage {
        case .cycle:
            CycleContextContent(model: model)
        case .pregnant:
            PregnancyContextContent(model: model)
        case .breastfeeding:
            BreastfeedingContextContent(model: model)
        case .normal, nil:
            // The flow routes around this step for the normal stage.
            CycleContextContent(model: model)
        }
    }
}

// MARK: - Cycle

private struct CycleContextContent: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "Your cycle, gently",
            subtitle: "Cycle context helps appetite and energy patterns make sense. Everything here is optional."
        ) {
            VStack(spacing: RafeSpacing.s) {
                RafeNumberField(
                    label: "Cycle length",
                    unit: "days",
                    placeholder: "e.g. 28",
                    text: Binding(
                        get: { model.draft.cycleLengthText },
                        set: { model.draft.cycleLengthText = $0 }
                    ),
                    isValid: model.draft.cycleLengthDays != nil || model.draft.cycleLengthText.isEmpty
                )

                Toggle(isOn: Binding(
                    get: { model.draft.tracksLastPeriod },
                    set: { model.draft.tracksLastPeriod = $0 }
                )) {
                    Text("I know when my last period started")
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

                if model.draft.tracksLastPeriod {
                    DatePicker(
                        "Last period started",
                        selection: Binding(
                            get: { model.draft.lastPeriodStartDate },
                            set: { model.draft.lastPeriodStartDate = $0 }
                        ),
                        in: ...Date.now,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.compact)
                    .tint(RafeColor.coral)
                    .rafeCard()
                    .transition(.opacity)
                }
            }

            RafeInfoNote(
                text: "Rafe keeps the base target steady across your cycle. Your cycle simply gives context to the patterns you will see."
            )
        } footer: {
            RafePrimaryButton(title: "Continue", action: model.advance)
                .disabled(!model.canContinue)
        }
        .animation(.easeInOut(duration: 0.2), value: model.draft.tracksLastPeriod)
        .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - Pregnancy

private struct PregnancyContextContent: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "How far along are you?",
            subtitle: "Your week helps Rafe keep guidance conservative and supportive."
        ) {
            VStack(spacing: RafeSpacing.s) {
                Picker("Pregnancy week", selection: Binding(
                    get: { model.draft.pregnancyWeek },
                    set: { model.draft.pregnancyWeek = $0 }
                )) {
                    ForEach(1...42, id: \.self) { week in
                        Text(week == 42 ? "42+" : "Week \(week)").tag(week)
                    }
                }
                .pickerStyle(.wheel)
                .tint(RafeColor.coral)
                .frame(maxWidth: .infinity)
                .rafeCard()
            }

            RafeInfoNote(
                text: "During pregnancy Rafe never applies a weight-loss adjustment. If your midwife or doctor has given you a target, you can add it on the next step."
            )
        } footer: {
            RafePrimaryButton(title: "Continue", action: model.advance)
                .disabled(!model.canContinue)
        }
    }
}

// MARK: - Breastfeeding

private struct BreastfeedingContextContent: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingStepContainer(
            title: "About your baby",
            subtitle: "Feeding mode and baby age shape a conservative energy addition."
        ) {
            VStack(alignment: .leading, spacing: RafeSpacing.m) {
                Picker("Baby age", selection: Binding(
                    get: { model.draft.babyAgeMonths },
                    set: { model.draft.babyAgeMonths = $0 }
                )) {
                    ForEach(0...24, id: \.self) { months in
                        Text(months == 0 ? "Newborn" : "\(months) \(months == 1 ? "month" : "months")").tag(months)
                    }
                }
                .pickerStyle(.wheel)
                .tint(RafeColor.coral)
                .frame(maxWidth: .infinity)
                .rafeCard()

                Text("How is your baby fed?")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)

                VStack(spacing: RafeSpacing.s) {
                    ForEach(BreastfeedingMode.allCases) { mode in
                        RafeSelectionCard(
                            title: mode.title,
                            subtitle: mode.description,
                            iconName: "drop",
                            isSelected: model.draft.breastfeedingMode == mode
                        ) {
                            model.draft.breastfeedingMode = mode
                        }
                    }
                }
            }
        } footer: {
            RafePrimaryButton(title: "Continue", action: model.advance)
                .disabled(!model.canContinue)
        }
    }
}
