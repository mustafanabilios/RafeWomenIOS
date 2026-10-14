//
//  StageSwitchFlow.swift
//  RafeWomen
//
//  Switching life stage from Profile. A small three-step flow: pick the
//  new stage, re-run the contextual questions for that stage, confirm
//  with a live target preview, then persist through the repository so
//  Home and Insights update immediately.
//

import SwiftUI
import SwiftData

struct StageSwitchFlow: View {

    let profile: WomanProfile

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var model: StageSwitchModel
    @State private var showSaveError = false

    init(profile: WomanProfile) {
        self.profile = profile
        _model = State(initialValue: StageSwitchModel(profile: profile))
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ZStack {
                RafeColor.background.ignoresSafeArea()
                stepView
                    .animation(.easeInOut(duration: 0.25), value: model.step)
            }
        }
        .background(RafeColor.background.ignoresSafeArea())
        .presentationDetents([.large])
        .alert("Could not save your change", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again in a moment.")
        }
    }

    private var header: some View {
        HStack(spacing: RafeSpacing.m) {
            Button {
                if model.canGoBack {
                    model.back()
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: model.canGoBack ? "chevron.left" : "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(RafeColor.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(RafeColor.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
            }
            .accessibilityLabel(Text(model.canGoBack ? "Back" : "Close"))

            RafeStepProgress(
                completedSteps: model.step.rawValue + 1,
                totalSteps: StageSwitchModel.Step.allCases.count
            )
        }
        .padding(.horizontal, RafeSpacing.l)
        .padding(.top, RafeSpacing.s)
        .padding(.bottom, RafeSpacing.s)
    }

    @ViewBuilder
    private var stepView: some View {
        switch model.step {
        case .selectStage:
            stageStep
        case .context:
            StageContextForm(model: model)
        case .confirm:
            confirmStep
        }
    }

    // MARK: - Step 1: choose the stage

    private var stageStep: some View {
        OnboardingStepContainer(
            title: "What season of life are you in?",
            subtitle: "Switching keeps your meals and history; your target recalculates for the new stage."
        ) {
            VStack(spacing: RafeSpacing.s) {
                ForEach(LifeStage.allCases) { stage in
                    RafeSelectionCard(
                        title: stage.title,
                        subtitle: stage.shortDescription,
                        iconName: stage.iconName,
                        isSelected: model.draft.lifeStage == stage
                    ) {
                        model.selectStage(stage)
                    }
                    .accessibilityHint(Text(stage.accessibilityDescription))
                }
            }
        } footer: {
            RafePrimaryButton(
                title: "Continue",
                action: model.continueFlow
            )
            .disabled(!model.canContinue)
        }
    }

    // MARK: - Step 3: confirm

    private var confirmStep: some View {
        OnboardingStepContainer(
            title: "Switch to \(model.draft.lifeStage?.title.lowercased() ?? "this stage")?",
            subtitle: "Here is the target the new stage produces — nothing hidden."
        ) {
            VStack(alignment: .leading, spacing: RafeSpacing.l) {
                VStack(spacing: RafeSpacing.xs) {
                    Text("\(Int(previewTarget.estimatedCalories.rounded()).formatted())")
                        .font(.system(.largeTitle, design: .serif).weight(.bold))
                        .foregroundStyle(RafeColor.coral)
                        .monospacedDigit()
                    Text("kcal per day")
                        .rafeEyebrow()
                        .foregroundStyle(RafeColor.textSecondary)
                    Text(
                        "P \(Int(previewTarget.proteinTargetGrams.rounded())) g · " +
                        "C \(Int(previewTarget.carbohydrateTargetGrams.rounded())) g · " +
                        "F \(Int(previewTarget.fatTargetGrams.rounded())) g"
                    )
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .monospacedDigit()
                }
                .frame(maxWidth: .infinity)
                .rafeCard()

                VStack(alignment: .leading, spacing: RafeSpacing.s) {
                    Text("What changes")
                        .rafeEyebrow()
                        .foregroundStyle(RafeColor.textSecondary)
                    Text("Your meals, saved meals and history stay exactly as they are. Today's target recalculates immediately for the new stage.")
                        .font(.rafeSubheadline)
                        .foregroundStyle(RafeColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .rafeCard()

                RafeInfoNote(
                    iconName: "cross.case",
                    text: "This remains an educational estimate. A clinician-provided target, if you added one, still takes precedence."
                )
            }
        } footer: {
            RafePrimaryButton(
                title: "Switch to \(model.draft.lifeStage?.title.lowercased() ?? "this stage")",
                iconName: "checkmark",
                action: save
            )
        }
    }

    /// Live preview of the target the new answers produce.
    private var previewTarget: DailyTarget {
        VersionedNutritionCalculator().calculateTarget(for: model.draft.snapshot(), date: .now)
    }

    // MARK: - Save

    private func save() {
        guard let stage = model.draft.lifeStage else { return }
        let snapshot = model.draft.snapshot()

        // Only stage-related fields move with the switch; anything the
        // new stage does not use is cleared so stale context never leaks.
        profile.activeLifeStage = stage
        profile.cycleLengthDays = stage == .cycle ? snapshot.cycleLengthDays : nil
        profile.lastPeriodStartDate = stage == .cycle ? snapshot.lastPeriodStartDate : nil
        profile.pregnancyWeek = stage == .pregnant ? snapshot.pregnancyWeek : nil
        profile.babyAgeMonths = stage == .breastfeeding ? snapshot.babyAgeMonths : nil
        profile.breastfeedingMode = stage == .breastfeeding ? snapshot.breastfeedingMode : nil

        do {
            try ProfileRepository(modelContext: modelContext).updateProfile(profile)
            let calculated = VersionedNutritionCalculator()
                .calculateTarget(for: profile.makeSnapshot(), date: .now)
            try DailyTargetRepository(modelContext: modelContext).save(calculated)
            dismiss()
        } catch {
            showSaveError = true
        }
    }
}

// MARK: - Flow model

@Observable
@MainActor
final class StageSwitchModel {

    enum Step: Int, CaseIterable {
        case selectStage
        case context
        case confirm
    }

    private(set) var step: Step = .selectStage
    var draft: WomanProfileDraft
    let originalStage: LifeStage

    init(profile: WomanProfile) {
        originalStage = profile.activeLifeStage

        var draft = WomanProfileDraft()
        draft.lifeStage = profile.activeLifeStage
        draft.ageText = "\(profile.age)"
        draft.heightText = Self.decimal(profile.heightCentimeters)
        draft.weightText = Self.decimal(profile.currentWeightKilograms)
        draft.activityLevel = profile.activityLevel
        draft.nutritionGoal = profile.nutritionGoal
        if let cycleLength = profile.cycleLengthDays {
            draft.cycleLengthText = "\(cycleLength)"
        }
        if let lastPeriodStart = profile.lastPeriodStartDate {
            draft.tracksLastPeriod = true
            draft.lastPeriodStartDate = lastPeriodStart
        }
        if let week = profile.pregnancyWeek {
            draft.pregnancyWeek = week
        }
        if let months = profile.babyAgeMonths {
            draft.babyAgeMonths = months
        }
        draft.breastfeedingMode = profile.breastfeedingMode
        self.draft = draft
    }

    var canGoBack: Bool { step != .selectStage }

    var needsContext: Bool {
        draft.lifeStage != .normal && draft.lifeStage != nil
    }

    func selectStage(_ stage: LifeStage) {
        draft.lifeStage = stage
    }

    func continueFlow() {
        guard canContinue else { return }
        switch step {
        case .selectStage:
            step = needsContext ? .context : .confirm
        case .context:
            step = .confirm
        case .confirm:
            break
        }
    }

    func back() {
        switch step {
        case .selectStage:
            break
        case .context:
            step = .selectStage
        case .confirm:
            step = needsContext ? .context : .selectStage
        }
    }

    var canContinue: Bool {
        switch step {
        case .selectStage:
            return draft.lifeStage != nil
        case .context:
            if draft.lifeStage == .breastfeeding {
                return draft.breastfeedingMode != nil
            }
            return true
        case .confirm:
            return true
        }
    }

    private static func decimal(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(value))"
            : "\(value)"
    }
}

// MARK: - Contextual questions

/// The stage-specific follow-up questions, re-run for the newly chosen
/// stage. Mirrors the onboarding context steps but binds to the switch
/// flow's draft.
struct StageContextForm: View {

    let model: StageSwitchModel

    var body: some View {
        switch model.draft.lifeStage {
        case .cycle:
            cycleContent
        case .pregnant:
            pregnancyContent
        case .breastfeeding:
            breastfeedingContent
        case .normal, nil:
            // The flow routes around this step for the normal stage.
            cycleContent
        }
    }

    private var cycleContent: some View {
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
                .rafeCard()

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
            RafePrimaryButton(title: "Continue", action: model.continueFlow)
                .disabled(!model.canContinue)
        }
        .animation(.easeInOut(duration: 0.2), value: model.draft.tracksLastPeriod)
        .scrollDismissesKeyboard(.interactively)
    }

    private var pregnancyContent: some View {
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
                text: "During pregnancy Rafe never applies a weight-loss adjustment. Your clinician's target, if you added one, always takes precedence."
            )
        } footer: {
            RafePrimaryButton(title: "Continue", action: model.continueFlow)
                .disabled(!model.canContinue)
        }
    }

    private var breastfeedingContent: some View {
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
            RafePrimaryButton(title: "Continue", action: model.continueFlow)
                .disabled(!model.canContinue)
        }
    }
}



// MARK: - Shared step scaffolding

/// Shared step scaffolding, preserved from the old onboarding flow
/// (its only remaining consumer is the stage-switch flow).
struct OnboardingStepContainer<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.l) {
                    RafeSectionHeader(title: title, subtitle: subtitle)
                    content()
                }
                .padding(RafeSpacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer()
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
        }
    }
}