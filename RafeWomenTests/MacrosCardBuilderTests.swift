import Foundation
import Testing
@testable import RafeWomen

// MARK: - Fixtures

private var macrosCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
    return calendar
}

private func macrosDate(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
}

private func makeDay(
    _ date: Date,
    macros: [(protein: Double, carbs: Double, fat: Double, kcal: Int)] = [],
    withoutMacros: Int = 0,
    waterMilliliters: Double = 0
) -> DaySummary {
    var meals: [SixtyDaysMealEntry] = macros.map { values in
        SixtyDaysMealEntry(
            id: UUID(),
            createdAt: date.addingTimeInterval(12 * 3_600),
            title: "Analysed meal",
            calories: values.kcal,
            slot: .lunch,
            macros: MealMacroValues(protein: values.protein, carbs: values.carbs, fat: values.fat)
        )
    }
    for index in 0..<max(withoutMacros, 0) {
        meals.append(SixtyDaysMealEntry(
            id: UUID(),
            createdAt: date.addingTimeInterval(Double(13 + index) * 3_600),
            title: "Unanalysed meal",
            calories: 300,
            slot: .snack,
            macros: nil
        ))
    }
    return DaySummary(date: date, meals: meals, waterMilliliters: waterMilliliters)
}

private func consecutiveDays(
    endingAt now: Date,
    calendar: Calendar,
    count: Int,
    build: (Int, Date) -> DaySummary
) -> [DaySummary] {
    (0..<count).compactMap { index in
        guard let date = calendar.date(byAdding: .day, value: index - (count - 1), to: now) else {
            return nil
        }
        return build(index, date)
    }
}

private func makeSnapshot(
    now: Date,
    calendar: Calendar,
    days: [DaySummary],
    goalKcal: Int = 2_000,
    goalProtein: Int = 100,
    goalCarbs: Int = 220,
    goalFat: Int = 70,
    stage: LifeStage = .normal
) -> SixtyDaysSnapshot {
    SixtyDaysSnapshot(
        days: days,
        currentStage: stage,
        goalKcal: goalKcal,
        goalProtein: goalProtein,
        goalCarbs: goalCarbs,
        goalFat: goalFat,
        statistics: SixtyDaysStatistics.calculate(days, calendar: calendar),
        hasEverLoggedMeal: days.contains { $0.isTended }
    )
}

private func macrosModel(from state: CardState<MacrosCardModel>) -> MacrosCardModel? {
    if case .ready(let model) = state { return model }
    return nil
}

private func emptyReason(from state: CardState<MacrosCardModel>) -> EmptyReason? {
    if case .empty(let reason) = state { return reason }
    return nil
}

// MARK: - Builder

struct MacrosCardBuilderTests {

    @Test func noMacrosAtAllIsAnEmptyCard() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 10) { _, date in
            makeDay(date, withoutMacros: 2)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let state = MacrosCardBuilder.build(snapshot: snapshot, now: now, calendar: calendar)

        let reason = try #require(emptyReason(from: state))
        #expect(reason.nextStep.contains("macros"))
        #expect(macrosModel(from: state) == nil)
    }

    @Test func mealsWithoutMacrosAreSkippedAndNeverCountedAsZero() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 5) { index, date in
            index == 0
                ? makeDay(date, withoutMacros: 2) // tended, nothing analysed
                : makeDay(date, macros: [(protein: 30, carbs: 40, fat: 12, kcal: 400)], withoutMacros: 1)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        #expect(model.macroDayCount == 4)
        #expect(abs(model.lines[0].averageGrams - 30) < 0.0001)
        #expect(abs(model.lines[1].averageGrams - 40) < 0.0001)
        #expect(abs(model.lines[2].averageGrams - 12) < 0.0001)
    }

    @Test func aDayWithoutMacrosIsNotAMacroDay() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 3) { _, date in
            makeDay(date, withoutMacros: 1)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let state = MacrosCardBuilder.build(snapshot: snapshot, now: now, calendar: calendar)

        #expect(emptyReason(from: state) != nil)
    }

    @Test func aMissingGoalShowsTheAverageWithoutARatio() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 4) { _, date in
            makeDay(date, macros: [(protein: 40, carbs: 50, fat: 15, kcal: 500)])
        }
        let snapshot = makeSnapshot(
            now: now, calendar: calendar, days: days,
            goalProtein: 0, goalCarbs: 0, goalFat: 0
        )

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        for line in model.lines {
            #expect(!line.hasGoal)
            #expect(line.ratio == nil)
        }
        #expect(model.proteinIdea(extraGrams: 10)?.line.contains("No protein goal") == true)
    }

    @Test func pregnancyAndNursingNeverGetDeficitFraming() throws {
        let input = ProteinWhatIf.Input(
            averageProteinGrams: 60,
            goalProteinGrams: 100,
            averageKcal: 2_100,
            goalKcal: 2_300,
            minimumKcal: 1_500,
            stage: .pregnant
        )
        let pregnant = ProteinWhatIf.result(input, extraGrams: 20)
        #expect(pregnant.kcalAdded == 80)
        #expect(pregnant.newKcal == 2_180)
        #expect(pregnant.note?.contains("supports your body's building work") == true)
        #expect(pregnant.note?.contains(LifeStageClinicalConfig.TargetNotes.stageMaintain) == true)

        var nursingInput = input
        nursingInput.stage = .breastfeeding
        nursingInput.minimumKcal = ProteinWhatIf.calorieFloor(for: .breastfeeding)
        let nursing = ProteinWhatIf.result(nursingInput, extraGrams: 30)
        #expect(nursing.note?.contains("supports your body's building work") == true)

        // Adding is the only direction, so no step can lower the day.
        for step in ProteinWhatIf.steps {
            #expect(ProteinWhatIf.result(input, extraGrams: step).kcalAdded >= 0)
        }
    }

    @Test func theFloorBoundaryIsHonest() throws {
        let belowFloor = ProteinWhatIf.Input(
            averageProteinGrams: 50,
            goalProteinGrams: 100,
            averageKcal: 1_000,
            goalKcal: 2_000,
            minimumKcal: 1_200,
            stage: .normal
        )
        // 1,000 + 30 x 4 = 1,120, still under the supportive floor.
        #expect(ProteinWhatIf.result(belowFloor, extraGrams: 30).note?.contains("floor") == true)

        var justAbove = belowFloor
        justAbove.averageKcal = 1_180
        // 1,180 + 120 = 1,300, above the floor.
        #expect(ProteinWhatIf.result(justAbove, extraGrams: 30).note == nil)
        #expect(ProteinWhatIf.result(justAbove, extraGrams: 30).newKcal == 1_300)
    }

    @Test func theStepControlHidesOnceTheGoalIsMet() {
        let met = ProteinWhatIf.Input(
            averageProteinGrams: 105,
            goalProteinGrams: 100,
            averageKcal: 2_000,
            goalKcal: 2_000,
            minimumKcal: 1_200,
            stage: .normal
        )
        let result = ProteinWhatIf.result(met, extraGrams: 0)
        #expect(result.meetsGoal)
        #expect(!result.stepsAvailable)
        #expect(result.line == "You already meet your protein goal on a usual day.")
    }

    @Test func theSharesSumToTheWhole() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 4) { _, date in
            makeDay(date, macros: [(protein: 90, carbs: 210, fat: 62, kcal: 1_860)])
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        let total = model.lines.reduce(0.0) { $0 + $1.share }
        #expect(abs(total - 1) < 0.0001)
        // 90 x 4 = 360, 210 x 4 = 840, 62 x 9 = 558, total 1,758.
        #expect(abs(model.lines[0].share - 360.0 / 1_758.0) < 0.0001)
    }

    @Test func theGramsMatchTheDaysOwnTotals() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let entries: [(protein: Double, carbs: Double, fat: Double, kcal: Int)] = [
            (22, 58, 14, 460), (31, 42, 18, 520)
        ]
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 6) { index, date in
            index >= 3 ? makeDay(date, macros: entries) : makeDay(date)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        // The same numbers the Garden day card shows for those days.
        let reference = days.suffix(3)
        let proteinTotal = reference.reduce(0.0) { $0 + $1.proteinGrams }
        #expect(abs(model.lines[0].averageGrams - proteinTotal / 3) < 0.0001)
        for day in reference {
            #expect(MacrosCardBuilder.grams(of: .fat, in: day) == day.fatGrams)
        }
        #expect(model.averageCalories == SixtyDaysStatistics.calculate(days, calendar: calendar).averageCalories)
    }

    @Test func waterAveragesOnlyTheDaysThatHaveSome() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 5) { index, date in
            let water: Double = index == 3 ? 2_000 : (index == 4 ? 1_000 : 0)
            return makeDay(date, macros: [(protein: 30, carbs: 40, fat: 12, kcal: 400)], waterMilliliters: water)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        #expect(model.waterDayCount == 2)
        #expect(model.averageWaterMilliliters == 1_500)
        #expect(model.waterGoalMilliliters == Int(HydrationGoal.milliliters(for: .normal)))
    }

    @Test func sevenAndThirtyDayWindowsUseTheirOwnLoggedDayAverages() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 35) { index, date in
            guard (26...30).contains(index) else { return makeDay(date) }
            let offset = index - 25
            let water: Double = index == 26 ? 500 : (index == 28 ? 1_000 : (index == 29 ? 2_000 : 0))
            return makeDay(
                date,
                macros: [(protein: Double(offset * 10), carbs: Double(offset * 20), fat: Double(offset * 5), kcal: 900 + offset * 100)],
                waterMilliliters: water
            )
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)
        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        #expect(model.sevenDays.dayCount == 7)
        #expect(model.sevenDays.macroDayCount == 3)
        #expect(model.sevenDays.lines[0].averageGrams == 40)
        #expect(model.sevenDays.averageCalories == 1_300)
        #expect(model.sevenDays.waterDayCount == 2)
        #expect(model.sevenDays.averageWaterMilliliters == 1_500)
        #expect(model.sevenDays.proteinIdea(extraGrams: 10)?.proteinGrams == 50)
        #expect(model.thirtyDays.proteinIdea(extraGrams: 10)?.proteinGrams == 40)
        #expect(model.orbScales(range: .sevenDays, extraGrams: 10) != model.orbScales(range: .thirtyDays, extraGrams: 10))
        #expect(model.thirtyDays.dayCount == 30)
        #expect(model.thirtyDays.macroDayCount == 5)
        #expect(model.thirtyDays.lines[0].averageGrams == 30)
        #expect(model.thirtyDays.averageCalories == 1_200)
        #expect(model.thirtyDays.waterDayCount == 3)
        #expect(model.thirtyDays.averageWaterMilliliters == 1_167)
    }

    @Test func aLowDataWeekDoesNotShowPartialMacroAverages() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 30) { index, date in
            [20, 26, 29].contains(index)
                ? makeDay(date, macros: [(protein: 30, carbs: 40, fat: 12, kcal: 400)])
                : makeDay(date)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)
        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        #expect(model.thirtyDays.isReady)
        #expect(model.sevenDays.macroDayCount == 2)
        #expect(!model.sevenDays.isReady)
        #expect(model.sevenDays.lines.isEmpty)
        #expect(model.sevenDays.proteinInput == nil)
        #expect(model.sevenDays.calorieDayCount == 2)
        #expect(model.sevenDays.averageCalories == 400)
        #expect(model.orbScales(range: .sevenDays, extraGrams: 20) == [1, 1, 1])
    }

    @Test func malformedMacroMeasurementsAreNotCountedAsAverages() throws {
        let calendar = macrosCalendar
        let date = try macrosDate(2025, 5, 20, in: calendar)
        let malformed = makeDay(
            date,
            macros: [(protein: .nan, carbs: 40, fat: 12, kcal: 400)]
        )

        #expect(!MacrosCardBuilder.hasMacroValues(malformed))
    }

    @Test func oneMealNeverProducesNaN() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 3) { _, date in
            makeDay(date, macros: [(protein: 1, carbs: 0, fat: 0, kcal: 5)])
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        for line in model.lines {
            #expect(line.averageGrams.isFinite)
            #expect(line.share.isFinite)
            #expect((line.ratio ?? 0).isFinite)
        }
        #expect(model.headline.contains("g protein"))
        for extra in ProteinWhatIf.steps {
            let idea = try #require(model.proteinIdea(extraGrams: extra))
            #expect(idea.proteinShare.isFinite)
            #expect(idea.newKcal.isFinite)
        }
    }

    @Test func oneMealIsStillEmpty() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 60) { index, date in
            index == 59 ? makeDay(date, macros: [(protein: 30, carbs: 40, fat: 12, kcal: 400)]) : makeDay(date)
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let state = MacrosCardBuilder.build(snapshot: snapshot, now: now, calendar: calendar)

        #expect(emptyReason(from: state) != nil)
    }

    @Test func extremeMacroValuesStaySafeForFormattingAndWhatIf() {
        #expect(MacroAmountText.wholeNumber(.nan) == "—")
        #expect(MacroAmountText.nonnegativeInteger(.infinity) == nil)
        #expect(MacroAmountText.nonnegativeInteger(Double(Int.max)) == nil)

        let input = ProteinWhatIf.Input(
            averageProteinGrams: 20,
            goalProteinGrams: 100,
            averageKcal: 1_800,
            goalKcal: 2_000,
            minimumKcal: 1_200,
            stage: .normal
        )
        let result = ProteinWhatIf.result(input, extraGrams: Int.max)
        #expect(result.extraGrams == ProteinWhatIf.steps.last)
        #expect(result.kcalAdded == 120)
    }

    @Test func theOrbsStayInsideTheirBoundsAndGrowWithProtein() throws {
        let calendar = macrosCalendar
        let now = try macrosDate(2025, 5, 20, in: calendar)
        let days = consecutiveDays(endingAt: now, calendar: calendar, count: 4) { _, date in
            makeDay(date, macros: [(protein: 60, carbs: 200, fat: 60, kcal: 1_600)])
        }
        let snapshot = makeSnapshot(now: now, calendar: calendar, days: days)

        let model = try #require(macrosModel(from: MacrosCardBuilder.build(
            snapshot: snapshot, now: now, calendar: calendar
        )))

        let resting = model.orbScales(extraGrams: 0)
        let moreProtein = model.orbScales(extraGrams: 30)
        #expect(resting.count == 3)
        for scale in resting + moreProtein {
            #expect(scale >= 0.6)
            #expect(scale <= 1.35)
        }
        #expect(moreProtein[0] > resting[0])
    }
}
