//
//  NutritionCalculator.swift
//  RafeWomen
//
//  Versioned, transparent daily energy target calculation. The formula
//  is deliberately conservative: pregnancy and breastfeeding never
//  receive a weight-loss deficit, and stage adjustments are configurable
//  so clinician-reviewed rules can replace them later.
//

import Foundation

protocol NutritionCalculating {
    func calculateTarget(for profile: WomanProfileSnapshot, date: Date) -> DailyTarget
}

struct VersionedNutritionCalculator: NutritionCalculating {

    /// Bumped whenever the formula or its constants change, so stored
    /// targets keep the version that produced them.
    static let calculationVersion = "1.1.0"

    /// Conservative, configurable adjustments. Replacing these with
    /// clinician-reviewed values later requires no call-site changes.
    struct ConservativeAdjustments: Sendable {
        var secondTrimesterAdditionalCalories: Double = 340
        var thirdTrimesterAdditionalCalories: Double = 450
        var breastfeedingAdditionalCalories: [BreastfeedingMode: Double] = [
            .exclusive: 400,
            .combination: 300,
            .supplementing: 200
        ]
        /// From six months on, milk needs gradually ease as solids begin.
        var breastfeedingReductionAfterSixMonths: Double = 100
        var goalCalorieAdjustments: [NutritionGoal: Double] = [
            .loseWeight: -400,
            .maintainHealth: 0,
            .gainMuscle: 300
        ]
        var minimumCaloriesByStage: [LifeStage: Double] = [
            .normal: 1200,
            .cycle: 1200,
            .pregnant: 1500,
            .breastfeeding: 1500
        ]
        var proteinShare = 0.25
        var carbohydrateShare = 0.45
        var fatShare = 0.30
    }

    private let adjustments: ConservativeAdjustments

    init(adjustments: ConservativeAdjustments = ConservativeAdjustments()) {
        self.adjustments = adjustments
    }

    func calculateTarget(for profile: WomanProfileSnapshot, date: Date) -> DailyTarget {
        var notes: [String] = []

        // 1. Resting energy (Mifflin-St Jeor, female equation).
        let bmr = Self.mifflinStJeorBMR(
            weightKilograms: profile.currentWeightKilograms,
            heightCentimeters: profile.heightCentimeters,
            ageYears: profile.age
        )
        var calories = bmr
        notes.append("Resting energy (Mifflin-St Jeor): \(Self.calories(bmr)) kcal.")

        // 2. Activity.
        let factor = profile.activityLevel.factor
        calories *= factor
        notes.append("Activity (\(profile.activityLevel.title.lowercased())) multiplies this by \(String(format: "%.2f", factor)).")

        // 3. Goal. Weight loss never applies during pregnancy; nursing
        // applies only its guarded deficit through CalorieTargetAdjuster.
        // Normal and cycle behave exactly as they always have.
        let isCarryingOrFeeding = profile.activeLifeStage == .pregnant || profile.activeLifeStage == .breastfeeding
        let goalAdjustment = adjustments.goalCalorieAdjustments[profile.nutritionGoal] ?? 0
        let goalDeficit = max(-Int(goalAdjustment.rounded()), 0)
        if !isCarryingOrFeeding, let goalAdjustment = adjustments.goalCalorieAdjustments[profile.nutritionGoal], goalAdjustment != 0 {
            calories += goalAdjustment
            notes.append("Your goal (\(profile.nutritionGoal.title.lowercased())) adjusts this by \(Self.signedCalories(goalAdjustment)).")
        }

        // 4. Stage adjustments. Pregnancy and nursing route through the
        // config-driven CalorieTargetAdjuster (the same extras and
        // guardrails every screen shows); normal and cycle are unchanged.
        switch profile.activeLifeStage {
        case .normal:
            break
        case .cycle:
            notes.append("Your cycle is kept as context; the base target stays steady across your cycle in this version.")
        case .pregnant:
            let trimester = LifeStageClinicalConfig.Pregnancy.trimester(forWeek: profile.pregnancyWeek ?? 1)
            let adjusted = CalorieTargetAdjuster().adjust(
                baseTarget: Int(calories.rounded()),
                goalDeficit: 0,
                stage: .pregnant,
                trimester: trimester,
                babyAgeWeeks: nil
            )
            calories = Double(adjusted.total)
            notes.append(Self.pregnancyExtraNote(trimester: trimester, extra: adjusted.extra))
            if goalDeficit > 0 {
                notes.append("Weight loss is paused while you are pregnant.")
            }
            notes.append(LifeStageClinicalConfig.TargetNotes.stageMaintain)
        case .breastfeeding:
            let babyAgeWeeks = profile.babyAgeWeeks
                ?? profile.babyAgeMonths.map { months in
                    Int((Double(months) * 30.44 / 7.0).rounded(.down))
                }
            let adjusted = CalorieTargetAdjuster().adjust(
                baseTarget: Int(calories.rounded()),
                goalDeficit: goalDeficit,
                stage: .breastfeeding,
                trimester: nil,
                babyAgeWeeks: babyAgeWeeks
            )
            calories = Double(adjusted.total)
            notes.append("+\(LifeStageClinicalConfig.Calories.nursingAdditionalCalories) kcal for nursing.")
            notes.append(contentsOf: Self.nursingGuardrailNotes(noteKey: adjusted.noteKey))
            notes.append(LifeStageClinicalConfig.TargetNotes.stageMaintain)
        }

        // 5. Supportive floor, then clinician precedence.
        let minimum = profile.activeLifeStage == .breastfeeding
            ? Double(LifeStageClinicalConfig.Guardrails.nursingFloorKcal)
            : (adjustments.minimumCaloriesByStage[profile.activeLifeStage] ?? 1200)
        var usedClinicianTarget = false
        if let clinicianTarget = profile.clinicianProvidedTarget, clinicianTarget > 0 {
            calories = clinicianTarget
            usedClinicianTarget = true
            notes.append("Using the target your clinician provided (\(Self.calories(clinicianTarget)) kcal); it always takes precedence over any estimate.")
        } else if calories < minimum {
            calories = minimum
            notes.append("The estimate was gently raised to a supportive minimum of \(Self.calories(minimum)) kcal.")
        }

        // 6. Macro split.
        let proteinGrams = calories * adjustments.proteinShare / 4
        let carbohydrateGrams = calories * adjustments.carbohydrateShare / 4
        let fatGrams = calories * adjustments.fatShare / 9

        var explanation = "This is an educational estimate, not medical advice.\n"
        explanation += notes.map { "• " + $0 }.joined(separator: "\n")
        explanation += "\n• Protein, carbohydrate and fat targets follow a balanced \(Self.percent(adjustments.proteinShare))/\(Self.percent(adjustments.carbohydrateShare))/\(Self.percent(adjustments.fatShare)) split."

        return DailyTarget(
            date: date,
            estimatedCalories: calories.rounded(),
            minimumCalories: minimum,
            proteinTargetGrams: proteinGrams.rounded(),
            carbohydrateTargetGrams: carbohydrateGrams.rounded(),
            fatTargetGrams: fatGrams.rounded(),
            activeLifeStage: profile.activeLifeStage,
            explanation: explanation,
            isEducationalEstimate: true,
            calculationVersion: Self.calculationVersion
        )
    }

    /// The trimester extra, phrased the way the cards show it.
    private static func pregnancyExtraNote(trimester: PregnancyTrimester, extra: Int) -> String {
        switch trimester {
        case .first:
            return "In the first trimester no additional energy is needed; your base target stands."
        case .second:
            return "+\(LifeStageClinicalConfig.Calories.pregnancyAdditionalCalories(for: trimester)) kcal for your 2nd trimester."
        case .third:
            return "+\(LifeStageClinicalConfig.Calories.pregnancyAdditionalCalories(for: trimester)) kcal for your 3rd trimester."
        }
    }

    /// Plain-words guardrail copy per adjuster outcome. The at-floor
    /// outcome has already said how much was added; the floor note
    /// explains the safety net itself.
    private static func nursingGuardrailNotes(noteKey: String) -> [String] {
        let floor = LifeStageClinicalConfig.Guardrails.nursingFloorKcal
        let maxDeficit = LifeStageClinicalConfig.Guardrails.nursingMaxDeficitKcal
        switch noteKey {
        case CalorieTargetAdjuster.NoteKey.nursingAtFloor:
            return ["Your target was gently raised to a supportive \(calories(Double(floor))) kcal floor."]
        case CalorieTargetAdjuster.NoteKey.nursingWithDeficit:
            return ["Your weight-loss goal is applied gently — at most \(calories(Double(maxDeficit))) kcal — and your target never goes below \(calories(Double(floor))) kcal."]
        default:
            return ["Weight loss is paused for now to protect your milk supply."]
        }
    }

    /// Female Mifflin-St Jeor resting energy equation.
    static func mifflinStJeorBMR(weightKilograms: Double, heightCentimeters: Double, ageYears: Int) -> Double {
        10 * weightKilograms + 6.25 * heightCentimeters - 5 * Double(ageYears) - 161
    }

    // MARK: - Formatting helpers

    private static func calories(_ value: Double) -> String {
        Int(value.rounded()).formatted()
    }

    private static func signedCalories(_ value: Double) -> String {
        value >= 0 ? "+\(calories(value))" : calories(value)
    }

    private static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}
