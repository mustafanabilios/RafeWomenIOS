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
        expect(pregnantSecond.explanation.contains("+340 kcal for your 2nd trimester"),
               "pregnant: explanation states the trimester extra")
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
        expect(pregnantLosing.explanation.contains("Weight loss is paused"),
               "pregnant: explanation states no deficit is applied")
        expect(pregnantLosing.explanation.contains("maintenance plus what your body needs"),
               "pregnant: explanation carries the maintenance rule")

        // MARK: Breastfeeding stage

        // The nursing extra is one typical average for every mode; the
        // deficit rules live in the CalorieTargetAdjuster's guardrails.
        let feedingExclusive = target(profile(
            stage: .breastfeeding,
            babyAgeMonths: 3,
            breastfeedingMode: .exclusive
        ))
        expect(feedingExclusive.estimatedCalories == expectedBaseCalories + 330,
               "breastfeeding: nursing adds a typical average of +330 kcal")
        expect(feedingExclusive.explanation.contains("+330 kcal for nursing."),
               "breastfeeding: explanation states the nursing extra")

        let feedingCombination = target(profile(
            stage: .breastfeeding,
            babyAgeMonths: 2,
            breastfeedingMode: .combination
        ))
        expect(feedingCombination.estimatedCalories == expectedBaseCalories + 330,
               "breastfeeding: combination feeding keeps the same typical average")

        // No aggressive weight loss while feeding: inside the first
        // eight weeks the deficit is removed entirely. (3 months ≈ 13
        // weeks, so the gentle cap applies here instead.)
        let feedingLosing = target(profile(
            stage: .breastfeeding,
            goal: .loseWeight,
            babyAgeMonths: 3,
            breastfeedingMode: .exclusive
        ))
        expect(feedingLosing.estimatedCalories == expectedBaseCalories + 330 - 300,
               "breastfeeding: any weight-loss adjustment is capped at a gentle 300 kcal")

        let feedingVeryEarly = target(profile(
            stage: .breastfeeding,
            goal: .loseWeight,
            babyAgeMonths: 1
        ))
        expect(feedingVeryEarly.estimatedCalories == expectedBaseCalories + 330,
               "breastfeeding: no weight-loss adjustment in the first weeks after birth")
        expect(feedingVeryEarly.explanation.contains("milk supply"),
               "breastfeeding: explanation states the early pause")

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
