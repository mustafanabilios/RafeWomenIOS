//
//  PregnancyCardViewModelTests.swift
//  RafeWomen
//
//  Unit tests for the pregnancy card's view model: the week 24
//  sample, slider previews, the per-day prenatal vitamin flag, the
//  no-due-date state and the past-due state.
//

import Foundation

enum PregnancyCardViewModelTests {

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
        let now = day(2026, 10, 13)

        func makeModel(dueDate: Date?, at now: Date = now) -> PregnancyCardViewModel {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            if let dueDate {
                var settings = repo.pregnancySettings()
                settings.dueDate = dueDate
                repo.savePregnancySettings(settings)
            }
            return PregnancyCardViewModel(repository: repo, calendar: calendar, now: now)
        }

        // Sample state: due 2027-01-31 gives week 24.
        do {
            let model = makeModel(dueDate: day(2027, 1, 31))
            expect(model.hasDueDate, "pregnancy card: due date is set")
            expect(model.realWeek == 24, "pregnancy card: week 24 sample")
            expect(model.displayedWeek == 24, "pregnancy card: displayed week follows the real week")
            expect(model.trimesterBadge == "2nd trimester", "pregnancy card: week 24 badge")
            expect(model.headerSubline == "Due Jan 31 · 110 days to go", "pregnancy card: due subline")
            expect(model.babySizeText == "an ear of corn", "pregnancy card: week 24 size")
            expect(model.babySizeDetail == "30 cm · 600 g", "pregnancy card: week 24 size detail")
            expect(model.focusChips == ["Iron", "Calcium", "Protein", "Omega-3"], "pregnancy card: 2nd trimester chips")
            expect(!model.isPastDue, "pregnancy card: not past due")
        }

        // Slider preview: changes size and chips, never stored data.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            var settings = repo.pregnancySettings()
            settings.dueDate = day(2027, 1, 31)
            repo.savePregnancySettings(settings)
            let model = PregnancyCardViewModel(repository: repo, calendar: calendar, now: now)

            model.previewWeek = 28
            expect(model.isPreviewing, "pregnancy card: previewing state activates")
            expect(model.displayedWeek == 28, "pregnancy card: slider shows week 28")
            expect(model.babySizeText == "an eggplant", "pregnancy card: preview week 28 size")
            expect(model.babySizeDetail == "37 cm · 1 kg", "pregnancy card: preview week 28 detail")
            expect(model.trimesterBadge == "3rd trimester", "pregnancy card: preview week 28 badge")
            expect(model.focusChips == ["Iron", "Protein", "Fibre", "Small meals"], "pregnancy card: 3rd trimester chips")
            expect(model.headerSubline == "Previewing week 28 · you are in week 24", "pregnancy card: preview subline")
            expect(model.realWeek == 24, "pregnancy card: the real week is untouched")
            expect(repo.pregnancySettings().dueDate == calendar.startOfDay(for: day(2027, 1, 31)),
                   "pregnancy card: the slider never writes stored settings")
            expect(repo.dailyFlag(.prenatalVitamin, on: now) == false, "pregnancy card: the slider never touches the vitamin flag")

            model.previewWeek = nil
            expect(!model.isPreviewing, "pregnancy card: returning to the real week clears the preview")
            expect(model.headerSubline == "Due Jan 31 · 110 days to go", "pregnancy card: the due line returns")
        }

        // Vitamin flag: persists per day, resets the next day.
        do {
            let repo = InMemoryLifeStageRepository(calendar: calendar)
            var settings = repo.pregnancySettings()
            settings.dueDate = day(2027, 1, 31)
            repo.savePregnancySettings(settings)
            let model = PregnancyCardViewModel(repository: repo, calendar: calendar, now: now)

            expect(!model.vitaminTakenToday, "pregnancy card: vitamin starts untaken")
            model.setVitamin(true)
            expect(model.vitaminTakenToday, "pregnancy card: the vitamin toggles on")
            expect(repo.dailyFlag(.prenatalVitamin, on: now), "pregnancy card: the flag persists")

            let nextDay = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            let tomorrow = PregnancyCardViewModel(repository: repo, calendar: calendar, now: nextDay)
            expect(!tomorrow.vitaminTakenToday, "pregnancy card: a new day starts untaken")

            let relaunch = PregnancyCardViewModel(repository: repo, calendar: calendar, now: now)
            expect(relaunch.vitaminTakenToday, "pregnancy card: the same day survives a relaunch")
        }

        // No due date: nothing is computed.
        do {
            let model = makeModel(dueDate: nil)
            expect(!model.hasDueDate, "pregnancy card: empty state has no due date")
            expect(model.snapshot == nil, "pregnancy card: empty state computes no snapshot")
            expect(model.babySizeText == nil && model.focusChips.isEmpty, "pregnancy card: empty state has no data rows")
            expect(model.headerSubline == nil, "pregnancy card: empty state has no subline")
        }

        // Past due: week 40, no crash, calm copy.
        do {
            let model = makeModel(dueDate: day(2026, 10, 3))
            expect(model.isPastDue, "pregnancy card: past due is detected")
            expect(model.realWeek == 40, "pregnancy card: past due clamps to week 40")
            expect(model.displayedWeek == 40, "pregnancy card: the slider shows week 40")
            expect(model.headerSubline == "Your due date has passed. You can update it any time.",
                   "pregnancy card: the past-due note is calm")
            expect(model.babySizeText == "a watermelon", "pregnancy card: week 40 size")
        }

        if failures.isEmpty {
            print("[RafeTests] PregnancyCardViewModelTests: all passed.")
        } else {
            for failure in failures { print("[RafeTests] FAIL: \(failure)") }
        }
        return failures
    }
}