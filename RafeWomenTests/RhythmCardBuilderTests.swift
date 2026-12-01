import Foundation
import Testing
@testable import RafeWomen

private var rhythmCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    calendar.locale = Locale(identifier: "en_US_POSIX")
    return calendar
}

private func rhythmDate(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
}

private func rhythmMeal(_ date: Date, calories: Int) -> SixtyDaysMealEntry {
    SixtyDaysMealEntry(
        id: UUID(),
        createdAt: date.addingTimeInterval(12 * 3_600),
        title: "Meal note",
        calories: calories,
        slot: .lunch
    )
}

private func rhythmDay(
    _ date: Date,
    calories: Int? = nil,
    water: Double = 0,
    stage: LifeStage,
    phase: SixtyDaysCyclePhase? = nil,
    pregnancyWeek: Int? = nil,
    cycleDay: Int? = nil
) -> DaySummary {
    DaySummary(
        date: date,
        meals: calories.map { [rhythmMeal(date, calories: $0)] } ?? [],
        waterMilliliters: water,
        lifeStage: DayLifeStageInfo(stage: stage, cycleDay: cycleDay, phase: phase, pregnancyWeek: pregnancyWeek)
    )
}

private func rhythmSnapshot(
    stage: LifeStage,
    days: [DaySummary] = [],
    goalKcal: Int = 2_000,
    periodLogs: [PeriodLogRecord] = [],
    cycleSettings: CycleSettingsRecord = CycleSettingsRecord(),
    pregnancyDueDate: Date? = nil,
    babyBirthDate: Date? = nil,
    dailyTarget: DailyTarget? = nil
) -> SixtyDaysSnapshot {
    SixtyDaysSnapshot(
        days: days,
        currentStage: stage,
        goalKcal: goalKcal,
        goalProtein: 100,
        goalCarbs: 220,
        goalFat: 70,
        statistics: SixtyDaysStatistics.calculate(days, calendar: rhythmCalendar),
        hasEverLoggedMeal: days.contains(where: \.isTended),
        dailyTarget: dailyTarget,
        periodLogs: periodLogs,
        cycleSettings: cycleSettings,
        pregnancyDueDate: pregnancyDueDate,
        babyBirthDate: babyBirthDate
    )
}

private func rhythmReady(_ state: CardState<RhythmCardModel>) -> RhythmCardModel? {
    if case .ready(let model) = state { return model }
    return nil
}

private func rhythmEmpty(_ state: CardState<RhythmCardModel>) -> EmptyReason? {
    if case .empty(let reason) = state { return reason }
    return nil
}

private func rhythmTendedDays(
    endingAt now: Date,
    count: Int,
    calendar: Calendar,
    stage: LifeStage,
    calories: Int = 1_800
) -> [DaySummary] {
    (0..<count).compactMap { offset in
        guard let date = calendar.date(byAdding: .day, value: offset - count + 1, to: now) else { return nil }
        return rhythmDay(date, calories: calories, stage: stage)
    }
}

struct RhythmCardBuilderTests {

    @Test func everyStageHasAnEmptyStateWithoutItsRequiredData() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)

        #expect(rhythmEmpty(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .cycle), now: now, calendar: calendar
        )) != nil)
        #expect(rhythmEmpty(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .pregnant), now: now, calendar: calendar
        )) != nil)
        #expect(rhythmEmpty(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .breastfeeding), now: now, calendar: calendar
        )) != nil)
        #expect(rhythmEmpty(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .normal, days: rhythmTendedDays(
                endingAt: now, count: RhythmCardBuilder.minimumNormalTendedDays - 1,
                calendar: calendar, stage: .normal
            )), now: now, calendar: calendar
        )) != nil)
    }

    @Test func everyStageBuildsFromItsOwnSourceData() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let periodStart = try #require(calendar.date(byAdding: .day, value: -10, to: now))
        let cycle = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .cycle,
                periodLogs: [PeriodLogRecord(id: UUID(), startDate: periodStart, endDate: nil)]
            ), now: now, calendar: calendar
        )))
        guard case .cycle(let cycleModel) = cycle.content else {
            Issue.record("expected cycle-specific Rhythm content")
            return
        }
        #expect(cycleModel.dayOfCycle == 11)
        #expect(cycleModel.tickStates.count == cycleModel.cycleLength)
        #expect(cycleModel.phaseName != nil)

        let dueDate = try #require(calendar.date(byAdding: .day, value: 90, to: now))
        let pregnancy = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .pregnant, pregnancyDueDate: dueDate),
            now: now,
            calendar: calendar
        )))
        guard case .pregnancy(let pregnancyModel) = pregnancy.content else {
            Issue.record("expected pregnancy-specific Rhythm content")
            return
        }
        #expect(pregnancyModel.week >= 1 && pregnancyModel.week <= 40)
        #expect(pregnancyModel.averageCalories == nil)

        let nursingDate = try #require(calendar.date(byAdding: .day, value: -20, to: now))
        let nursing = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .breastfeeding,
                days: [rhythmDay(nursingDate, water: 700, stage: .breastfeeding)],
                babyBirthDate: nursingDate
            ), now: now, calendar: calendar
        )))
        guard case .nursing(let nursingModel) = nursing.content else {
            Issue.record("expected nursing-specific Rhythm content")
            return
        }
        #expect(nursingModel.waterDays == 1)
        #expect(nursingModel.averageWaterMilliliters == 700)
        #expect(nursingModel.tendedMealDays == 0)
        #expect(nursingModel.averageCalories == nil)

        let normal = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .normal,
                days: rhythmTendedDays(
                    endingAt: now, count: RhythmCardBuilder.minimumNormalTendedDays,
                    calendar: calendar, stage: .normal
                )
            ), now: now, calendar: calendar
        )))
        guard case .normal(let normalModel) = normal.content else {
            Issue.record("expected normal-specific Rhythm content")
            return
        }
        #expect(normalModel.tendedDays == RhythmCardBuilder.minimumNormalTendedDays)
        #expect(normalModel.weekdays.count == 7)
    }

    @Test func cycleDaySelectionContainsOnlyTheLatestActualSnapshotNotes() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let periodStart = try #require(calendar.date(byAdding: .day, value: -10, to: now))
        let olderDay = try #require(calendar.date(byAdding: .day, value: -5, to: now))
        let olderCycleDayNine = try #require(calendar.date(byAdding: .day, value: -7, to: now))
        let latestDay = try #require(calendar.date(byAdding: .day, value: -2, to: now))
        let futureDay = try #require(calendar.date(byAdding: .day, value: 1, to: now))
        let model = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .cycle,
                days: [
                    rhythmDay(olderDay, calories: 1_600, stage: .cycle, phase: .follicular, cycleDay: 6),
                    rhythmDay(olderCycleDayNine, calories: 1_700, stage: .cycle, phase: .follicular, cycleDay: 9),
                    rhythmDay(latestDay, calories: 1_850, stage: .cycle, phase: .follicular, cycleDay: 9),
                    rhythmDay(futureDay, calories: 2_500, stage: .cycle, phase: .luteal, cycleDay: 12),
                    rhythmDay(latestDay, calories: 2_200, stage: .normal, cycleDay: 8)
                ],
                periodLogs: [PeriodLogRecord(id: UUID(), startDate: periodStart, endDate: nil)]
            ),
            now: now,
            calendar: calendar
        )))

        guard case .cycle(let cycle) = model.content else {
            Issue.record("expected cycle-specific Rhythm content")
            return
        }
        #expect(cycle.loggedDays.map(\.cycleDay) == [6, 9])
        #expect(cycle.loggedDays.first?.calories == 1_600)
        #expect(cycle.loggedDays.last?.date == latestDay)
        #expect(cycle.loggedDays.last?.calories == 1_850)
        #expect(cycle.loggedDays.last?.phase == .follicular)
    }

    @Test func cyclePhaseBarsAndObservationsRespectTheirSampleThresholds() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let periodStart = try #require(calendar.date(byAdding: .day, value: -20, to: now))
        let log = PeriodLogRecord(id: UUID(), startDate: periodStart, endDate: nil)

        func state(with counts: [SixtyDaysCyclePhase: Int], lutealCalories: Int) -> CardState<RhythmCardModel> {
            var days: [DaySummary] = []
            var offset = -40
            for phase in SixtyDaysCyclePhase.allCases {
                let count = counts[phase, default: 0]
                for _ in 0..<count {
                    guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
                    days.append(rhythmDay(
                        date,
                        calories: phase == .luteal ? lutealCalories : 1_000,
                        stage: .cycle,
                        phase: phase
                    ))
                    offset += 1
                }
            }
            return RhythmCardBuilder.build(
                snapshot: rhythmSnapshot(stage: .cycle, days: days, periodLogs: [log]),
                now: now,
                calendar: calendar
            )
        }

        let twoPhases = try #require(rhythmReady(state(
            with: [.menstrual: 2, .luteal: 2], lutealCalories: 1_100
        )))
        guard case .cycle(let twoPhaseModel) = twoPhases.content else {
            Issue.record("expected cycle content")
            return
        }
        #expect(twoPhaseModel.phaseAverages.count == 2)
        #expect(twoPhaseModel.observation == nil)

        let onePhase = try #require(rhythmReady(state(with: [.luteal: 3], lutealCalories: 1_100)))
        guard case .cycle(let onePhaseModel) = onePhase.content else {
            Issue.record("expected cycle content")
            return
        }
        #expect(onePhaseModel.phaseAverages.isEmpty)

        let belowObservationSamples = try #require(rhythmReady(state(
            with: [.menstrual: 2, .follicular: 2, .midCycle: 2, .luteal: 2],
            lutealCalories: 1_100
        )))
        guard case .cycle(let belowSamplesModel) = belowObservationSamples.content else {
            Issue.record("expected cycle content")
            return
        }
        #expect(belowSamplesModel.observation == nil)

        let belowDifference = try #require(rhythmReady(state(
            with: [.menstrual: 3, .follicular: 3, .midCycle: 3, .luteal: 3],
            lutealCalories: 1_020
        )))
        guard case .cycle(let belowDifferenceModel) = belowDifference.content else {
            Issue.record("expected cycle content")
            return
        }
        #expect(belowDifferenceModel.observation == nil)

        let aboveThreshold = try #require(rhythmReady(state(
            with: [.menstrual: 3, .follicular: 3, .midCycle: 3, .luteal: 3],
            lutealCalories: 1_100
        )))
        guard case .cycle(let observedModel) = aboveThreshold.content else {
            Issue.record("expected cycle content")
            return
        }
        #expect(observedModel.observation?.contains("10% more calories") == true)
    }

    @Test func weekdayBarsFollowSundayAndMondayCalendarStarts() throws {
        let gregorian = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: gregorian)

        for (firstWeekday, expectedStart) in [(1, 1), (2, 2)] {
            var calendar = gregorian
            calendar.firstWeekday = firstWeekday
            let days = rhythmTendedDays(
                endingAt: now,
                count: RhythmCardBuilder.minimumNormalTendedDays,
                calendar: calendar,
                stage: .normal
            )
            let model = try #require(rhythmReady(RhythmCardBuilder.build(
                snapshot: rhythmSnapshot(stage: .normal, days: days),
                now: now,
                calendar: calendar
            )))
            guard case .normal(let normal) = model.content else {
                Issue.record("expected normal-specific Rhythm content")
                return
            }
            let expected = (0..<7).map { ((expectedStart - 1 + $0) % 7) + 1 }
            #expect(normal.weekdays.map(\.weekday) == expected)
            #expect(normal.weekdays.first?.label == (firstWeekday == 1 ? "Sun" : "Mon"))
            #expect(normal.weekdays.allSatisfy { $0.tendedDays == 2 })
        }
    }

    @Test func pregnancyWeekClampsForPastAndFarFutureDueDates() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let farFuture = try #require(calendar.date(byAdding: .day, value: 700, to: now))
        let farPast = try #require(calendar.date(byAdding: .day, value: -700, to: now))

        let earliest = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .pregnant, pregnancyDueDate: farFuture),
            now: now,
            calendar: calendar
        )))
        let latest = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(stage: .pregnant, pregnancyDueDate: farPast),
            now: now,
            calendar: calendar
        )))
        guard case .pregnancy(let earliestModel) = earliest.content,
              case .pregnancy(let latestModel) = latest.content else {
            Issue.record("expected pregnancy-specific Rhythm content")
            return
        }
        #expect(earliestModel.week == 1)
        #expect(latestModel.week == 40)
    }

    @Test func pregnancyAveragesUseTheCurrentHistoryWeekAndNursingUsesLoggedWaterInItsThirtyDayWindow() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let dueDate = try #require(calendar.date(byAdding: .day, value: 90, to: now))
        let currentWeek = PregnancyEngine.snapshot(now: now, calendar: calendar, dueDate: dueDate).week
        let currentWeekDay = try #require(calendar.date(byAdding: .day, value: -2, to: now))
        let otherWeekDay = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        let pregnancy = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .pregnant,
                days: [
                    rhythmDay(currentWeekDay, calories: 2_000, stage: .pregnant, pregnancyWeek: currentWeek),
                    rhythmDay(otherWeekDay, calories: 2_500, stage: .pregnant, pregnancyWeek: currentWeek - 1)
                ],
                pregnancyDueDate: dueDate
            ),
            now: now,
            calendar: calendar
        )))
        guard case .pregnancy(let pregnancyModel) = pregnancy.content else {
            Issue.record("expected pregnancy-specific Rhythm content")
            return
        }
        #expect(pregnancyModel.tendedDays == 1)
        #expect(pregnancyModel.averageCalories == 2_000)

        let olderWaterDay = try #require(calendar.date(byAdding: .day, value: -31, to: now))
        let recentWaterDay = try #require(calendar.date(byAdding: .day, value: -29, to: now))
        let unloggedWaterDay = try #require(calendar.date(byAdding: .day, value: -2, to: now))
        let birthDate = try #require(calendar.date(byAdding: .day, value: -60, to: now))
        let nursing = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .breastfeeding,
                days: [
                    rhythmDay(olderWaterDay, water: 5_000, stage: .breastfeeding),
                    rhythmDay(recentWaterDay, water: 1_000, stage: .breastfeeding),
                    rhythmDay(unloggedWaterDay, stage: .breastfeeding)
                ],
                babyBirthDate: birthDate
            ),
            now: now,
            calendar: calendar
        )))
        guard case .nursing(let nursingModel) = nursing.content else {
            Issue.record("expected nursing-specific Rhythm content")
            return
        }
        #expect(nursingModel.waterDays == 1)
        #expect(nursingModel.averageWaterMilliliters == 1_000)
    }

    @Test func babyBornTodayHasZeroCompletedWeeksWithoutInventingMealData() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let model = try #require(rhythmReady(RhythmCardBuilder.build(
            snapshot: rhythmSnapshot(
                stage: .breastfeeding,
                days: [rhythmDay(now, water: 500, stage: .breastfeeding)],
                babyBirthDate: now
            ),
            now: now,
            calendar: calendar
        )))
        guard case .nursing(let nursing) = model.content else {
            Issue.record("expected nursing-specific Rhythm content")
            return
        }
        #expect(nursing.ageWeeks == 0)
        #expect(nursing.averageCalories == nil)
        #expect(nursing.averageWaterMilliliters == 500)
    }

    @Test func rhythmRemainsProLockedAndRetainsItsTideGateIdentity() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(2025, 5, 20, in: calendar)
        let deck = InsightsDeckModelBuilder.build(
            snapshot: rhythmSnapshot(stage: .normal),
            isPro: false,
            now: now,
            calendar: calendar
        )

        #expect(deck.state(for: .rhythm).isLocked)
        #expect(GateID.tideInsights.rawValue == "tideInsights")
    }
}
