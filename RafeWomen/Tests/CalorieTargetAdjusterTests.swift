//
//  CalorieTargetAdjusterTests.swift
//  RafeWomen
//
//  Unit tests for the stage-aware target adjuster and its guardrails.
//  Base sample target 2224 kcal. Runs on every DEBUG launch.
//

import Foundation

enum CalorieTargetAdjusterTests {

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let adjuster = CalorieTargetAdjuster()
        let base = 2224

        // MARK: Pregnancy extras

        let second = adjuster.adjust(
            baseTarget: base, goalDeficit: 0,
            stage: .pregnant, trimester: .second, babyAgeWeeks: nil
        )
        expect(second.total == 2564, "calories: the second trimester gives 2564 (base 2224 + 340)")
        expect(second.extra == 340, "calories: the second-trimester extra is 340")

        let third = adjuster.adjust(
            baseTarget: base, goalDeficit: 0,
            stage: .pregnant, trimester: .third, babyAgeWeeks: nil
        )
        expect(third.total == 2674, "calories: the third trimester gives 2674 (base 2224 + 450)")
        expect(third.extra == 450, "calories: the third-trimester extra is 450")

        let first = adjuster.adjust(
            baseTarget: base, goalDeficit: 0,
            stage: .pregnant, trimester: .first, babyAgeWeeks: nil
        )
        expect(first.total == base, "calories: the first trimester adds nothing")
        expect(first.extra == 0, "calories: the first-trimester extra is 0")

        // MARK: Weight loss is ignored during pregnancy

        let pregnantLosing = adjuster.adjust(
            baseTarget: base, goalDeficit: 400,
            stage: .pregnant, trimester: .second, babyAgeWeeks: nil
        )
        expect(pregnantLosing.total == 2564,
               "calories: a weight-loss goal is ignored during pregnancy")

        // MARK: Nursing

        let nursing = adjuster.adjust(
            baseTarget: base, goalDeficit: 0,
            stage: .breastfeeding, trimester: nil, babyAgeWeeks: 12
        )
        expect(nursing.total == 2554, "calories: nursing at 12 weeks gives 2554 (base 2224 + 330)")
        expect(nursing.extra == 330, "calories: the nursing extra is 330")

        // At eight weeks the goal picker still hides Lose; the engine also
        // keeps a directly supplied deficit paused through week eight.
        let nursingAtEightWeeks = adjuster.adjust(
            baseTarget: base, goalDeficit: 400,
            stage: .breastfeeding, trimester: nil, babyAgeWeeks: 8
        )
        expect(nursingAtEightWeeks.total == 2554,
               "calories: no deficit applies at eight weeks of nursing")

        // Nursing at 6 weeks: the deficit is ignored entirely.

        let nursingEarly = adjuster.adjust(
            baseTarget: base, goalDeficit: 400,
            stage: .breastfeeding, trimester: nil, babyAgeWeeks: 6
        )
        expect(nursingEarly.total == 2554,
               "calories: no deficit applies in the first eight weeks of nursing")

        // Nursing at 12 weeks with a weight-loss goal: capped deficit.

        let nursingLosing = adjuster.adjust(
            baseTarget: base, goalDeficit: 400,
            stage: .breastfeeding, trimester: nil, babyAgeWeeks: 12
        )
        expect(nursingLosing.total == 2254,
               "calories: after eight weeks a deficit capped at 300 may apply")
        expect(nursingLosing.extra == 30,
               "calories: the extra reports the net stage addition after the deficit")

        // A deficit larger than the cap stays capped.

        let capped = adjuster.adjust(
            baseTarget: base, goalDeficit: 900,
            stage: .breastfeeding, trimester: nil, babyAgeWeeks: 20
        )
        expect(capped.total == 2254,
               "calories: the nursing deficit never exceeds 300")

        // The nursing floor holds.

        let floored = adjuster.adjust(
            baseTarget: 1650, goalDeficit: 400,
            stage: .breastfeeding, trimester: nil, babyAgeWeeks: 12
        )
        expect(floored.total == 1800,
               "calories: the nursing target never falls below 1800")

        // MARK: Normal and cycle stages keep the base target

        let normal = adjuster.adjust(
            baseTarget: base, goalDeficit: 400,
            stage: .normal, trimester: nil, babyAgeWeeks: nil
        )
        expect(normal.total == base, "calories: the normal stage keeps the base target")
        expect(normal.extra == 0, "calories: the normal stage extra is 0")

        let cycle = adjuster.adjust(
            baseTarget: base, goalDeficit: 0,
            stage: .cycle, trimester: nil, babyAgeWeeks: nil
        )
        expect(cycle.total == base, "calories: the cycle stage keeps the base target")
        expect(cycle.extra == 0, "calories: the cycle stage extra is 0")

        // MARK: Note keys are distinct for explanation copy

        expect(second.noteKey == CalorieTargetAdjuster.NoteKey.pregnancySecondTrimester,
               "calories: the second trimester has its own note key")
        expect(nursing.noteKey == CalorieTargetAdjuster.NoteKey.nursing,
               "calories: plain nursing has its own note key")
        expect(nursingLosing.noteKey == CalorieTargetAdjuster.NoteKey.nursingWithDeficit,
               "calories: nursing with a deficit has its own note key")
        expect(floored.noteKey == CalorieTargetAdjuster.NoteKey.nursingAtFloor,
               "calories: the nursing floor has its own note key")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] CalorieTargetAdjusterTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}
