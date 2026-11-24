//
//  ProfileEditSheets.swift
//  RafeWomen
//
//  Edit sheets for the Profile tab: body data, activity level and goal,
//  and the clinician-provided target override. Each sheet persists
//  through the repository, whose updatedAt stamp makes Home and
//  Insights refresh immediately.
//

import SwiftUI
import SwiftData

// MARK: - Body data

struct BodyDataEditSheet: View {

    let profile: WomanProfile

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var draft: WomanProfileDraft

    init(profile: WomanProfile) {
        self.profile = profile
        var draft = WomanProfileDraft()
        draft.ageText = "\(profile.age)"
        draft.heightText = Self.decimal(profile.heightCentimeters)
        draft.weightText = Self.decimal(profile.currentWeightKilograms)
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "Body data",
                subtitle: "Used only for your target. It stays on this device, or in your private iCloud if you turn on sync.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(spacing: RafeSpacing.s) {
                    RafeNumberField(
                        label: "Age",
                        unit: "years",
                        placeholder: "e.g. 29",
                        text: Binding(
                            get: { draft.ageText },
                            set: { draft.ageText = $0 }
                        ),
                        isValid: draft.age != nil || draft.ageText.isEmpty
                    )

                    RafeNumberField(
                        label: "Height",
                        unit: "cm",
                        placeholder: "e.g. 165",
                        text: Binding(
                            get: { draft.heightText },
                            set: { draft.heightText = $0 }
                        ),
                        isValid: draft.heightCentimeters != nil || draft.heightText.isEmpty
                    )

                    RafeNumberField(
                        label: "Weight",
                        unit: "kg",
                        placeholder: "e.g. 64",
                        text: Binding(
                            get: { draft.weightText },
                            set: { draft.weightText = $0 }
                        ),
                        isValid: draft.currentWeightKilograms != nil || draft.weightText.isEmpty
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)

            RafePrimaryButton(title: "Save changes", action: save)
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
                .disabled(!isValid)
        }
        .presentationDragIndicator(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private var isValid: Bool {
        draft.age != nil && draft.heightCentimeters != nil && draft.currentWeightKilograms != nil
    }

    private func save() {
        guard let age = draft.age,
              let height = draft.heightCentimeters,
              let weight = draft.currentWeightKilograms else { return }
        profile.age = age
        profile.heightCentimeters = height
        if abs(weight - profile.currentWeightKilograms) >= 0.05 {
            _ = WeightStore.shared.log(weight)
        }
        profile.currentWeightKilograms = weight
        try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
        dismiss()
    }

    private static func decimal(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(value))"
            : "\(value)"
    }
}

// MARK: - Activity level & goal

struct ActivityGoalEditSheet: View {

    let profile: WomanProfile
    var babyAgeWeeks: Int? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var activityLevel: ActivityLevel
    @State private var nutritionGoal: NutritionGoal

    init(profile: WomanProfile, babyAgeWeeks: Int? = nil) {
        self.profile = profile
        self.babyAgeWeeks = babyAgeWeeks
        let effectiveBabyAgeWeeks = babyAgeWeeks
            ?? RafeGoalPolicy.effectiveBabyAgeWeeks(from: profile.makeSnapshot())
        _activityLevel = State(initialValue: profile.activityLevel)
        _nutritionGoal = State(initialValue: RafeGoalPolicy.normalized(
            profile.nutritionGoal,
            for: profile.activeLifeStage,
            babyAgeWeeks: effectiveBabyAgeWeeks
        ))
    }

    private var effectiveBabyAgeWeeks: Int? {
        babyAgeWeeks ?? RafeGoalPolicy.effectiveBabyAgeWeeks(from: profile.makeSnapshot())
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "Preferences",
                subtitle: "This keeps your target honest without pushing you.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.m) {
                    Text("How active are most days?")
                        .rafeEyebrow()
                        .foregroundStyle(RafeColor.textSecondary)

                    VStack(spacing: RafeSpacing.s) {
                        ForEach(ActivityLevel.allCases) { level in
                            RafeSelectionCard(
                                title: level.title,
                                subtitle: level.description,
                                iconName: Self.iconName(for: level),
                                isSelected: activityLevel == level
                            ) {
                                activityLevel = level
                            }
                        }
                    }

                    Text("What are you aiming for?")
                        .rafeEyebrow()
                        .foregroundStyle(RafeColor.textSecondary)
                        .padding(.top, RafeSpacing.s)

                    VStack(spacing: RafeSpacing.s) {
                        ForEach(RafeGoalPolicy.availableGoals(
                            for: profile.activeLifeStage,
                            babyAgeWeeks: effectiveBabyAgeWeeks
                        )) { goal in
                            RafeSelectionCard(
                                title: goal.title,
                                subtitle: goal.description,
                                iconName: Self.iconName(for: goal),
                                isSelected: nutritionGoal == goal
                            ) {
                                nutritionGoal = goal
                            }
                        }
                    }
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)

            RafePrimaryButton(title: "Save changes", action: save)
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
        }
        .presentationDragIndicator(.hidden)
    }

    private func save() {
        profile.activityLevel = activityLevel
        profile.nutritionGoal = RafeGoalPolicy.normalized(
            nutritionGoal,
            for: profile.activeLifeStage,
            babyAgeWeeks: effectiveBabyAgeWeeks
        )
        try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
        dismiss()
    }

    private static func iconName(for level: ActivityLevel) -> String {
        switch level {
        case .sedentary: return "figure.mind.and.body"
        case .lightlyActive: return "figure.walk"
        case .moderatelyActive: return "figure.run"
        case .veryActive: return "figure.stairs"
        }
    }

    private static func iconName(for goal: NutritionGoal) -> String {
        switch goal {
        case .loseWeight: return "arrow.down.right"
        case .maintainHealth: return "equal.circle"
        case .gainMuscle: return "arrow.up.right"
        }
    }
}

// MARK: - Clinician target

struct ClinicianTargetEditSheet: View {

    let profile: WomanProfile

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var usesClinicianTarget: Bool
    @State private var targetText: String

    init(profile: WomanProfile) {
        self.profile = profile
        _usesClinicianTarget = State(initialValue: profile.clinicianProvidedTarget != nil)
        _targetText = State(initialValue: profile.clinicianProvidedTarget.map { "\(Int($0.rounded()))" } ?? "")
    }

    private var parsedTarget: Double? {
        guard usesClinicianTarget,
              let value = Double(targetText.replacingOccurrences(of: ",", with: ".")),
              (800...6000).contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "A target from your clinician?",
                subtitle: "If your doctor, midwife or dietitian gave you a calorie target, Rafe will honor it exactly.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(spacing: RafeSpacing.s) {
                    Toggle(isOn: $usesClinicianTarget) {
                        Text("I have a target from my clinician")
                            .font(.rafeSubheadline)
                            .foregroundStyle(RafeColor.textPrimary)
                    }
                    .tint(RafeColor.coral)
                    .rafeCard()

                    if usesClinicianTarget {
                        RafeNumberField(
                            label: "Daily target",
                            unit: "kcal",
                            placeholder: "e.g. 2000",
                            text: $targetText,
                            isValid: parsedTarget != nil
                        )
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
                .animation(.easeInOut(duration: 0.2), value: usesClinicianTarget)
            }
            .scrollBounceBehavior(.basedOnSize)

            RafePrimaryButton(
                title: usesClinicianTarget ? "Use this target" : "Remove target",
                action: save
            )
            .disabled(usesClinicianTarget && parsedTarget == nil)
            .padding(.horizontal, RafeSpacing.l)
            .padding(.bottom, RafeSpacing.l)
        }
        .presentationDragIndicator(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func save() {
        profile.clinicianProvidedTarget = parsedTarget
        try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
        dismiss()
    }
}

// MARK: - Quick weight log

/// A quick weight check-in opened from Profile's body-data card. Saving
/// keeps a timestamped entry for the trend sparkline and updates the
/// profile's current weight, which the target calculation already uses.
struct WeightLogSheet: View {

    let profile: WomanProfile

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var weightText: String

    init(profile: WomanProfile) {
        self.profile = profile
        _weightText = State(initialValue: Self.decimal(profile.currentWeightKilograms))
    }

    private var parsedWeight: Double? {
        guard let value = Double(weightText.replacingOccurrences(of: ",", with: ".")),
              (30...300).contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "Log weight",
                subtitle: "A quick check-in. Your daily target updates automatically.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.m) {
                    RafeNumberField(
                        label: "Today's weight",
                        unit: "kg",
                        placeholder: "e.g. 64.5",
                        text: $weightText,
                        isValid: parsedWeight != nil
                    )

                    RafeInfoNote(
                        iconName: "leaf",
                        text: "Small day-to-day changes are normal. Trends matter more than single readings — this is an educational record, never medical advice."
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)

            RafePrimaryButton(title: "Log weight", action: save)
                .disabled(parsedWeight == nil)
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func save() {
        guard let weight = parsedWeight,
              WeightStore.shared.log(weight) != nil else { return }
        profile.currentWeightKilograms = weight
        try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
        dismiss()
    }

    private static func decimal(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(value))"
            : "\(value)"
    }
}
