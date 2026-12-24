//
//  StageSwitchFlow.swift
//  RafeWomen
//
//  Switching life stage. One screen: pick the new stage, confirm —
//  "Your logs stay safe." — then optionally enter the one date the new
//  card still needs. Nothing is ever deleted: period logs, pregnancy
//  and nursing settings and their flags survive every switch and come
//  back when the user returns to a stage.
//
import SwiftUI
import SwiftData

struct StageSwitchFlow: View {

    let profile: WomanProfile
    /// Preselected on open (e.g. nursing from the baby-arrival card).
    var preselectedStage: LifeStage? = nil
    /// Default for the missing-date ask (e.g. the due date for nursing).
    var defaultBirthDate: Date? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var data: RafeOnboardingData

    @State private var selectedStage: LifeStage
    @State private var showsConfirmation = false
    @State private var showsDateAsk = false
    @State private var draftDate = Date.now
    @State private var showSaveError = false

    init(
        profile: WomanProfile,
        preselectedStage: LifeStage? = nil,
        defaultBirthDate: Date? = nil
    ) {
        self.profile = profile
        self.preselectedStage = preselectedStage
        self.defaultBirthDate = defaultBirthDate
        _selectedStage = State(initialValue: preselectedStage ?? profile.activeLifeStage)
    }

    private var repository: LifeStageRepository {
        PersistentLifeStageRepository(modelContext: modelContext)
    }

    private func babyAgeWeeks(for stage: LifeStage) -> Int? {
        guard stage == .breastfeeding else { return nil }
        if let birthDate = repository.nursingSettings().babyBirthDate {
            return NursingEngine.snapshot(now: .now, birthDate: birthDate).ageWeeks
        }
        return RafeGoalPolicy.effectiveBabyAgeWeeks(from: profile.makeSnapshot())
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ZStack {
                RafeColor.background.ignoresSafeArea()
                stageStep
            }
        }
        .background(RafeColor.background.ignoresSafeArea())
        .presentationDetents([.large])
        .confirmationDialog(
            "Switch to \(selectedStage.title.lowercased())?",
            isPresented: $showsConfirmation,
            titleVisibility: .visible
        ) {
            Button("Switch") {
                saveStage()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your logs stay safe.")
        }
        .rafePageSheet(isPresented: $showsDateAsk) {
            missingDateSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.hidden)
        }
        .alert("Could not save your change", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again in a moment.")
        }
    }

    private var header: some View {
        HStack(spacing: RafeSpacing.m) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(RafeColor.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(RafeColor.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
            }
            .accessibilityLabel(Text("Close"))

            Spacer()
        }
        .padding(.horizontal, RafeSpacing.l)
        .padding(.vertical, RafeSpacing.s)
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
                        isSelected: selectedStage == stage
                    ) {
                        selectedStage = stage
                    }
                    .accessibilityHint(Text(stage.accessibilityDescription))
                }
            }
        } footer: {
            RafePrimaryButton(
                title: "Continue",
                action: { showsConfirmation = true }
            )
        }
    }

    // MARK: - Save

    /// Sets the new stage and persists it. Nothing else moves: meals,
    /// history, period logs, pregnancy and nursing settings and their
    /// flags all stay exactly where they are.
    private func saveStage() {
        profile.activeLifeStage = selectedStage
        let nursingAgeWeeks = babyAgeWeeks(for: selectedStage)
        profile.nutritionGoal = RafeGoalPolicy.normalized(
            profile.nutritionGoal,
            for: selectedStage,
            babyAgeWeeks: nursingAgeWeeks
        )

        do {
            try ProfileRepository(modelContext: modelContext).updateProfile(profile)
            var snapshot = profile.makeSnapshot()
            snapshot.babyAgeWeeks = nursingAgeWeeks
            let calculated = DailyTargetService.target(for: snapshot, date: .now)
            try DailyTargetRepository(modelContext: modelContext).save(calculated)
        } catch {
            showSaveError = true
            return
        }
        syncSharedStoreFromProfile()

        // Ask only for the one date the new card still needs; it may be
        // skipped and entered later from the card's empty state.
        if needsMissingDate {
            seedDraftDate()
            showsDateAsk = true
        } else {
            dismiss()
        }
    }

    private var needsMissingDate: Bool {
        switch selectedStage {
        case .normal:
            return false
        case .cycle:
            return repository.periodLogs().isEmpty
        case .pregnant:
            return repository.pregnancySettings().dueDate == nil
        case .breastfeeding:
            return repository.nursingSettings().babyBirthDate == nil
        }
    }
// MARK: - Missing date ask

    /// The same date-sheet style the cards use: graphical picker in the
    /// engine's valid range, a primary Save and a plain Cancel. Skipped
    /// means "later, from the card's empty state" — nothing is blocked.
    @ViewBuilder
    private var missingDateSheet: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: missingDateTitle,
                subtitle: missingDateSubtitle,
                onClose: { skipDateAsk() }
            )

            VStack(alignment: .leading, spacing: RafeSpacing.m) {
                DatePicker(
                    missingDateFieldTitle,
                    selection: $draftDate,
                    in: missingDateRange,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .tint(RafeColor.coral)

                RafeInfoNote(
                    iconName: "leaf",
                    text: "Everything here stays an educational estimate, not medical advice."
                )
            }
            .padding(.horizontal, RafeSpacing.l)

            Spacer(minLength: 0)

            RafePrimaryButton(title: "Save") {
                saveMissingDate()
            }
            .padding(.horizontal, RafeSpacing.l)

            Button {
                skipDateAsk()
            } label: {
                Text("Cancel")
                    .font(.rafeSubheadline.weight(.semibold))
                    .foregroundStyle(RafeColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.rafePress)
            .padding(.bottom, RafeSpacing.l)
        }
    }

    private func skipDateAsk() {
        showsDateAsk = false
        dismiss()
    }

    private var missingDateTitle: String {
        switch selectedStage {
        case .cycle: return "When did your last period start?"
        case .pregnant: return "When is your due date?"
        case .breastfeeding: return "When was your baby born?"
        case .normal: return "Pick a date"
        }
    }

    private var missingDateSubtitle: String {
        switch selectedStage {
        case .cycle: return "Rafe uses this day as the start of your current cycle."
        case .pregnant: return "Your week and trimester are estimated from this date."
        case .breastfeeding: return "Nursing guidance follows your baby's age."
        case .normal: return ""
        }
    }

    private var missingDateFieldTitle: String {
        switch selectedStage {
        case .cycle: return "Last period start"
        case .pregnant: return "Due date"
        case .breastfeeding: return "Birth date"
        case .normal: return "Date"
        }
    }

    private var missingDateRange: ClosedRange<Date> {
        switch selectedStage {
        case .pregnant:
            return PregnancyEngine.validDueDateRange(now: .now)
        default:
            return Date.distantPast...Date.now
        }
    }
private func seedDraftDate() {
        switch selectedStage {
        case .cycle:
            draftDate = repository.periodLogs().last?.startDate ?? defaultBirthDate ?? Date.now
        case .pregnant:
            draftDate = repository.pregnancySettings().dueDate ?? defaultBirthDate ?? Date.now
        case .breastfeeding:
            draftDate = repository.nursingSettings().babyBirthDate ?? defaultBirthDate ?? Date.now
        case .normal:
            draftDate = Date.now
        }
    }

    private func saveMissingDate() {
        let day = Calendar.current.startOfDay(for: draftDate)
        switch selectedStage {
        case .cycle:
            repository.logPeriodStart(on: day)
        case .pregnant:
            var updated = repository.pregnancySettings()
            updated.dueDate = day
            repository.savePregnancySettings(updated)
            // Keep the profile's week in step so the calculator, pill and
            // Insights all follow the same real date.
            profile.pregnancyWeek = PregnancyEngine.snapshot(now: .now, dueDate: day).week
            try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
        case .breastfeeding:
            var updated = repository.nursingSettings()
            updated.babyBirthDate = day
            repository.saveNursingSettings(updated)
            let days = Calendar.current.dateComponents([.day], from: day, to: .now).day ?? 0
            profile.babyAgeMonths = max(0, Int((Double(days) / 30.44).rounded()))
            try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
        case .normal:
            break
        }
        syncSharedStoreFromProfile()
        showsDateAsk = false
        dismiss()
    }

    private func syncSharedStoreFromProfile() {
        data.stage = switch profile.activeLifeStage {
        case .normal: .normal
        case .cycle: .cycle
        case .pregnant: .pregnant
        case .breastfeeding: .breast
        }
        data.age = Double(profile.age)
        data.height = profile.heightCentimeters
        data.weight = profile.currentWeightKilograms
        data.activity = ActivityLevel.allCases.firstIndex(of: profile.activityLevel) ?? 0
        switch profile.nutritionGoal {
        case .loseWeight: data.goal = -400
        case .maintainHealth: data.goal = 0
        case .gainMuscle: data.goal = 200
        }
        data.cycleStart = profile.lastPeriodStartDate
        data.week = Double(profile.pregnancyWeek ?? Int(data.week))
        if let months = profile.babyAgeMonths {
            data.babyAge = months < 6 ? "0–6 m" : months < 12 ? "6–12 m" : "12+ m"
        }
        switch profile.breastfeedingMode {
        case .exclusive: data.feed = "Breast"
        case .supplementing: data.feed = "Formula"
        case .combination, nil: data.feed = "Mixed"
        }
        data.clinicianTarget = profile.clinicianProvidedTarget.map { Int($0.rounded()) }
        data.persist()
        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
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