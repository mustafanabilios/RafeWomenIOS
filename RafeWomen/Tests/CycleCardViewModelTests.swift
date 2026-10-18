//
//  CycleCardViewModelTests.swift
//  RafeWomen
//
//  Tests for the cycle card flow: the sample state, saving "2 days
//  ago", the near-date replace flow, the late state and the empty
//  state. Fixed date 2026-10-13, in-memory repository.
//

import Foundation

enum CycleCardViewModelTests {

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let calendar = Calendar.current
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
            calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
        }
        func startOfDay(_ date: Date) -> Date {
            calendar.startOfDay(for: date)
        }
        let now = day(2026, 10, 13)

        func makeModel(_ repo: InMemoryLifeStageRepository) -> CycleCardViewModel {
            CycleCardViewModel(repository: repo, calendar: calendar, now: now)
        }

        // Sample state: one log on 2026-09-22, settings 28/5.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            repo.logPeriodStart(on: day(2026, 9, 22))
            let model = makeModel(repo)

            expect(model.snapshot.hasData, "cycle card: sample has data")
            expect(model.snapshot.dayOfCycle == 22, "cycle card: sample is day 22")
            expect(model.snapshot.phase == .luteal, "cycle card: sample is luteal")
            expect(model.nextPeriodHeadline == "Next period in ~7 days", "cycle card: next period in ~7 days")
            expect(model.nextPeriodDetail == "Around Oct 20 (±2 days)", "cycle card: estimate line")
            expect(model.phaseName == "Luteal", "cycle card: phase name from config")
            expect(!model.phaseChips.isEmpty, "cycle card: phase chips exist")
            expect(
                model.wheelAccessibilityLabel == "Cycle day 22 of 28. Period days are 1 to 5.",
                "cycle card: wheel accessibility label"
            )
            expect(!model.isLogging, "cycle card: panel closed by default")
            expect(model.lastPeriodLine == "Last period Sep 22 – 26", "cycle card: last period line")
        }

        // Saving "2 days ago".
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            repo.logPeriodStart(on: day(2026, 9, 22))
            let model = makeModel(repo)

            model.beginLogging()
            model.selectedChoice = .twoDaysAgo
            let outcome = model.attemptSave()

            expect(outcome == .saved, "cycle card: 2 days ago saves without confirmation")
            expect(model.snapshot.dayOfCycle == 3, "cycle card: day becomes 3 after saving 2 days ago")
            expect(model.snapshot.phase == .menstrual, "cycle card: phase becomes menstrual")
            expect(model.showsSavedStatus, "cycle card: saved status shows")
            expect(repo.periodLogs().count == 2, "cycle card: a second log was added")

            model.undoLastSave()
            expect(repo.periodLogs().count == 1, "cycle card: undo removes the added log")
            expect(model.snapshot.dayOfCycle == 22, "cycle card: undo restores day 22")
            expect(!model.showsSavedStatus, "cycle card: status hides after undo")
        }

        // Near-date replace flow: last start Sep 22, choosing Oct 1
        // (9 days later, under the 10-day minimum gap).
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            repo.logPeriodStart(on: day(2026, 9, 22))
            let model = makeModel(repo)

            model.beginLogging()
            model.selectedChoice = .other
            model.otherDate = day(2026, 10, 1)
            let outcome = model.attemptSave()

            expect(
                outcome == .needsConfirmation(existingStart: startOfDay(day(2026, 9, 22))),
                "cycle card: near date asks to confirm"
            )
            expect(model.pendingConflict != nil, "cycle card: conflict is pending")
            expect(repo.periodLogs().count == 1, "cycle card: nothing saved before confirmation")

            model.confirmReplace()
            expect(repo.periodLogs().count == 1, "cycle card: replace keeps one log")
            expect(
                repo.periodLogs().first?.startDate == startOfDay(day(2026, 10, 1)),
                "cycle card: replace moves the start"
            )
            expect(model.snapshot.dayOfCycle == 13, "cycle card: day 13 after replace")

            model.undoLastSave()
            expect(
                repo.periodLogs().first?.startDate == startOfDay(day(2026, 9, 22)),
                "cycle card: undo restores the replaced start"
            )
        }

        // Add anyway keeps both entries.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            repo.logPeriodStart(on: day(2026, 9, 22))
            let model = makeModel(repo)

            model.beginLogging()
            model.selectedChoice = .other
            model.otherDate = day(2026, 10, 1)
            _ = model.attemptSave()
            model.addAnyway()

            expect(repo.periodLogs().count == 2, "cycle card: add anyway keeps both logs")
        }

        // Late state: last start 2026-09-13 gives day 31, 3 days late.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            repo.logPeriodStart(on: day(2026, 9, 13))
            let model = makeModel(repo)

            expect(model.snapshot.dayOfCycle == 31, "cycle card: late day 31")
            if case .late(3) = model.snapshot.lateness {} else {
                expect(false, "cycle card: 3 days late")
            }
            expect(model.nextPeriodHeadline == "Period is 3 days later than usual", "cycle card: late headline")
            expect(model.nextPeriodDetail == "That can happen. Log it when it starts.", "cycle card: late sub copy")
            expect(model.wheelTickStates.allSatisfy { $0 == .passed }, "cycle card: late wheel all passed")
        }

        // Empty state.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            let model = makeModel(repo)

            expect(!model.snapshot.hasData, "cycle card: empty state has no data")
            expect(model.dayOfCycleText == "-", "cycle card: empty centre dash")
            expect(model.phaseName == nil, "cycle card: no phase without data")
            expect(model.nextPeriodHeadline == nil, "cycle card: no predictions without data")
            expect(model.phaseChips.isEmpty, "cycle card: no chips without data")
            expect(model.wheelTickStates.allSatisfy { $0 == .future }, "cycle card: neutral wheel")
        }

        // A future start date is never accepted.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            repo.logPeriodStart(on: day(2026, 9, 22))
            let model = makeModel(repo)

            model.beginLogging()
            model.selectedChoice = .other
            model.otherDate = day(2026, 10, 14)
            expect(model.attemptSave() == .invalidFutureDate, "cycle card: future date rejected")
            expect(repo.periodLogs().count == 1, "cycle card: future date not saved")
        }

        // Undo after a plain save restores the previous state exactly.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            let model = makeModel(repo)

            model.beginLogging()
            model.selectedChoice = .today
            _ = model.attemptSave()
            expect(repo.periodLogs().count == 1, "cycle card: first log saved")

            model.beginLogging()
            model.selectedChoice = .other
            model.otherDate = day(2026, 9, 22)
            _ = model.attemptSave()
            model.confirmReplace()
            expect(repo.periodLogs().count == 1, "cycle card: replace from empty keeps one log")

            model.undoLastSave()
            expect(repo.periodLogs().isEmpty, "cycle card: undo returns to the empty state")
        }

        if failures.isEmpty {
            print("[RafeTests] CycleCardViewModelTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}
