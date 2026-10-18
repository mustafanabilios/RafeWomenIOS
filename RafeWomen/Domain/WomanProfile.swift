//
//  WomanProfile.swift
//  RafeWomen
//
//  The local profile aggregate. The SwiftData model stores enums as raw
//  values for durability, and exposes typed accessors. A lightweight
//  value snapshot feeds the calculator and services so the domain stays
//  independent of persistence.
//

import Foundation
import SwiftData

@Model
final class WomanProfile {

    // Defaults keep every attribute CloudKit-syncable (SwiftData iCloud
    // sync requires optional or defaulted attributes).
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    private var activeLifeStageRaw: String = LifeStage.normal.rawValue
    var age: Int = 30
    var heightCentimeters: Double = 165
    var currentWeightKilograms: Double = 65
    private var activityLevelRaw: String = ActivityLevel.lightlyActive.rawValue
    private var nutritionGoalRaw: String = NutritionGoal.maintainHealth.rawValue

    var cycleLengthDays: Int?
    var lastPeriodStartDate: Date?
    var pregnancyWeek: Int?
    var babyAgeMonths: Int?
    private var breastfeedingModeRaw: String?

    var clinicianProvidedTarget: Double?

    var isOnboardingComplete: Bool = false
    var hasSeenTargetExplanation: Bool = false

    init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        updatedAt: Date = .now,
        activeLifeStage: LifeStage = .normal,
        age: Int = 30,
        heightCentimeters: Double = 165,
        currentWeightKilograms: Double = 65,
        activityLevel: ActivityLevel = .lightlyActive,
        nutritionGoal: NutritionGoal = .maintainHealth,
        cycleLengthDays: Int? = nil,
        lastPeriodStartDate: Date? = nil,
        pregnancyWeek: Int? = nil,
        babyAgeMonths: Int? = nil,
        breastfeedingMode: BreastfeedingMode? = nil,
        clinicianProvidedTarget: Double? = nil,
        isOnboardingComplete: Bool = false,
        hasSeenTargetExplanation: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.activeLifeStageRaw = activeLifeStage.rawValue
        self.age = age
        self.heightCentimeters = heightCentimeters
        self.currentWeightKilograms = currentWeightKilograms
        self.activityLevelRaw = activityLevel.rawValue
        self.nutritionGoalRaw = nutritionGoal.rawValue
        self.cycleLengthDays = cycleLengthDays
        self.lastPeriodStartDate = lastPeriodStartDate
        self.pregnancyWeek = pregnancyWeek
        self.babyAgeMonths = babyAgeMonths
        self.breastfeedingModeRaw = breastfeedingMode?.rawValue
        self.clinicianProvidedTarget = clinicianProvidedTarget
        self.isOnboardingComplete = isOnboardingComplete
        self.hasSeenTargetExplanation = hasSeenTargetExplanation
    }

    /// Creates a profile from a completed onboarding draft.
    convenience init(draft: WomanProfileDraft) {
        self.init(
            activeLifeStage: draft.lifeStage ?? .normal,
            age: draft.age ?? 30,
            heightCentimeters: draft.heightCentimeters ?? 165,
            currentWeightKilograms: draft.currentWeightKilograms ?? 65,
            activityLevel: draft.activityLevel ?? .lightlyActive,
            nutritionGoal: draft.nutritionGoal ?? .maintainHealth,
            cycleLengthDays: draft.cycleLengthDays,
            lastPeriodStartDate: draft.lastPeriodStartDate,
            pregnancyWeek: draft.pregnancyWeek,
            babyAgeMonths: draft.babyAgeMonths,
            breastfeedingMode: draft.breastfeedingMode,
            clinicianProvidedTarget: draft.clinicianProvidedTarget,
            isOnboardingComplete: true,
            hasSeenTargetExplanation: true
        )
    }

    // MARK: - Typed accessors

    var activeLifeStage: LifeStage {
        get { LifeStage(rawValue: activeLifeStageRaw) ?? .normal }
        set { activeLifeStageRaw = newValue.rawValue }
    }

    var activityLevel: ActivityLevel {
        get { ActivityLevel(rawValue: activityLevelRaw) ?? .lightlyActive }
        set { activityLevelRaw = newValue.rawValue }
    }

    var nutritionGoal: NutritionGoal {
        get { NutritionGoal(rawValue: nutritionGoalRaw) ?? .maintainHealth }
        set { nutritionGoalRaw = newValue.rawValue }
    }

    var breastfeedingMode: BreastfeedingMode? {
        get { breastfeedingModeRaw.flatMap(BreastfeedingMode.init(rawValue:)) }
        set { breastfeedingModeRaw = newValue?.rawValue }
    }

    /// Value snapshot for calculators and future services; keeps the
    /// domain layer free of SwiftData types.
    func makeSnapshot() -> WomanProfileSnapshot {
        WomanProfileSnapshot(
            activeLifeStage: activeLifeStage,
            age: age,
            heightCentimeters: heightCentimeters,
            currentWeightKilograms: currentWeightKilograms,
            activityLevel: activityLevel,
            nutritionGoal: nutritionGoal,
            cycleLengthDays: cycleLengthDays,
            lastPeriodStartDate: lastPeriodStartDate,
            pregnancyWeek: pregnancyWeek,
            babyAgeMonths: babyAgeMonths,
            breastfeedingMode: breastfeedingMode,
            clinicianProvidedTarget: clinicianProvidedTarget
        )
    }
}

// MARK: - Value types

/// Immutable value view of a profile, safe to pass into services.
struct WomanProfileSnapshot: Equatable, Sendable {
    var activeLifeStage: LifeStage
    var age: Int
    var heightCentimeters: Double
    var currentWeightKilograms: Double
    var activityLevel: ActivityLevel
    var nutritionGoal: NutritionGoal
    var cycleLengthDays: Int?
    var lastPeriodStartDate: Date?
    var pregnancyWeek: Int?
    var babyAgeMonths: Int?
    var breastfeedingMode: BreastfeedingMode?
    var clinicianProvidedTarget: Double?
    /// The baby's real age in weeks when known from the nursing card's
    /// birth date; callers may pass it so the calculator's nursing
    /// guardrails use the actual age instead of the onboarding estimate.
    var babyAgeWeeks: Int? = nil
}

/// In-progress onboarding answers. Fields the user has not reached yet
/// stay unset; validation lives here so views stay declarative.
struct WomanProfileDraft {
    var lifeStage: LifeStage?
    var ageText = ""
    var heightText = ""
    var weightText = ""
    var activityLevel: ActivityLevel?
    var nutritionGoal: NutritionGoal?

    // Cycle context
    var cycleLengthText = ""
    var tracksLastPeriod = false
    var lastPeriodStartDate = Date.now

    // Pregnancy context
    var pregnancyWeek = 8

    // Breastfeeding context
    var babyAgeMonths = 3
    var breastfeedingMode: BreastfeedingMode?

    // Clinician-provided target override
    var usesClinicianTarget = false
    var clinicianTargetText = ""

    var age: Int? {
        guard let age = Int(ageText), (13...90).contains(age) else { return nil }
        return age
    }

    var heightCentimeters: Double? {
        guard let height = parseDecimal(heightText), (120...220).contains(height) else { return nil }
        return height
    }

    var currentWeightKilograms: Double? {
        guard let weight = parseDecimal(weightText), (35...300).contains(weight) else { return nil }
        return weight
    }

    var cycleLengthDays: Int? {
        guard let days = Int(cycleLengthText), (20...60).contains(days) else { return nil }
        return days
    }

    var clinicianProvidedTarget: Double? {
        guard usesClinicianTarget,
              let target = parseDecimal(clinicianTargetText),
              (800...6000).contains(target) else { return nil }
        return target
    }

    func snapshot() -> WomanProfileSnapshot {
        WomanProfileSnapshot(
            activeLifeStage: lifeStage ?? .normal,
            age: age ?? 30,
            heightCentimeters: heightCentimeters ?? 165,
            currentWeightKilograms: currentWeightKilograms ?? 65,
            activityLevel: activityLevel ?? .lightlyActive,
            nutritionGoal: nutritionGoal ?? .maintainHealth,
            cycleLengthDays: cycleLengthDays,
            lastPeriodStartDate: tracksLastPeriod ? lastPeriodStartDate : nil,
            pregnancyWeek: lifeStage == .pregnant ? pregnancyWeek : nil,
            babyAgeMonths: lifeStage == .breastfeeding ? babyAgeMonths : nil,
            breastfeedingMode: lifeStage == .breastfeeding ? breastfeedingMode : nil,
            clinicianProvidedTarget: clinicianProvidedTarget
        )
    }

    private func parseDecimal(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }
}
