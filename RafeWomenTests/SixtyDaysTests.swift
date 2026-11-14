import Foundation
import Testing
@testable import RafeWomen

struct SixtyDaysTests {
    @Test func sixtyDayWindowUsesCalendarArithmeticAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(calendar.date(from: DateComponents(year: 2024, month: 11, day: 3, hour: 18)))

        let window = SixtyDaysWindow.make(now: now, calendar: calendar)

        #expect(window.days.count == 60)
        #expect(calendar.isDate(window.days.first!, inSameDayAs: window.startDate))
        #expect(calendar.isDate(window.days.last!, inSameDayAs: now))
        #expect(calendar.dateComponents([.day], from: window.startDate, to: window.endDateExclusive).day == 60)
        #expect(window.endDateExclusive.timeIntervalSince(window.startDate) != 60 * 86_400)
    }

    @Test func statisticsCountTendedDaysAverageOnlyTendedDaysAndLongestStreak() throws {
        let calendar = Calendar(identifier: .gregorian)
        let first = try #require(calendar.date(from: DateComponents(year: 2025, month: 1, day: 1)))
        let calories = [100, 200, 0, 300, 400, 500]
        let days = calories.enumerated().map { index, amount in
            let date = calendar.date(byAdding: .day, value: index, to: first)!
            let meals = amount == 0 ? [] : [entry(calories: amount, at: date)]
            return DaySummary(date: date, meals: meals)
        }

        let stats = SixtyDaysStatistics.calculate(days, calendar: calendar)

        #expect(stats.tendedDays == 5)
        #expect(stats.longestStreak == 3)
        #expect(stats.averageCalories == 300)
    }

    @Test func gardenRowsFollowTheCalendarFirstWeekday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let monday = try #require(calendar.date(from: DateComponents(year: 2025, month: 4, day: 7)))
        let sunday = try #require(calendar.date(from: DateComponents(year: 2025, month: 4, day: 6)))

        #expect(GardenGridLayout.leadingOffset(for: monday, calendar: calendar) == 0)
        #expect(GardenGridLayout.leadingOffset(for: sunday, calendar: calendar) == 6)
        #expect(GardenGridLayout.rowCount(dayCount: 60, leadingOffset: 6) == 10)
        #expect(GardenGridLayout.rowCount(dayCount: 60, leadingOffset: 0) == 9)
    }

    @Test func mealSlotPrefersStoredTypeAndUsesTimeFallbackOnlyWhenMissing() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let lunchTime = try #require(calendar.date(from: DateComponents(year: 2025, month: 1, day: 1, hour: 13)))
        let eveningTime = try #require(calendar.date(from: DateComponents(year: 2025, month: 1, day: 1, hour: 19)))

        #expect(MealSlot.resolve(storedType: .dinner, calories: 450, at: lunchTime, calendar: calendar) == .dinner)
        #expect(MealSlot.resolve(storedType: nil, calories: 450, at: lunchTime, calendar: calendar) == .lunch)
        #expect(MealSlot.resolve(storedType: nil, calories: 450, at: eveningTime, calendar: calendar) == .dinner)
        #expect(MealSlot.resolve(storedType: .breakfast, calories: 90, at: eveningTime, calendar: calendar) == .snack)
    }

    @Test func daySummarySortsMealsAndAggregatesCaloriesAndMacros() throws {
        let calendar = Calendar(identifier: .gregorian)
        let date = try #require(calendar.date(from: DateComponents(year: 2025, month: 3, day: 4)))
        let late = calendar.date(byAdding: .hour, value: 18, to: date)!
        let early = calendar.date(byAdding: .hour, value: 8, to: date)!
        let summary = DaySummary(date: date, meals: [
            SixtyDaysMealEntry(id: UUID(), createdAt: late, title: "Dinner", calories: 500, slot: .dinner,
                      macros: MealMacroValues(protein: 30, carbs: 40, fat: 20)),
            SixtyDaysMealEntry(id: UUID(), createdAt: early, title: "Breakfast", calories: 300, slot: .breakfast,
                      macros: MealMacroValues(protein: 12, carbs: 45, fat: 8))
        ])

        #expect(summary.meals.map(\.title) == ["Breakfast", "Dinner"])
        #expect(summary.calories == 800)
        #expect(summary.proteinGrams == 42)
        #expect(summary.carbohydrateGrams == 85)
        #expect(summary.fatGrams == 28)
    }

    @Test func historicalCyclePhaseUsesOnlyPeriodStartsKnownOnThatDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let start = try #require(calendar.date(from: DateComponents(year: 2025, month: 1, day: 1)))
        let selectedDay = try #require(calendar.date(byAdding: .day, value: 13, to: start))
        let futureStart = try #require(calendar.date(byAdding: .day, value: 20, to: start))
        let logs = [
            PeriodLogRecord(id: UUID(), startDate: start, endDate: calendar.date(byAdding: .day, value: 4, to: start)),
            PeriodLogRecord(id: UUID(), startDate: futureStart, endDate: nil)
        ]

        let context = SixtyDaysHistoricalCycle.context(
            on: selectedDay,
            periodLogs: logs,
            settings: CycleSettingsRecord(typicalCycleLength: 28, typicalPeriodLength: 5),
            calendar: calendar
        )

        #expect(context?.dayOfCycle == 14)
        #expect(context?.phase == .midCycle)
        #expect(SixtyDaysHistoricalCycle.context(
            on: start,
            periodLogs: [logs[1]],
            settings: CycleSettingsRecord(),
            calendar: calendar
        ) == nil)
    }

    @Test func freeGardenHistoryRoutesToPaywallAndProRoutesToHistory() {
        #expect(GardenHistoryRoute.destination(isPro: false) == .paywall)
        #expect(GardenHistoryRoute.destination(isPro: true) == .history)
    }

    private func entry(calories: Int, at date: Date) -> SixtyDaysMealEntry {
        SixtyDaysMealEntry(id: UUID(), createdAt: date, title: "Meal", calories: calories, slot: .lunch)
    }
}
