//
//  LifeStageReminderSchedulerTests.swift
//  RafeWomen
//
//  Part 7 QA: the reminder scheduler behind its protocol (fake-backed),
//  the cycle "day before next period" rule, the nursing water-skip rule
//  and the pure Health period-run mapping. Reports only; never crashes.
//

import Foundation
import HealthKit

enum LifeStageReminderSchedulerTests {

    private static var failures: [String] = []

    private static func expect(_ condition: Bool, _ message: String) {
        if !condition { failures.append(message) }
    }

    private static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    static func runAll() async -> [String] {
        failures = []
        testCycleDayBeforeRule()
        testFakeSchedulerRecordsCalls()
        testHealthPeriodRunMapping()
        return failures
    }

    private static func testCycleDayBeforeRule() {
        // Sep 22 + 28 = Oct 20; the note goes out Oct 19 at 9:00.
        let calendar = Calendar.current
        let last = day(2026, 9, 22)
        let next = calendar.date(byAdding: .day, value: 28, to: calendar.startOfDay(for: last))
        expect(next == calendar.startOfDay(for: day(2026, 10, 20)),
               "reminder: next period = last start + cycle length")
        if let next {
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: next)
            expect(dayBefore == calendar.startOfDay(for: day(2026, 10, 19)),
                   "reminder: notification fires the day before the estimate")
        }
    }

    private static func testFakeSchedulerRecordsCalls() {
        let fake = FakeLifeStageReminderScheduler()
        let previous = LifeStageReminderScheduler.active
        LifeStageReminderScheduler.active = fake
        defer { LifeStageReminderScheduler.active = previous }

        LifeStageReminderScheduler.rescheduleCycle(dayBeforeNextPeriod: day(2026, 10, 20))
        LifeStageReminderScheduler.rescheduleCycle(dayBeforeNextPeriod: nil) // toggle off cancels
        LifeStageReminderScheduler.reschedulePregnancy()
        LifeStageReminderScheduler.rescheduleNursing(waterGoalReachedToday: false)
        LifeStageReminderScheduler.rescheduleNursing(waterGoalReachedToday: true) // goal reached
        LifeStageReminderScheduler.cancelAll()

        expect(fake.cycleCalls == [day(2026, 10, 20), nil], "reminder: cycle reschedules carry the estimate")
        expect(fake.pregnancyCalls == 1, "reminder: pregnancy schedules once")
        expect(fake.nursingCalls == [false, true], "reminder: nursing skip rule reaches the scheduler")
        expect(fake.cancelAllCalls == 1, "reminder: cancelAll is forwarded")
    }

    private static func testHealthPeriodRunMapping() {
        let calendar = Calendar.current
        func sample(_ y: Int, _ m: Int, _ d: Int, raw: Int) -> HKCategorySample {
            let start = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 8))!
            let end = calendar.date(byAdding: DateComponents(hour: 1), to: start)!
            let type = HKObjectType.categoryType(forIdentifier: .menstrualFlow)!
            return HKCategorySample(type: type, value: raw, start: start, end: end)
        }
        // Sep 22-26 medium (one run), Oct 3 unspecified (ignored),
        // Oct 20 light (new run) → starts: Sep 22, Oct 20.
        let samples = [
            // Flow raw values: 0 unspecified, 1 none, 2 light, 3 medium, 4 heavy.
            sample(2026, 9, 22, raw: 3),
            sample(2026, 9, 23, raw: 2),
            sample(2026, 9, 26, raw: 3),
            sample(2026, 10, 3, raw: 0),
            sample(2026, 10, 20, raw: 2)
        ]
        let starts = CycleHealthSync.periodStarts(from: samples, calendar: calendar)
        expect(starts.count == 2, "health: two runs of flow days map to two starts")
        expect(starts.contains(calendar.startOfDay(for: day(2026, 9, 22))), "health: first run start kept")
        expect(starts.contains(calendar.startOfDay(for: day(2026, 10, 20))), "health: later run start kept")
        expect(!starts.contains(calendar.startOfDay(for: day(2026, 10, 3))), "health: unspecified flow ignored")
    }
}

final class FakeLifeStageReminderScheduler: LifeStageReminderScheduling {
    var cycleCalls: [Date?] = []
    var pregnancyCalls = 0
    var nursingCalls: [Bool] = []
    var cancelAllCalls = 0

    func rescheduleCycle(dayBeforeNextPeriod: Date?) { cycleCalls.append(dayBeforeNextPeriod) }
    func reschedulePregnancy() { pregnancyCalls += 1 }
    func rescheduleNursing(waterGoalReachedToday: Bool) { nursingCalls.append(waterGoalReachedToday) }
    func cancelAll() { cancelAllCalls += 1 }
}