//
//  CycleEngineTests.swift
//  RafeWomen
//
//  Unit tests for the pure cycle engine. This environment has no
//  standalone test bundle, so the suite is plain assertions collected
//  into failures; it runs on every DEBUG launch (see RafeWomenApp) and
//  is reusable from future test targets as-is. Fixed sample date:
//  2026-10-13; a DST-crossing case is included.
//

import Foundation

enum CycleEngineTests {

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

        func record(_ start: Date, _ end: Date? = nil) -> PeriodLogRecord {
            PeriodLogRecord(
                id: UUID(),
                startDate: calendar.startOfDay(for: start),
                endDate: end.map { calendar.startOfDay(for: $0) }
            )
        }

        func sameDay(_ a: Date, _ b: Date) -> Bool {
            calendar.isDate(a, inSameDayAs: b)
        }

        let settings = CycleSettingsRecord()
        let now = day(2026, 10, 13)

        // MARK: Spec sample: last start 2026-09-22, length 28, period 5

        let sample = CycleEngine.snapshot(
            now: now,
            calendar: calendar,
            logs: [record(day(2026, 9, 22))],
            settings: settings
        )
        expect(sample.hasData, "cycle: one period log gives hasData true")
        expect(sample.cycleLength == 28, "cycle: a log without gaps uses the typical cycle length")
        expect(sample.periodLength == 5, "cycle: period length comes from settings")
        expect(sample.dayOfCycle == 22, "cycle: 2026-09-22 to 2026-10-13 is day 22")
        expect(sample.phase == .luteal, "cycle: day 22 is luteal")
        expect(sameDay(sample.nextPeriodEstimate ?? .distantPast, day(2026, 10, 20)),
               "cycle: next period estimate is 2026-10-20")
        expect(sample.uncertaintyDays == 2, "cycle: default uncertainty is 2 days")
        expect(sample.daysUntilNext == 7, "cycle: seven days until the next period estimate")
        expect(sample.lateness == .notLate, "cycle: day 22 of a 28-day cycle is not late")

        if let range = sample.lastPeriodRange {
            expect(sameDay(range.lowerBound, day(2026, 9, 22)),
                   "cycle: last period range starts on the logged start")
            expect(sameDay(range.upperBound, day(2026, 9, 26)),
                   "cycle: last period range ends after the period length")
        } else {
            expect(false, "cycle: last period range is present")
        }

        expect(sample.tickStates.count == 28, "cycle: one tick per cycle day")
        expect(sample.tickStates[0] == .period, "cycle: day 1 tick is period")
        expect(sample.tickStates[4] == .period, "cycle: day 5 tick is period")
        expect(sample.tickStates[5] == .passed, "cycle: day 6 tick is passed")
        expect(sample.tickStates[21] == .today, "cycle: day 22 tick is today")
        expect(sample.tickStates[27] == .future, "cycle: day 28 tick is future")

        // MARK: Phase boundaries

        let phaseCases: [(Int, CyclePhase)] = [
            (5, .menstrual),
            (6, .follicular),
            (13, .follicular),
            (14, .midCycle),
            (16, .midCycle),
            (17, .luteal)
        ]
        for (dayNumber, expectedPhase) in phaseCases {
            let nowForDay = calendar.date(byAdding: .day, value: dayNumber - 1, to: day(2026, 9, 22))!
            let phaseSnapshot = CycleEngine.snapshot(
                now: nowForDay,
                calendar: calendar,
                logs: [record(day(2026, 9, 22))],
                settings: settings
            )
            expect(phaseSnapshot.phase == expectedPhase, "cycle: day \(dayNumber) reports the expected phase")
        }

        // MARK: Lateness (day 31 reports 3 days late)

        let late = CycleEngine.snapshot(
            now: day(2026, 10, 22),
            calendar: calendar,
            logs: [record(day(2026, 9, 22))],
            settings: settings
        )
        expect(late.dayOfCycle == 31, "cycle: 30 days after the last start is day 31")
        expect(late.lateness == .late(days: 3), "cycle: day 31 reports 3 days late")
        expect(late.daysUntilNext == -2, "cycle: the estimate passed two days ago")

        // MARK: No logs

        let empty = CycleEngine.snapshot(now: now, calendar: calendar, logs: [], settings: settings)
        expect(!empty.hasData, "cycle: no logs gives hasData false")
        expect(empty.phase == nil, "cycle: no logs means no phase is computed")
        expect(empty.nextPeriodEstimate == nil, "cycle: no logs means no prediction")
        expect(empty.lateness == nil, "cycle: no logs means no lateness")
        expect(empty.tickStates.isEmpty, "cycle: no logs means no ticks")

        // MARK: Median cycle length (gaps 27, 28, 30 -> 28)

        let median = CycleEngine.snapshot(
            now: day(2026, 11, 26),
            calendar: calendar,
            logs: [
                record(day(2026, 9, 1)),
                record(day(2026, 9, 28)),
                record(day(2026, 10, 26)),
                record(day(2026, 11, 25))
            ],
            settings: settings
        )
        expect(median.cycleLength == 28, "cycle: median of gaps 27, 28, 30 is 28")

        // MARK: Period length from a logged end date

        let ended = CycleEngine.snapshot(
            now: now,
            calendar: calendar,
            logs: [record(day(2026, 9, 22), day(2026, 9, 27))],
            settings: settings
        )
        expect(ended.periodLength == 6, "cycle: a logged end date sets the period length")

        // MARK: DST crossing (America/New_York, DST ends 2026-11-01)

        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let dstStart = newYork.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: 12))!
        let dstNow = newYork.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12))!
        let dst = CycleEngine.snapshot(
            now: dstNow,
            calendar: newYork,
            logs: [PeriodLogRecord(id: UUID(), startDate: dstStart, endDate: nil)],
            settings: settings
        )
        expect(dst.dayOfCycle == 17, "cycle: day counting survives a DST crossing")
        expect(dst.cycleLength == 28, "cycle: cycle length stays stable across DST")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] CycleEngineTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}
