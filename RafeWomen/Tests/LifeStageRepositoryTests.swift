//
//  LifeStageRepositoryTests.swift
//  RafeWomen
//
//  Unit tests for the in-memory LifeStageRepository: period logs,
//  settings round-trips, daily flags and the water glass counter.
//  Runs on every DEBUG launch.
//

import Foundation

enum LifeStageRepositoryTests {

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        let calendar = Calendar.current
        let repo = InMemoryLifeStageRepository(calendar: calendar)
        let now = Date()
        let fourDaysLater = calendar.date(byAdding: .day, value: 4, to: now)!
        let fourWeeksEarlier = calendar.date(byAdding: .day, value: -28, to: now)!

        // MARK: Period logs

        repo.logPeriodStart(on: fourWeeksEarlier)
        repo.logPeriodStart(on: now)
        expect(repo.periodLogs().count == 2, "repository: two period starts are stored")

        repo.logPeriodStart(on: now)
        expect(repo.periodLogs().count == 2, "repository: logging the same day twice is a no-op")

        expect(repo.periodLogs().first!.startDate < repo.periodLogs().last!.startDate,
               "repository: period logs come back sorted by start")

        repo.setPeriodEndDate(for: now, endDate: fourDaysLater)
        expect(repo.periodLogs().last!.endDate != nil, "repository: a period end date can be set")

        repo.setPeriodEndDate(for: now, endDate: nil)
        expect(repo.periodLogs().last!.endDate == nil, "repository: a period end date can be cleared")

        let deletedId = repo.periodLogs()[0].id
        repo.deletePeriodLog(id: deletedId)
        expect(repo.periodLogs().count == 1, "repository: a period log can be deleted")
        expect(!repo.periodLogs().contains { $0.id == deletedId }, "repository: the deleted log is gone")

        // MARK: Settings round-trips

        var cycle = repo.cycleSettings()
        expect(cycle.typicalCycleLength == 28, "repository: cycle settings default to 28")
        expect(cycle.typicalPeriodLength == 5, "repository: cycle settings default to a 5-day period")
        cycle.typicalCycleLength = 31
        cycle.typicalPeriodLength = 6
        repo.saveCycleSettings(cycle)
        expect(repo.cycleSettings().typicalCycleLength == 31, "repository: cycle length round-trips")
        expect(repo.cycleSettings().typicalPeriodLength == 6, "repository: period length round-trips")

        var pregnancy = repo.pregnancySettings()
        pregnancy.dueDate = fourDaysLater
        repo.savePregnancySettings(pregnancy)
        expect(repo.pregnancySettings().dueDate != nil, "repository: pregnancy settings round-trip")

        var nursing = repo.nursingSettings()
        expect(nursing.waterGoalGlasses == 8, "repository: nursing water goal defaults to 8 glasses")
        nursing.waterGoalGlasses = 10
        repo.saveNursingSettings(nursing)
        expect(repo.nursingSettings().waterGoalGlasses == 10, "repository: nursing settings round-trip")

        // MARK: Daily flags

        expect(!repo.dailyFlag(.prenatalVitamin, on: now), "repository: a daily flag defaults to off")
        repo.setDailyFlag(.prenatalVitamin, on: now, isOn: true)
        expect(repo.dailyFlag(.prenatalVitamin, on: now), "repository: a daily flag toggles on")
        repo.setDailyFlag(.prenatalVitamin, on: now, isOn: false)
        expect(!repo.dailyFlag(.prenatalVitamin, on: now), "repository: a daily flag toggles off")

        // MARK: Water glasses

        expect(repo.glasses(on: now) == 0, "repository: no glasses are logged by default")
        repo.addGlass(on: now)
        repo.addGlass(on: now)
        expect(repo.glasses(on: now) == 2, "repository: glasses add up")
        repo.removeGlass(on: now)
        expect(repo.glasses(on: now) == 1, "repository: a glass can be removed")
        repo.removeGlass(on: now)
        repo.removeGlass(on: now)
        expect(repo.glasses(on: now) == 0, "repository: removing never goes below zero")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] LifeStageRepositoryTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        return failures
    }
}
