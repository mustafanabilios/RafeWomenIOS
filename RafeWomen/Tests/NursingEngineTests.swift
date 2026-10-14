//
//  NursingEngineTests.swift
//  RafeWomen
//
//  Unit tests for the pure nursing engine. Fixed sample date
//  2026-10-13, baby born 2026-07-21. Runs on every DEBUG launch.
//

import Foundation

enum NursingEngineTests {

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 12))!
        let birth = calendar.date(from: DateComponents(year: 2026, month: 7, day: 21, hour: 12))!

        // MARK: Spec sample

        let sample = NursingEngine.snapshot(now: now, calendar: calendar, birthDate: birth)
        expect(sample.ageDays == 84, "nursing: 2026-07-21 to 2026-10-13 is 84 days")
        expect(sample.ageWeeks == 12, "nursing: 84 days is 12 weeks")
        expect(abs(sample.progress - 12.0 / 26.0) < 0.0001, "nursing: progress is 12 / 26")

        let expectedSubtitle = "Born \(NursingEngine.birthDateString(birth)) · about 3 months"
        expect(sample.subtitle == expectedSubtitle,
               "nursing: the subtitle states the birth date and typical months")

        // MARK: Young baby branch (under 56 days shows the day count)

        let youngBirth = calendar.date(byAdding: .day, value: -30, to: now)!
        let young = NursingEngine.snapshot(now: now, calendar: calendar, birthDate: youngBirth)
        expect(young.ageDays == 30, "nursing: 30 days after birth")
        expect(young.ageWeeks == 4, "nursing: 30 days is 4 weeks")
        let youngSubtitle = "Born \(NursingEngine.birthDateString(youngBirth)) · 30 days old"
        expect(young.subtitle == youngSubtitle,
               "nursing: the first weeks state the exact day count")

        // MARK: Milestones

        let birthMilestone = sample.milestones.first(where: { $0.name == "Birth" })
        expect(birthMilestone?.isReached == true, "nursing: the birth milestone is reached")
        let threeMonths = sample.milestones.first(where: { $0.name == "3 months" })
        expect(threeMonths?.isReached == false, "nursing: 3 months is not reached at 84 days")
        let sixMonths = sample.milestones.first(where: { $0.name == "6 months" })
        expect(sixMonths?.isReached == false, "nursing: 6 months is not reached at 84 days")

        // MARK: Progress clamps at the window

        let older = NursingEngine.snapshot(
            now: now,
            calendar: calendar,
            birthDate: calendar.date(byAdding: .day, value: -400, to: now)!
        )
        expect(older.ageWeeks == 57, "nursing: 400 days is 57 weeks")
        expect(older.progress == 1.0, "nursing: progress clamps at the six-month window")

        // MARK: Milestones all reached later

        let laterMilestones = older.milestones
        expect(laterMilestones.allSatisfy { $0.isReached },
               "nursing: every milestone is reached later on")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] NursingEngineTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}
