import Foundation
import Testing
@testable import RafeWomen

// MARK: - Fixtures

private var testCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
    return calendar
}

private func makeDate(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
}

/// A sixty-day snapshot ending on `now`. Index 0 is the oldest day, so
/// `count - 1` is today.
private func makeSnapshot(
    now: Date,
    calendar: Calendar,
    count: Int = 60,
    tended: Set<Int>,
    calories: (Int) -> Int = { _ in 1_800 },
    protein: Double = 20,
    carbs: Double = 40,
    fat: Double = 15
) -> SixtyDaysSnapshot {
    let today = calendar.startOfDay(for: now)
    let start = calendar.date(byAdding: .day, value: -(count - 1), to: today) ?? today

    var days: [DaySummary] = []
    for index in 0..<count {
        guard let date = calendar.date(byAdding: .day, value: index, to: start) else { continue }
        if tended.contains(index) {
            let meal = SixtyDaysMealEntry(
                id: UUID(),
                createdAt: date.addingTimeInterval(12 * 3_600),
                title: "Lunch",
                calories: calories(index),
                slot: .lunch,
                macros: MealMacroValues(protein: protein, carbs: carbs, fat: fat)
            )
            days.append(DaySummary(date: date, meals: [meal]))
        } else {
            days.append(DaySummary(date: date))
        }
    }

    return SixtyDaysSnapshot(
        days: days,
        currentStage: .normal,
        goalKcal: 2_000,
        goalProtein: 100,
        goalCarbs: 220,
        goalFat: 70,
        statistics: SixtyDaysStatistics.calculate(days, calendar: calendar),
        hasEverLoggedMeal: !tended.isEmpty
    )
}

private func gardenMeal(
    on date: Date,
    offset: Int = 0,
    calories: Int = 400
) -> SixtyDaysMealEntry {
    SixtyDaysMealEntry(
        id: UUID(),
        createdAt: date.addingTimeInterval(Double(offset) * 60),
        title: "Lunch",
        calories: calories,
        slot: .lunch,
        macros: MealMacroValues(protein: 20, carbs: 40, fat: 15)
    )
}

private func gardenModel(from state: CardState<GardenCardModel>) -> GardenCardModel? {
    if case .ready(let model) = state { return model }
    return nil
}

private func emptyReason(from state: CardState<GardenCardModel>) -> EmptyReason? {
    if case .empty(let reason) = state { return reason }
    return nil
}

// MARK: - Garden card builder

struct GardenCardBuilderTests {

    @Test func noMealsIsAnEmptyCardNotZeroes() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [])

        let state = GardenCardBuilder.build(snapshot: snapshot, windowDays: 60, now: now, calendar: calendar)

        let reason = try #require(emptyReason(from: state))
        #expect(!reason.title.isEmpty)
        #expect(!reason.message.isEmpty)
        #expect(!reason.nextStep.isEmpty)
        #expect(gardenModel(from: state) == nil)
    }

    @Test func twoTendedDaysIsStillEmpty() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [58, 59])

        let state = GardenCardBuilder.build(snapshot: snapshot, windowDays: 60, now: now, calendar: calendar)

        #expect(emptyReason(from: state) != nil)
    }

    @Test func threeTendedDaysIsReadyWithRealNumbers() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [57, 58, 59])

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 60, now: now, calendar: calendar
        )))

        #expect(model.tendedDays == 3)
        #expect(model.dayCount == 60)
        #expect(model.longestStreak == 3)
        #expect(model.averageKcal == 1_800)
        #expect(model.flowerCount == 3)
        #expect(model.days.count == 60)
        #expect(model.headline == "You tended 3 of 60 days.")
        #expect(model.selectedDayIndex == 59)
    }

    @Test func streaksCountCalendarDaysAcrossGapsAndAverageOnlyTendedDays() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let tended: Set<Int> = [0, 1, 2, 10, 11, 30, 58, 59]
        let snapshot = makeSnapshot(
            now: now,
            calendar: calendar,
            tended: tended,
            calories: { $0 == 30 ? 2_400 : 1_800 }
        )

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 60, now: now, calendar: calendar
        )))

        #expect(model.tendedDays == 8)
        #expect(model.longestStreak == 3)
        // (7 x 1800 + 2400) / 8 tended days.
        #expect(model.averageKcal == 1_875)
    }

    @Test func aStreakSurvivesTheDaylightSavingChange() throws {
        let calendar = testCalendar
        // DST ended in Los Angeles on 3 November 2024; the window straddles it.
        let now = try makeDate(2024, 11, 5, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [56, 57, 58, 59])

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 60, now: now, calendar: calendar
        )))

        #expect(model.tendedDays == 4)
        #expect(model.longestStreak == 4)
        #expect(model.dayCount == 60)
    }

    @Test func theFreeWindowCountsOnlyVisibleDaysAndLocksOlderDates() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        // Six old tended days outside the ten-day window, three inside it.
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [0, 1, 2, 3, 4, 5, 55, 56, 57])

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 10, now: now, calendar: calendar
        )))
        let lockedDates = model.gridCells.compactMap { cell -> Date? in
            guard case .locked(let date) = cell else { return nil }
            return date
        }
        let visibleCells = model.gridCells.filter { cell in
            if case .day = cell { return true }
            return false
        }

        #expect(model.dayCount == 10)
        #expect(model.tendedDays == 3)
        #expect(model.longestStreak == 3)
        #expect(model.days.count == 10)
        #expect(lockedDates.count == 50)
        #expect(visibleCells.count == 10)
        #expect(lockedDates.first == calendar.startOfDay(for: snapshot.days[0].date))
    }

    @Test func gardenCountsAndBloomStreaksComeFromTheActualMealDays() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let base = makeSnapshot(now: now, calendar: calendar, tended: [])
        let mealCountsByIndex = [54: 2, 55: 2, 57: 1, 58: 2, 59: 3]
        let days = base.days.enumerated().map { index, day in
            let count = mealCountsByIndex[index] ?? 0
            let meals = (0..<count).map { offset in gardenMeal(on: day.date, offset: offset) }
            return DaySummary(date: day.date, meals: meals)
        }
        let snapshot = SixtyDaysSnapshot(
            days: days,
            currentStage: base.currentStage,
            goalKcal: base.goalKcal,
            goalProtein: base.goalProtein,
            goalCarbs: base.goalCarbs,
            goalFat: base.goalFat,
            statistics: SixtyDaysStatistics.calculate(days, calendar: calendar),
            hasEverLoggedMeal: true
        )

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 60, now: now, calendar: calendar
        )))

        #expect(model.bloomingDays == 4)
        #expect(model.lightDays == 1)
        #expect(model.restingDays == 55)
        #expect(model.longestBloomStreak == 2)
    }

    @Test func overGoalUsesTheDailyTargetAndExistingEightPercentTolerance() throws {
        let calendar = testCalendar
        let date = try makeDate(2025, 5, 20, in: calendar)
        let exactlyAtTolerance = GardenDay(
            summary: DaySummary(date: date, meals: [gardenMeal(on: date, calories: 2_160)]),
            goalKcal: 2_000
        )
        let aboveTolerance = GardenDay(
            summary: DaySummary(date: date, meals: [gardenMeal(on: date, calories: 2_161)]),
            goalKcal: 2_000
        )
        let noGoal = GardenDay(
            summary: DaySummary(date: date, meals: [gardenMeal(on: date, calories: 2_161)]),
            goalKcal: 0
        )

        #expect(!exactlyAtTolerance.isOverGoal)
        #expect(aboveTolerance.isOverGoal)
        #expect(!noGoal.isOverGoal)
    }

    @Test func aFreeWindowWithTooFewTendedDaysIsEmpty() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [0, 1, 2, 3, 4, 5])

        let state = GardenCardBuilder.build(snapshot: snapshot, windowDays: 10, now: now, calendar: calendar)

        #expect(emptyReason(from: state) != nil)
    }

    @Test func flowersAreCappedEvenWithSixtyTendedDays() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: Set(0..<60))

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 60, now: now, calendar: calendar
        )))

        #expect(model.tendedDays == 60)
        #expect(model.flowerCount == GardenCardBuilder.maximumFlowers)
        #expect(model.tendedFlowers.count == GardenCardBuilder.maximumFlowers)
    }

    @Test func anEmptySnapshotIsEmptyAndNeverDividesByZero() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = SixtyDaysSnapshot(
            days: [],
            currentStage: .normal,
            goalKcal: 0,
            goalProtein: 0,
            goalCarbs: 0,
            goalFat: 0,
            statistics: SixtyDaysStatistics(tendedDays: 0, longestStreak: 0, averageCalories: 0),
            hasEverLoggedMeal: false
        )

        let state = GardenCardBuilder.build(snapshot: snapshot, windowDays: 60, now: now, calendar: calendar)

        #expect(emptyReason(from: state) != nil)
        #expect(GardenCardBuilder.windowedDays([], days: 60).isEmpty)
        #expect(GardenCardBuilder.windowedDays([DaySummary(date: now)], days: 0).isEmpty)
    }

    @Test func theSelectionLandsOnToday() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: [0, 1, 2])

        let model = try #require(gardenModel(from: GardenCardBuilder.build(
            snapshot: snapshot, windowDays: 60, now: now, calendar: calendar
        )))

        let selected = try #require(model.selectedDay)
        #expect(calendar.isDate(selected.date, inSameDayAs: now))
    }
}

// MARK: - Model and access

struct InsightsDeckModelBuilderTests {

    @Test func freeUsersGetLockedCardsAndTheirBuildersDoNotRun() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: Set(0..<60))

        let model = InsightsDeckModelBuilder.build(snapshot: snapshot, isPro: false, now: now, calendar: calendar)

        #expect(model.state(for: .garden).isLocked)
        #expect(model.state(for: .garden).readyModel == nil)
        #expect(!model.isPro)
    }

    @Test func proUsersGetARealGardenAndAComposedSummary() throws {
        let calendar = testCalendar
        let now = try makeDate(2025, 5, 20, in: calendar)
        let snapshot = makeSnapshot(now: now, calendar: calendar, tended: Set(0..<60))

        let model = InsightsDeckModelBuilder.build(snapshot: snapshot, isPro: true, now: now, calendar: calendar)

        guard case .ready(.garden(let garden)) = model.state(for: .garden) else {
            Issue.record("expected a real garden for a Pro user")
            return
        }
        #expect(garden.tendedDays == 60)
        #expect(model.isPro)

        // Summary composes from the real card states and this snapshot.
        guard case .ready(.summary(let summary)) = model.state(for: .summary) else {
            Issue.record("expected a composed summary")
            return
        }
        #expect(summary.statistics.tendedDays == 60)
        #expect(summary.isPro)
        #expect(summary.tiles.count == 4)
    }

    @Test func theLoadingModelHasNoReadyCards() {
        let model = InsightsDeckModel.loading
        for card in InsightsCardID.allCases {
            #expect(model.state(for: card).isLoading)
        }
        #expect(InsightsDeckModel.failed.state(for: .garden) == .failed)
    }
}
