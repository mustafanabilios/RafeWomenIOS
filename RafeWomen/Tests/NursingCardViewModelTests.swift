//
//  NursingCardViewModelTests.swift
//  RafeWomen
//
//  Debug-launch suite for the nursing card view model: age and
//  subtitle strings, progress, water logging through the shared
//  hydration counter, the menu-driven goal, and the empty state.
//

import Foundation
import SwiftData

enum NursingCardViewModelTests {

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

        func makeModel(birth: Date?, goal: Int = 8, now: Date = now) -> NursingCardViewModel {
            let container = try! ModelContainerFactory.makeInMemory()
            let repo = InMemoryLifeStageRepository()
            var settings = NursingSettingsRecord()
            settings.waterGoalGlasses = goal
            settings.babyBirthDate = birth
            repo.saveNursingSettings(settings)
            return NursingCardViewModel(
                repository: repo,
                waterRepository: WaterRepository(modelContext: ModelContext(container)),
                calendar: calendar,
                now: now
            )
        }

        // 12 weeks sample: born 2026-07-21, "now" 2026-10-13.
        do {
            let model = makeModel(birth: day(2026, 7, 21))
            expect(model.snapshot?.ageWeeks == 12, "nursing card: sample is 12 weeks old")
            expect(model.snapshot?.subtitle == "Born Jul 21 · about 3 months", "nursing card: sample subtitle")
            expect(abs(model.progress - 12.0 / 26.0) < 0.0001, "nursing card: progress is 12/26")
            expect(model.calorieNoteTitle.contains("+330"), "nursing card: calorie note from config")
            expect(model.focusChips == ["Water", "Protein", "Calcium", "Omega-3"], "nursing card: focus chips")
        }

        // Subtitle under 8 weeks uses the days form.
        do {
            let model = makeModel(birth: day(2026, 10, 1))
            expect(model.snapshot?.ageDays == 12, "nursing card: 12 days old")
            expect(model.snapshot?.subtitle == "Born Oct 1 · 12 days old", "nursing card: under-8-weeks subtitle")
        }

        // Water: adds up to the goal and never beyond.
        do {
            let model = makeModel(birth: day(2026, 7, 21))
            expect(model.canAddGlass, "nursing card: can add below goal")
            for _ in 0..<8 { model.addGlass() }
            expect(model.displayedGlasses == 8, "nursing card: reaches the goal")
            expect(!model.canAddGlass, "nursing card: capped at the goal")
            model.addGlass()
            expect(model.displayedGlasses == 8, "nursing card: extra taps change nothing")
            model.removeGlass()
            expect(model.displayedGlasses == 7, "nursing card: remove drops one glass")
        }

        // Goal change from the card menu reshapes the counter.
        do {
            let model = makeModel(birth: day(2026, 7, 21), goal: 4)
            for _ in 0..<4 { model.addGlass() }
            expect(!model.canAddGlass, "nursing card: goal 4 caps at 4")
            var settings = NursingSettingsRecord()
            settings.babyBirthDate = day(2026, 7, 21)
            settings.waterGoalGlasses = 12
            model.repository.saveNursingSettings(settings)
            model.refresh()
            expect(model.waterGoalGlasses == 12, "nursing card: goal follows the menu")
            expect(model.canAddGlass, "nursing card: more glasses allowed after the goal grows")
            expect(model.displayedGlasses == 4, "nursing card: logged count survives the goal change")
        }

        // No birth date yet: the empty state, no water counter.
        do {
            let model = makeModel(birth: nil)
            expect(!model.hasBirthDate, "nursing card: empty state detected")
            expect(model.snapshot == nil, "nursing card: no snapshot without a birth date")
            expect(model.subtitle == nil, "nursing card: no subtitle without a birth date")
        }

        // Thirty-week sample: progress capped, counting continues.
        do {
            let model = makeModel(birth: day(2026, 3, 14))
            expect(model.ageWeeks == 30, "nursing card: 30-week sample age")
            expect(model.progress == 1, "nursing card: progress capped at six months")
        }

        if failures.isEmpty {
            print("[RafeTests] NursingCardViewModelTests: all passed.")
        } else {
            failures.forEach { print("[RafeTests] NursingCardViewModelTests FAILED: \($0)") }
        }
        return failures
    }
}