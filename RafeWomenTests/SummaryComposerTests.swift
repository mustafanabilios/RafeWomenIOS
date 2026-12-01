import Foundation
import Testing
@testable import RafeWomen

private func summaryMeal(on date: Date, offset: Int = 0) -> SixtyDaysMealEntry {
    SixtyDaysMealEntry(
        id: UUID(),
        createdAt: date.addingTimeInterval(Double(offset) * 60),
        title: "Meal",
        calories: 500,
        slot: .lunch,
        macros: MealMacroValues(protein: 24, carbs: 42, fat: 16)
    )
}

private var summaryTestCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    return calendar
}

private func summaryDate(_ year: Int, _ month: Int, _ day: Int, calendar: Calendar) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
}

private func summarySnapshot(
    now: Date,
    calendar: Calendar,
    tendedIndices: Set<Int>
) -> SixtyDaysSnapshot {
    let today = calendar.startOfDay(for: now)
    let start = calendar.date(byAdding: .day, value: -59, to: today) ?? today
    let days = (0..<60).compactMap { index -> DaySummary? in
        guard let date = calendar.date(byAdding: .day, value: index, to: start) else { return nil }
        guard tendedIndices.contains(index) else { return DaySummary(date: date) }
        let meal = SixtyDaysMealEntry(
            id: UUID(),
            createdAt: date.addingTimeInterval(12 * 3_600),
            title: "Lunch",
            calories: 1_800,
            slot: .lunch,
            macros: MealMacroValues(protein: 24, carbs: 42, fat: 16)
        )
        return DaySummary(date: date, meals: [meal])
    }
    return SixtyDaysSnapshot(
        days: days,
        currentStage: .normal,
        goalKcal: 2_000,
        goalProtein: 100,
        goalCarbs: 220,
        goalFat: 70,
        statistics: SixtyDaysStatistics.calculate(days, calendar: calendar),
        hasEverLoggedMeal: !tendedIndices.isEmpty
    )
}

private func summaryModel(from model: InsightsDeckModel) -> SummaryCardModel? {
    if case .ready(.summary(let summary)) = model.state(for: .summary) { return summary }
    return nil
}

private func summaryModel(
    statistics: SummaryWindowStatistics,
    stage: LifeStage = .normal,
    isPro: Bool = true,
    now: Date,
    calendar: Calendar
) -> SummaryCardModel {
    SummaryComposer.compose(
        cardStates: [:],
        statistics: statistics,
        stage: stage,
        isPro: isPro,
        now: now,
        calendar: calendar,
        locale: Locale(identifier: "en_US")
    )
}

struct SummaryComposerTests {
    @Test func summaryCountsBloomDaysFromTheLoadedSevenDayWindow() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let days = try (0..<7).map { offset -> DaySummary in
            let date = try #require(calendar.date(byAdding: .day, value: offset - 6, to: today))
            let meals = offset < 4 ? [summaryMeal(on: date), summaryMeal(on: date, offset: 1)] : []
            return DaySummary(date: date, meals: meals)
        }
        let statistics = SummaryWindowStatistics.calculate(
            days: days,
            historyDays: 60,
            now: now,
            calendar: calendar
        )

        #expect(statistics.availableDays == 7)
        #expect(statistics.bloomingDays == 4)
        #expect(statistics.lastSevenBloomDays == 4)
        let summary = summaryModel(
            statistics: statistics,
            now: now,
            calendar: calendar
        )
        let face = InsightsCardFaceCopy.make(card: .summary, state: .ready(.summary(summary)))
        #expect(face.headline == "A steady week.")
        #expect(face.subtitle == "4 of 7 days in bloom")
    }

    @Test func bloomCountsHandleEmptyPartialAndOutOfWindowDays() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let older = try #require(calendar.date(byAdding: .day, value: -8, to: today))
        let future = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        let partial = SummaryWindowStatistics.calculate(
            days: [
                DaySummary(date: yesterday, meals: [summaryMeal(on: yesterday), summaryMeal(on: yesterday, offset: 1)]),
                DaySummary(date: older, meals: [summaryMeal(on: older), summaryMeal(on: older, offset: 1)]),
                DaySummary(date: future, meals: [summaryMeal(on: future), summaryMeal(on: future, offset: 1)])
            ],
            historyDays: 60,
            now: now,
            calendar: calendar
        )
        let empty = SummaryWindowStatistics.calculate(days: [], historyDays: 60, now: now, calendar: calendar)

        #expect(partial.bloomingDays == 2)
        #expect(partial.lastSevenBloomDays == 1)
        #expect(empty.bloomingDays == 0)
        #expect(empty.lastSevenBloomDays == 0)
        #expect(partial.lastSevenDots.count == 7)
        #expect(empty.lastSevenDots.count == 7)
    }

    @Test func summaryUsesSevenRealDayDotsAndMacroAverages() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let mealCounts = [2, 1, 0, 2, 0, 2, 1]
        let days = try mealCounts.enumerated().map { index, count -> DaySummary in
            let date = try #require(calendar.date(byAdding: .day, value: index - 6, to: today))
            let meals = (0..<count).map { offset in summaryMeal(on: date, offset: offset) }
            return DaySummary(date: date, meals: meals)
        }
        let statistics = SummaryWindowStatistics.calculate(
            days: days,
            historyDays: 60,
            now: now,
            calendar: calendar,
            goalProteinGrams: 50,
            goalCarbsGrams: 200,
            goalFatGrams: 70
        )

        #expect(statistics.lastSevenDots == [.bloom, .light, .rest, .bloom, .rest, .bloom, .light])
        #expect(statistics.lastSevenBloomDays == 3)
        #expect(statistics.weeklyMacros?.macroDayCount == 5)
        #expect(statistics.weeklyMacros?.averageProteinGrams == 38.4)
        #expect(statistics.weeklyMacros?.percentage(for: .protein) == 77)
        #expect(statistics.weeklyMacros?.gap(for: .protein) == 12)
    }

    @Test func summarySheetCopyAndTilesUsePreparedFacts() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let snapshot = summarySnapshot(now: now, calendar: calendar, tendedIndices: Set(30..<60))
        let gardenState = GardenCardBuilder.build(
            snapshot: snapshot,
            windowDays: 60,
            now: now,
            calendar: calendar
        ).map(InsightsCardModel.garden)
        let macrosState = MacrosCardBuilder.build(snapshot: snapshot, now: now, calendar: calendar)
            .map(InsightsCardModel.macros)
        let cycle = CycleRhythmModel(
            cycleLength: 28,
            dayOfCycle: 5,
            phaseName: "Luteal",
            tickStates: [],
            loggedDays: [],
            phaseAverages: [],
            observation: nil
        )
        let rhythm = RhythmCardModel(
            stage: .cycle,
            kicker: "CYCLE RHYTHM",
            headline: "Cycle day 5 · Luteal",
            content: .cycle(cycle)
        )
        let statistics = SummaryWindowStatistics.calculate(
            days: snapshot.days,
            historyDays: 60,
            now: now,
            calendar: calendar,
            goalProteinGrams: snapshot.goalProtein,
            goalCarbsGrams: snapshot.goalCarbs,
            goalFatGrams: snapshot.goalFat
        )
        let summary = SummaryComposer.compose(
            cardStates: [
                .garden: gardenState,
                .macros: macrosState,
                .rhythm: .ready(.rhythm(rhythm))
            ],
            statistics: statistics,
            stage: .cycle,
            isPro: true,
            now: now,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        let garden = try #require(summary.tiles.first { $0.card == .garden })
        let macros = try #require(summary.tiles.first { $0.card == .macros })
        let rhythmTile = try #require(summary.tiles.first { $0.card == .rhythm })

        #expect(summary.kicker == "TUESDAY · DAY 5 · LUTEAL")
        #expect(summary.headline == "0 of your last 7 days came into bloom. Protein is the one thing worth a little love.")
        #expect(summary.gentleTitle == "Add a little protein")
        #expect(summary.gentleBody.contains("Protein is averaging 24 g"))
        #expect(garden.value == "0/7")
        #expect(garden.visual == .gardenDots(Array(repeating: .light, count: 7)))
        #expect(macros.value == "24%")
        if case .macroBars(let widths) = macros.visual {
            #expect(widths.count == 3)
            #expect(abs((widths[0] ?? 0) - 24) < 0.001)
            #expect(abs((widths[1] ?? 0) - (42.0 / 220 * 100)) < 0.001)
            #expect(abs((widths[2] ?? 0) - (16.0 / 70 * 100)) < 0.001)
        } else {
            Issue.record("Expected the three macro goal bars")
        }
        #expect(rhythmTile.value == "Day 5")
        #expect(rhythmTile.detail == "Luteal")
        #expect(summary.lastUpdated.hasPrefix("Last updated "))
    }

    @Test func freeSummaryDoesNotCarryLockedGardenOrMacroDetails() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let snapshot = summarySnapshot(now: now, calendar: calendar, tendedIndices: Set(30..<60))
        let statistics = SummaryWindowStatistics.calculate(
            days: snapshot.days,
            historyDays: PlanConfig.freeMeadowHistoryDays,
            now: now,
            calendar: calendar,
            goalProteinGrams: snapshot.goalProtein,
            goalCarbsGrams: snapshot.goalCarbs,
            goalFatGrams: snapshot.goalFat,
            includeGardenDetails: false,
            includeWeeklyMacros: false
        )

        #expect(statistics.lastSevenDots.isEmpty)
        #expect(statistics.weeklyMacros == nil)
    }

    @Test func closedFaceCopyUsesTheModelsAndDesignLanguage() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let snapshot = summarySnapshot(now: now, calendar: calendar, tendedIndices: Set(30..<60))
        let olderDate = try #require(calendar.date(byAdding: .day, value: -20, to: now))
        let latestDate = try #require(calendar.date(byAdding: .day, value: -2, to: now))
        let built = InsightsDeckModelBuilder.build(
            snapshot: snapshot,
            isPro: true,
            now: now,
            calendar: calendar,
            weightEntries: [
                WeightRecord(date: olderDate, kg: 69.2),
                WeightRecord(date: latestDate, kg: 68.4)
            ]
        )
        let summary = try #require(summaryModel(from: built))
        let summaryCopy = InsightsCardFaceCopy.make(card: .summary, state: .ready(.summary(summary)))
        let gardenCopy = InsightsCardFaceCopy.make(
            card: .garden,
            state: built.state(for: .garden),
            summaryStatistics: summary.statistics
        )
        let macrosCopy = InsightsCardFaceCopy.make(card: .macros, state: built.state(for: .macros))
        let weightCopy = InsightsCardFaceCopy.make(card: .weight, state: built.state(for: .weight))
        let rhythmCopy = InsightsCardFaceCopy.make(card: .rhythm, state: built.state(for: .rhythm))

        #expect(summaryCopy.headline == "A softer week.")
        #expect(summaryCopy.subtitle == "0 of 7 days in bloom")
        #expect(gardenCopy.headline == "Sixty days, in bloom.")
        #expect(gardenCopy.subtitle == "0 blooming days so far")
        #expect(macrosCopy.headline == "Your plate, averaged.")
        #expect(macrosCopy.subtitle == "Protein at 24% of your goal")
        #expect(weightCopy.headline == "A calm trend.")
        #expect(weightCopy.subtitle == "The scale is one small note")
        #expect(rhythmCopy.headline == "Your week, in your own notes.")
        #expect(rhythmCopy.subtitle == "Weekday rhythm")
    }

    @Test func faceCopyHandlesCycleSeasonsAndMissingMacroGoals() {
        let cycle = CycleRhythmModel(
            cycleLength: 28,
            dayOfCycle: 5,
            phaseName: "Menstrual",
            tickStates: [],
            loggedDays: [],
            phaseAverages: [],
            observation: nil
        )
        let rhythm = RhythmCardModel(
            stage: .cycle,
            kicker: "CYCLE RHYTHM",
            headline: "Cycle day 5 · Menstrual",
            content: .cycle(cycle)
        )
        let rhythmCopy = InsightsCardFaceCopy.make(card: .rhythm, state: .ready(.rhythm(rhythm)))
        let macroEmpty = InsightsCardFaceCopy.make(
            card: .macros,
            state: .empty(EmptyReason(title: "Still forming", message: "", nextStep: ""))
        )

        #expect(rhythmCopy.headline == "Quiet winter.")
        #expect(rhythmCopy.subtitle == "Cycle day 5 · Menstrual")
        #expect(macroEmpty.subtitle == "Averages, once you log a few days")

        let lockedGarden = InsightsCardFaceCopy.make(
            card: .garden,
            state: .locked(LockedReason(title: "Garden", message: "Pro"))
        )
        #expect(lockedGarden.subtitle == "Part of Rafe Pro")

        let gardenStatistics = SummaryWindowStatistics(
            historyDays: 60,
            availableDays: 60,
            tendedDays: 1,
            currentStreak: 1,
            longestStreak: 1,
            averageCalories: 500,
            bloomingDays: 1
        )
        let emptyGarden = InsightsCardFaceCopy.make(
            card: .garden,
            state: .empty(EmptyReason(title: "Taking shape", message: "", nextStep: "")),
            summaryStatistics: gardenStatistics
        )
        #expect(emptyGarden.subtitle == "1 blooming days so far")
    }

    @Test func faceCopyRejectsUnsafeProteinPercentages() {
        let unsafeProtein = MacroLine(
            kind: .protein,
            averageGrams: Double.greatestFiniteMagnitude,
            goalGrams: Double.leastNonzeroMagnitude,
            share: 0
        )
        func period(_ range: MacrosCardRange) -> MacrosCardPeriodModel {
            MacrosCardPeriodModel(
                range: range,
                dayCount: 3,
                macroDayCount: 3,
                lines: [unsafeProtein],
                calorieDayCount: 0,
                averageCalories: 0,
                goalCalories: 0,
                averageWaterMilliliters: nil,
                waterGoalMilliliters: 0,
                waterDayCount: 0,
                currentStage: .normal,
                minimumCalories: 0,
                proteinInput: ProteinWhatIf.Input(
                    averageProteinGrams: 0,
                    goalProteinGrams: 0,
                    averageKcal: 0,
                    goalKcal: 0,
                    minimumKcal: 0,
                    stage: .normal
                )
            )
        }
        let model = MacrosCardModel(
            sevenDays: period(.sevenDays),
            thirtyDays: period(.thirtyDays)
        )
        let copy = InsightsCardFaceCopy.make(card: .macros, state: .ready(.macros(model)))

        #expect(copy.subtitle == "Averages, once you log a few days")
    }

    @Test func noDataBuildsAQuietFactBasedSummary() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let snapshot = summarySnapshot(now: now, calendar: calendar, tendedIndices: [])
        let built = InsightsDeckModelBuilder.build(snapshot: snapshot, isPro: false, now: now, calendar: calendar)
        let summary = try #require(summaryModel(from: built))

        #expect(summary.statistics.tendedDays == 0)
        #expect(summary.statistics.bloomingDays == 0)
        #expect(summary.statistics.lastSevenBloomDays == 0)
        let face = InsightsCardFaceCopy.make(card: .summary, state: .ready(.summary(summary)))
        #expect(face.headline == "A softer week.")
        #expect(face.subtitle == "0 of 7 days in bloom")
        #expect(summary.headline == "0 of your last 7 days came into bloom.")
        #expect(summary.gardenersLinePriority == .noData)
        #expect(!summary.gardenersLine.isEmpty)
        #expect(summary.tiles.count == 4)
        #expect(summary.lastUpdated.hasPrefix("Last updated "))
    }

    @Test func oneMealIsCountedAsOneLoggedDay() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let built = InsightsDeckModelBuilder.build(
            snapshot: summarySnapshot(now: now, calendar: calendar, tendedIndices: [59]),
            isPro: false,
            now: now,
            calendar: calendar
        )
        let summary = try #require(summaryModel(from: built))

        #expect(summary.statistics.tendedDays == 1)
        #expect(summary.statistics.currentStreak == 1)
        #expect(summary.headline == "0 of your last 7 days came into bloom.")
        #expect(summary.gardenersLinePriority == .currentStreak)
    }

    @Test func freeAndProSummariesUseTheirOwnHistoryWindows() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let snapshot = summarySnapshot(now: now, calendar: calendar, tendedIndices: [0, 55, 56, 59])
        let free = try #require(summaryModel(from: InsightsDeckModelBuilder.build(
            snapshot: snapshot, isPro: false, now: now, calendar: calendar
        )))
        let pro = try #require(summaryModel(from: InsightsDeckModelBuilder.build(
            snapshot: snapshot, isPro: true, now: now, calendar: calendar
        )))

        #expect(free.statistics.historyDays == PlanConfig.freeMeadowHistoryDays)
        #expect(free.statistics.tendedDays == 3)
        #expect(!free.isPro)
        #expect(pro.statistics.historyDays == 60)
        #expect(pro.statistics.tendedDays == 4)
        #expect(pro.isPro)
        #expect(free.tiles.allSatisfy { $0.status == .locked })
    }

    @Test func tilesPreserveReadyEmptyAndLockedSourceStates() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let previewGarden = InsightsDeckPreviewData.content(for: .garden)
        let previewRhythm = InsightsDeckPreviewData.content(for: .rhythm)
        let states: [InsightsCardID: CardState<InsightsCardModel>] = [
            .garden: .ready(.placeholder(previewGarden)),
            .macros: .empty(EmptyReason(title: "Macros are taking shape", message: "More notes will appear here.", nextStep: "Add a meal note.")),
            .weight: .locked(LockedReason(title: "Weight", message: "Part of Rafe Pro.")),
            .rhythm: .ready(.placeholder(previewRhythm))
        ]
        let statistics = SummaryWindowStatistics(
            historyDays: 60,
            availableDays: 60,
            tendedDays: 0,
            currentStreak: 0,
            longestStreak: 0,
            averageCalories: nil
        )
        let summary = SummaryComposer.compose(
            cardStates: states,
            statistics: statistics,
            stage: .normal,
            isPro: true,
            now: now,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )

        #expect(summary.tiles.count == 4)
        #expect(summary.tiles.first(where: { $0.card == .garden })?.status == .ready)
        #expect(summary.tiles.first(where: { $0.card == .macros })?.status == .empty)
        #expect(summary.tiles.first(where: { $0.card == .weight })?.status == .locked)
        #expect(summary.tiles.first(where: { $0.card == .rhythm })?.status == .ready)
    }

    @Test func gardenersLineUsesStageThenCurrentThenLongestPriority() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let statistics = SummaryWindowStatistics(
            historyDays: 60,
            availableDays: 60,
            tendedDays: 8,
            currentStreak: 2,
            longestStreak: 5,
            averageCalories: 1_800
        )

        let normal = summaryModel(statistics: statistics, now: now, calendar: calendar)
        let pregnant = summaryModel(statistics: statistics, stage: .pregnant, now: now, calendar: calendar)
        let noCurrentStretch = summaryModel(
            statistics: SummaryWindowStatistics(
                historyDays: 60,
                availableDays: 60,
                tendedDays: 8,
                currentStreak: 0,
                longestStreak: 5,
                averageCalories: 1_800
            ),
            now: now,
            calendar: calendar
        )

        #expect(normal.gardenersLinePriority == .currentStreak)
        #expect(normal.gardenersLine.contains("2 logged days"))
        #expect(pregnant.gardenersLinePriority == .stage)
        #expect(noCurrentStretch.gardenersLinePriority == .longestStreak)
    }

    @Test func composedCopyAvoidsShamingOrPressureLanguage() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let model = summaryModel(
            statistics: SummaryWindowStatistics(
                historyDays: 10,
                availableDays: 10,
                tendedDays: 2,
                currentStreak: 2,
                longestStreak: 2,
                averageCalories: 1_800
            ),
            now: now,
            calendar: calendar
        )
        let copy = ([model.headline, model.subtitle, model.gardenersLine, model.lastUpdated]
            + model.tiles.flatMap { [$0.value, $0.detail ?? ""] })
            .joined(separator: " ")
            .lowercased()
        let bannedPhrases = ["should", "behind", "failed", "bad", "earn", "cheat", "burn", "weight loss", "off track", "lazy", "guilt"]

        #expect(bannedPhrases.allSatisfy { !copy.contains($0) })
    }

    @Test func hideNumbersRemovesWeightDigitsFromTheComposedSummaryTile() throws {
        let calendar = summaryTestCalendar
        let now = try summaryDate(2025, 5, 20, calendar: calendar)
        let olderDate = try #require(calendar.date(byAdding: .day, value: -20, to: now))
        let latestDate = try #require(calendar.date(byAdding: .day, value: -2, to: now))
        let weightState = WeightCardBuilder.build(
            entries: [
                WeightRecord(date: olderDate, kg: 69.2),
                WeightRecord(date: latestDate, kg: 68.4)
            ],
            stage: .normal,
            now: now,
            calendar: calendar
        )
        let summary = SummaryComposer.compose(
            cardStates: [.weight: weightState.map(InsightsCardModel.weight)],
            statistics: SummaryWindowStatistics(
                historyDays: 60,
                availableDays: 60,
                tendedDays: 0,
                currentStreak: 0,
                longestStreak: 0,
                averageCalories: nil
            ),
            stage: .normal,
            isPro: true,
            now: now,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        let tile = try #require(summary.tiles.first(where: { $0.card == .weight }))

        let hidden = tile.displayValue(
            hideWeightNumbers: true,
            unit: .kilograms,
            locale: Locale(identifier: "en_US")
        )
        let shown = tile.displayValue(
            hideWeightNumbers: false,
            unit: .kilograms,
            locale: Locale(identifier: "en_US")
        )

        #expect(tile.weightKilograms == 68.4)
        #expect(hidden == "•••")
        #expect(hidden.rangeOfCharacter(from: .decimalDigits) == nil)
        #expect(shown.contains("68.4"))
    }
}
