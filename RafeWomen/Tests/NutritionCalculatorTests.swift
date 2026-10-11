//
//  NutritionCalculatorTests.swift
//  RafeWomen
//
//  Unit tests for the versioned nutrition calculator, covering all four
//  life stages, the clinician override, the supportive floor and the
//  macro split. This environment has no standalone test bundle, so the
//  suite is plain assertions collected into failures; it runs on every
//  DEBUG launch (see RafeWomenApp) and is reusable from future test
//  targets as-is.
//

import Foundation

enum NutritionCalculatorTests {

    // Expected baseline: 30 y, 165 cm, 65 kg, lightly active.
    // Mifflin-St Jeor (female): 10*65 + 6.25*165 - 5*30 - 161 = 1370.25
    // Times 1.375 = 1884.09375 -> rounds to 1884.
    private static let expectedBaseCalories = 1884.0

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let calculator = VersionedNutritionCalculator()

        func target(_ profile: WomanProfileSnapshot) -> DailyTarget {
            calculator.calculateTarget(
                for: profile,
                date: Date(timeIntervalSince1970: 0)
            )
        }

        func profile(
            stage: LifeStage,
            goal: NutritionGoal = .maintainHealth,
            activity: ActivityLevel = .lightlyActive,
            pregnancyWeek: Int? = nil,
            babyAgeMonths: Int? = nil,
            breastfeedingMode: BreastfeedingMode? = nil,
            clinicianTarget: Double? = nil
        ) -> WomanProfileSnapshot {
            WomanProfileSnapshot(
                activeLifeStage: stage,
                age: 30,
                heightCentimeters: 165,
                currentWeightKilograms: 65,
                activityLevel: activity,
                nutritionGoal: goal,
                cycleLengthDays: stage == .cycle ? 28 : nil,
                lastPeriodStartDate: nil,
                pregnancyWeek: pregnancyWeek,
                babyAgeMonths: babyAgeMonths,
                breastfeedingMode: breastfeedingMode,
                clinicianProvidedTarget: clinicianTarget
            )
        }

        // MARK: Normal stage

        let normal = target(profile(stage: .normal))
        expect(normal.estimatedCalories == expectedBaseCalories, "normal: base target is BMR x activity")
        expect(normal.activeLifeStage == .normal, "normal: stage is preserved on the target")
        expect(normal.minimumCalories == 1200, "normal: supportive floor is 1200 kcal")
        expect(!normal.explanation.isEmpty, "normal: explanation is present")
        expect(normal.isEducationalEstimate, "normal: target is marked as educational estimate")
        expect(normal.calculationVersion == VersionedNutritionCalculator.calculationVersion,
               "normal: calculation version is stored")

        // Goal adjustments apply outside pregnancy and breastfeeding.
        let normalLosing = target(profile(stage: .normal, goal: .loseWeight))
        expect(normalLosing.estimatedCalories == expectedBaseCalories - 400,
               "normal: gentle weight-loss adjustment is -400 kcal")
        let normalGaining = target(profile(stage: .normal, goal: .gainMuscle))
        expect(normalGaining.estimatedCalories == expectedBaseCalories + 300,
               "normal: strength goal adds +300 kcal")

        // MARK: Cycle stage

        let cycle = target(profile(stage: .cycle))
        expect(cycle.estimatedCalories == expectedBaseCalories,
               "cycle: base target stays steady across the cycle in this version")
        expect(cycle.explanation.contains("cycle"),
               "cycle: explanation mentions cycle context")

        // MARK: Pregnant stage

        let pregnantSecond = target(profile(stage: .pregnant, pregnancyWeek: 20))
        expect(pregnantSecond.estimatedCalories == expectedBaseCalories + 340,
               "pregnant: second trimester adds a conservative +340 kcal")
        let pregnantThird = target(profile(stage: .pregnant, pregnancyWeek: 32))
        expect(pregnantThird.estimatedCalories == expectedBaseCalories + 450,
               "pregnant: third trimester adds a conservative +450 kcal")
        let pregnantFirst = target(profile(stage: .pregnant, pregnancyWeek: 6))
        expect(pregnantFirst.estimatedCalories == expectedBaseCalories,
               "pregnant: first trimester needs no additional energy")

        // No aggressive weight loss during pregnancy, whatever the goal.
        let pregnantLosing = target(profile(stage: .pregnant, goal: .loseWeight, pregnancyWeek: 20))
        expect(pregnantLosing.estimatedCalories == expectedBaseCalories + 340,
               "pregnant: weight-loss goal is ignored during pregnancy")
        expect(pregnantLosing.explanation.contains("No weight-loss"),
               "pregnant: explanation states no deficit is applied")

        // MARK: Breastfeeding stage

        let feedingExclusive = target(profile(
            stage: .breastfeeding,
            babyAgeMonths: 3,
            breastfeedingMode: .exclusive
        ))
        expect(feedingExclusive.estimatedCalories == expectedBaseCalories + 400,
               "breastfeeding: exclusive feeding adds a conservative +400 kcal")

        let feedingCombination = target(profile(
            stage: .breastfeeding,
            babyAgeMonths: 2,
            breastfeedingMode: .combination
        ))
        expect(feedingCombination.estimatedCalories == expectedBaseCalories + 300,
               "breastfeeding: combination feeding adds +300 kcal")

        let feedingSupplementing = target(profile(
            stage: .breastfeeding,
            babyAgeMonths: 4,
            breastfeedingMode: .supplementing
        ))
        expect(feedingSupplementing.estimatedCalories == expectedBaseCalories + 200,
               "breastfeeding: mostly-formula feeding adds +200 kcal")

        // From six months, milk needs ease as solids begin.
        let feedingLater = target(profile(
            stage: .breastfeeding,
            babyAgeMonths: 8,
            breastfeedingMode: .exclusive
        ))
        expect(feedingLater.estimatedCalories == expectedBaseCalories + 300,
               "breastfeeding: after six months the addition eases by 100 kcal")

        // No aggressive weight loss while feeding either.
        let feedingLosing = target(profile(
            stage: .breastfeeding,
            goal: .loseWeight,
            babyAgeMonths: 3,
            breastfeedingMode: .exclusive
        ))
        expect(feedingLosing.estimatedCalories == expectedBaseCalories + 400,
               "breastfeeding: weight-loss goal is ignored while feeding")

        // MARK: Clinician override

        let overridden = target(profile(
            stage: .pregnant,
            goal: .loseWeight,
            pregnancyWeek: 20,
            clinicianTarget: 2100
        ))
        expect(overridden.estimatedCalories == 2100,
               "override: clinician target takes precedence over every estimate")
        expect(overridden.explanation.contains("clinician"),
               "override: explanation credits the clinician-provided target")

        // MARK: Supportive floor

        let smallProfile = WomanProfileSnapshot(
            activeLifeStage: .normal,
            age: 60,
            heightCentimeters: 140,
            currentWeightKilograms: 40,
            activityLevel: .sedentary,
            nutritionGoal: .loseWeight,
            cycleLengthDays: nil,
            lastPeriodStartDate: nil,
            pregnancyWeek: nil,
            babyAgeMonths: nil,
            breastfeedingMode: nil,
            clinicianProvidedTarget: nil
        )
        let floored = target(smallProfile)
        expect(floored.estimatedCalories == 1200,
               "floor: low estimates are gently raised to the supportive minimum")

        // MARK: Macro split sanity

        let macroTarget = target(profile(stage: .normal))
        let macroCalories = macroTarget.proteinTargetGrams * 4
            + macroTarget.carbohydrateTargetGrams * 4
            + macroTarget.fatTargetGrams * 9
        expect(abs(macroCalories - macroTarget.estimatedCalories) < 12,
               "macros: protein, carbohydrate and fat account for the target")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] NutritionCalculatorTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        // Same as the add-meal suite: report in the console only, since
        // this runs inside the production launch path.
        return failures
    }
}
