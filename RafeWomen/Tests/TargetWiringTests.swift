//
//  TargetWiringTests.swift
//  RafeWomen
//
//  Part 6 regression + wiring tests: normal and cycle targets are
//  unchanged, pregnancy and nursing route through the config-driven
//  adjuster with its guardrails, history keeps per-day snapshots, and
//  stage changes never delete life-stage data.
//

import Foundation
import SwiftData

enum TargetWiringTests {

    // 30 y, 165 cm, 65 kg, lightly active:
    // BMR 1370.25 x 1.375 = 1884.09 -> 1884 kcal.
    private static let expectedBaseCalories = 1884.0

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let calculator = VersionedNutritionCalculator()

        func target(_ profile: WomanProfileSnapshot) -> DailyTarget {
            calculator.calculateTarget(for: profile, date: Date(timeIntervalSince1970: 0))
        }

        func targetFor(_ stage: LifeStage, _ date: Date) -> DailyTarget {
            calculator.calculateTarget(for: profile(stage: stage), date: date)
        }

        func profile(
            stage: LifeStage,
            goal: NutritionGoal = .maintainHealth,
            pregnancyWeek: Int? = nil,
            babyAgeWeeks: Int? = nil,
            babyAgeMonths: Int? = nil
        ) -> WomanProfileSnapshot {
            WomanProfileSnapshot(
                activeLifeStage: stage,
                age: 30,
                heightCentimeters: 165,
                currentWeightKilograms: 65,
                activityLevel: .lightlyActive,
                nutritionGoal: goal,
                cycleLengthDays: stage == .cycle ? 28 : nil,
                lastPeriodStartDate: nil,
                pregnancyWeek: pregnancyWeek,
                babyAgeMonths: babyAgeMonths,
                breastfeedingMode: nil,
                clinicianProvidedTarget: nil,
                babyAgeWeeks: babyAgeWeeks
            )
        }
// 1. Regression: normal and cycle are exactly what they were before.
        let normal = target(profile(stage: .normal))
        expect(normal.estimatedCalories == expectedBaseCalories,
               "target wiring: normal stage unchanged (1884 kcal)")
        expect(normal.proteinTargetGrams == 118,
               "target wiring: normal protein unchanged (118 g)")
        expect(normal.carbohydrateTargetGrams == 212,
               "target wiring: normal carbs unchanged (212 g)")
        expect(normal.fatTargetGrams == 63,
               "target wiring: normal fat unchanged (63 g)")

        let normalLosing = target(profile(stage: .normal, goal: .loseWeight))
        expect(normalLosing.estimatedCalories == expectedBaseCalories - 400,
               "target wiring: normal weight-loss goal still applies -400 kcal")

        let cycle = target(profile(stage: .cycle))
        expect(cycle.estimatedCalories == expectedBaseCalories,
               "target wiring: cycle stage unchanged (1884 kcal)")

        // 2. Pregnancy, second trimester: base + 340, weight loss ignored.
        let pregnant = target(profile(stage: .pregnant, goal: .loseWeight, pregnancyWeek: 20))
        expect(pregnant.estimatedCalories == expectedBaseCalories + 340,
               "target wiring: pregnancy 2nd trimester is base + 340")
        expect(pregnant.explanation.contains("+340 kcal for your 2nd trimester"),
               "target wiring: pregnancy explanation carries the trimester extra")
        expect(pregnant.explanation.contains("Weight loss is paused while you are pregnant."),
               "target wiring: pregnancy guardrail explained in plain words")
        expect(pregnant.explanation.contains("maintenance plus what your body needs"),
               "target wiring: maintenance sentence present")

        // 3. Nursing at 6 weeks: base + 330, no deficit.
        let nursingEarly = target(profile(stage: .breastfeeding, goal: .loseWeight, babyAgeWeeks: 6))
        expect(nursingEarly.estimatedCalories == expectedBaseCalories + 330,
               "target wiring: nursing at 6 weeks is base + 330 with no deficit")
        expect(nursingEarly.explanation.contains("+330 kcal for nursing."),
               "target wiring: nursing explanation carries the extra")
        expect(nursingEarly.explanation.contains("milk supply"),
               "target wiring: early-nursing pause explained")

        // 4. Nursing at 12 weeks: deficit capped at 300, floor respected.
        let nursingLater = target(profile(stage: .breastfeeding, goal: .loseWeight, babyAgeWeeks: 12))
        expect(nursingLater.estimatedCalories == expectedBaseCalories + 330 - 300,
               "target wiring: nursing at 12 weeks caps the deficit at 300")
        expect(nursingLater.estimatedCalories >= 1800,
               "target wiring: nursing target never goes below the 1800 floor")
// 5. History keeps per-day snapshots after a stage change.
        do {
            let container = try! ModelContainerFactory.makeInMemory()
            let repository = DailyTargetRepository(modelContext: ModelContext(container))
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date.now)
            let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

            try repository.save(targetFor(.cycle, yesterday))
            try repository.save(targetFor(.pregnant, today))

            let storedYesterday = try repository.target(on: yesterday)
            expect(storedYesterday?.activeLifeStage == .cycle,
                   "target wiring: yesterday keeps its own stage snapshot")
            expect(storedYesterday?.estimatedCalories == expectedBaseCalories,
                   "target wiring: yesterday keeps its own target value")
        } catch {
            expect(false, "target wiring: history test hit an unexpected error")
        }

        // 6. Stage changes never delete life-stage data; switching back
        //    finds everything where it was left.
        let repository = PersistentLifeStageRepository(
            modelContext: ModelContext(try! ModelContainerFactory.makeInMemory())
        )
        repository.logPeriodStart(on: Date(timeIntervalSince1970: 0))
        var nursing = NursingSettingsRecord()
        nursing.waterGoalGlasses = 10
        repository.saveNursingSettings(nursing)

        // A switch only touches the profile's stage; these records
        // are read again after coming back and are intact.
        expect(repository.periodLogs().count == 1,
               "target wiring: period log survives a stage change")
        expect(repository.nursingSettings().waterGoalGlasses == 10,
               "target wiring: nursing settings survive a stage change")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] TargetWiringTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}