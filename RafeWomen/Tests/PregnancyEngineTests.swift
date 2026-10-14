//
//  PregnancyEngineTests.swift
//  RafeWomen
//
//  Unit tests for the pure pregnancy engine. Fixed sample date
//  2026-10-13, due date 2027-01-31. Runs on every DEBUG launch.
//

import Foundation

enum PregnancyEngineTests {

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let calendar = Calendar.current

        func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
        }

        let now = day(2026, 10, 13)
        let due = day(2027, 1, 31)

        // MARK: Spec sample

        let sample = PregnancyEngine.snapshot(now: now, calendar: calendar, dueDate: due)
        expect(sample.daysUntilDue == 110, "pregnancy: 110 days to the 2027-01-31 due date")
        expect(sample.daysToGo == 110, "pregnancy: days to go matches days until due")
        expect(sample.week == 24, "pregnancy: due 2027-01-31 from 2026-10-13 is week 24")
        expect(sample.trimester == .second, "pregnancy: week 24 is in the second trimester")
        expect(!sample.isPastDue, "pregnancy: not past due before the due date")

        expect(PregnancyEngine.babySize(forWeek: 24) == "an ear of corn",
               "pregnancy: week 24 compares to an ear of corn")
        expect(PregnancyEngine.babySize(forWeek: 2) == "a poppy seed",
               "pregnancy: below the table the first entry is shown")

        // MARK: Trimester boundaries at fixed weeks

        let boundaries: [(Int, PregnancyTrimester)] = [
            (13, .first),
            (14, .second),
            (27, .second),
            (28, .third)
        ]
        for (week, expectedTrimester) in boundaries {
            let dueForWeek = calendar.date(byAdding: .day, value: 280 - 7 * week, to: now)!
            let weekSnapshot = PregnancyEngine.snapshot(now: now, calendar: calendar, dueDate: dueForWeek)
            expect(weekSnapshot.week == week, "pregnancy: week \(week) computes as week \(week)")
            expect(weekSnapshot.trimester == expectedTrimester, "pregnancy: week \(week) is in the expected trimester")
        }

        // MARK: Past due date does not crash and returns week 40

        let pastDue = PregnancyEngine.snapshot(
            now: now,
            calendar: calendar,
            dueDate: calendar.date(byAdding: .day, value: -10, to: now)!
        )
        expect(pastDue.isPastDue, "pregnancy: past due is detected")
        expect(pastDue.week == 40, "pregnancy: past due clamps to week 40 without crashing")
        expect(pastDue.daysToGo == 0, "pregnancy: no days to go when past due")
        expect(pastDue.trimester == .third, "pregnancy: past due reports the third trimester")

        // MARK: Valid due date editing range (today -14 ... today +280)

        let range = PregnancyEngine.validDueDateRange(now: now, calendar: calendar)
        let earliest = calendar.date(byAdding: .day, value: -14, to: calendar.startOfDay(for: now))!
        let latest = calendar.date(byAdding: .day, value: 280, to: calendar.startOfDay(for: now))!
        expect(calendar.isDate(range.lowerBound, inSameDayAs: earliest),
               "pregnancy: the due date range opens 14 days back")
        expect(calendar.isDate(range.upperBound, inSameDayAs: latest),
               "pregnancy: the due date range closes 280 days out")

        // MARK: Focus chips

        for trimester in [PregnancyTrimester.first, .second, .third] {
            expect(!PregnancyEngine.focusChips(forTrimester: trimester).isEmpty,
                   "pregnancy: focus chips exist for the trimester")
        }

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] PregnancyEngineTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}
