//
//  RhythmCardModel.swift
//  RafeWomen
//
//  Stage-aware Rhythm facts projected from the existing engines and the
//  user's sixty-day snapshot. No forecasts or physiology curves are added.
//

import Foundation

enum RhythmCycleDotState: Equatable {
    case period
    case passed
    case today
    case future
}

struct RhythmPhaseAverage: Identifiable, Equatable {
    let phase: SixtyDaysCyclePhase
    let averageCalories: Int
    let tendedDays: Int

    var id: String { phase.id }
}

struct RhythmCycleLoggedDay: Identifiable, Equatable {
    let cycleDay: Int
    let date: Date
    let phase: SixtyDaysCyclePhase?
    let calories: Int?
    let mealCount: Int

    var id: Int { cycleDay }
}

struct RhythmWeekdayAverage: Identifiable, Equatable {
    let weekday: Int
    let label: String
    let averageCalories: Int?
    let tendedDays: Int

    var id: Int { weekday }
}

struct CycleRhythmModel: Equatable {
    let cycleLength: Int
    let dayOfCycle: Int
    let phaseName: String?
    let tickStates: [RhythmCycleDotState]
    let loggedDays: [RhythmCycleLoggedDay]
    let phaseAverages: [RhythmPhaseAverage]
    let observation: String?
}

struct PregnancyRhythmModel: Equatable {
    let week: Int
    let trimesterTitle: String
    let babySize: String
    let focusChips: [String]
    let averageCalories: Int?
    let calorieTarget: Int?
    let tendedDays: Int
}

struct NursingRhythmModel: Equatable {
    let ageWeeks: Int
    let averageCalories: Int?
    let calorieTarget: Int?
    let tendedMealDays: Int
    let averageWaterMilliliters: Int?
    let hydrationGoalMilliliters: Int
    let waterDays: Int
    let calorieFloorNote: String?
}

struct NormalRhythmModel: Equatable {
    let weekdays: [RhythmWeekdayAverage]
    let tendedDays: Int
    let observation: String?
}

enum RhythmCardContent: Equatable {
    case cycle(CycleRhythmModel)
    case pregnancy(PregnancyRhythmModel)
    case nursing(NursingRhythmModel)
    case normal(NormalRhythmModel)
}

enum RhythmCardArtStyle: Equatable {
    case cycle([RhythmCycleDotState])
    case pregnancy(week: Int?)
    case nursing
    case normal

    static func forStage(_ stage: LifeStage) -> RhythmCardArtStyle {
        switch stage {
        case .cycle: .cycle([])
        case .pregnant: .pregnancy(week: nil)
        case .breastfeeding: .nursing
        case .normal: .normal
        }
    }
}

struct RhythmCardModel: Equatable {
    let stage: LifeStage
    let kicker: String
    let headline: String
    let content: RhythmCardContent

    var supportingLine: String {
        switch content {
        case .cycle:
            "The ring follows the period dates you logged."
        case .pregnancy:
            "Your week is calculated from the due date you entered."
        case .nursing:
            "A warm, log-led view of your days while breastfeeding."
        case .normal:
            "Averages use tended days from your own meal notes."
        }
    }

    var subtitle: String {
        switch content {
        case .cycle(let model):
            if let phaseName = model.phaseName {
                return "Cycle day \(model.dayOfCycle) · \(phaseName)"
            }
            return "Cycle day \(model.dayOfCycle)"
        case .pregnancy(let model):
            return "Week \(model.week) · \(model.trimesterTitle)"
        case .nursing(let model):
            return model.ageWeeks == 1 ? "Baby · 1 week" : "Baby · \(model.ageWeeks) weeks"
        case .normal:
            return "Weekday rhythm"
        }
    }

    var artStyle: RhythmCardArtStyle {
        switch content {
        case .cycle(let model): .cycle(model.tickStates)
        case .pregnancy(let model): .pregnancy(week: model.week)
        case .nursing: .nursing
        case .normal: .normal
        }
    }
}

enum RhythmCardBuilder {
    static let minimumNormalTendedDays = 14
    static let minimumPhaseDaysForBars = 2
    static let minimumPhasesForBars = 2
    static let minimumPhaseDaysForObservation = 3
    static let minimumObservationDifferencePercent = 3.0
    static let minimumWeekdaySamplesForObservation = 2
    static let minimumWeekdayDifferencePercent = 15.0
    static let nursingWindowDays = 30

    static func build(
        snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar = .current
    ) -> CardState<RhythmCardModel> {
        switch snapshot.currentStage {
        case .cycle:
            buildCycle(snapshot: snapshot, now: now, calendar: calendar)
        case .pregnant:
            buildPregnancy(snapshot: snapshot, now: now, calendar: calendar)
        case .breastfeeding:
            buildNursing(snapshot: snapshot, now: now, calendar: calendar)
        case .normal:
            buildNormal(snapshot: snapshot, now: now, calendar: calendar)
        }
    }

    private static func buildCycle(
        snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar
    ) -> CardState<RhythmCardModel> {
        let cycle = CycleEngine.snapshot(
            now: now,
            calendar: calendar,
            logs: snapshot.periodLogs,
            settings: snapshot.cycleSettings
        )
        guard cycle.hasData else {
            return .empty(EmptyReason(
                title: "Your cycle rhythm is just beginning",
                message: "Add your last period and your rhythm appears here.",
                nextStep: "Rafe uses the dates you choose to log; it never guesses your phases."
            ))
        }

        let phaseDays = Dictionary(grouping: tendedDays(snapshot, stage: .cycle, now: now, calendar: calendar)) {
            $0.lifeStage.phase
        }
        let phaseAverages = SixtyDaysCyclePhase.allCases.compactMap { phase -> RhythmPhaseAverage? in
            guard let days = phaseDays[phase], days.count >= minimumPhaseDaysForBars,
                  let average = averageCalories(in: days) else { return nil }
            return RhythmPhaseAverage(phase: phase, averageCalories: average, tendedDays: days.count)
        }
        let bars = phaseAverages.count >= minimumPhasesForBars ? phaseAverages : []
        let phaseName = cycle.phase.flatMap { LifeStageClinicalConfig.Cycle.phaseDisplayName[$0] }
        let dots = cycle.tickStates.map(RhythmCardBuilder.dotState(for:))
        let loggedDays = loggedCycleDays(
            snapshot: snapshot,
            cycleLength: cycle.cycleLength,
            now: now,
            calendar: calendar
        )
        let model = CycleRhythmModel(
            cycleLength: cycle.cycleLength,
            dayOfCycle: cycle.dayOfCycle,
            phaseName: phaseName,
            tickStates: dots,
            loggedDays: loggedDays,
            phaseAverages: bars,
            observation: cycleObservation(phaseDays: phaseDays)
        )
        return .ready(RhythmCardModel(
            stage: .cycle,
            kicker: "CYCLE RHYTHM",
            headline: phaseName.map { "Cycle day \(cycle.dayOfCycle) · \($0)" } ?? "Cycle day \(cycle.dayOfCycle)",
            content: .cycle(model)
        ))
    }

    private static func buildPregnancy(
        snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar
    ) -> CardState<RhythmCardModel> {
        guard let dueDate = snapshot.pregnancyDueDate else {
            return .empty(EmptyReason(
                title: "Your pregnancy week is waiting",
                message: "Add your due date to see your current week and trimester.",
                nextStep: "Your logged meals and the pregnancy engine are the only sources for this card."
            ))
        }

        let pregnancy = PregnancyEngine.snapshot(now: now, calendar: calendar, dueDate: dueDate)
        let weekDays = tendedDays(snapshot, stage: .pregnant, now: now, calendar: calendar)
            .filter { $0.lifeStage.pregnancyWeek == pregnancy.week }
        let target = targetCalories(in: snapshot, for: .pregnant)
        let model = PregnancyRhythmModel(
            week: pregnancy.week,
            trimesterTitle: trimesterTitle(pregnancy.trimester),
            babySize: PregnancyEngine.babySize(forWeek: pregnancy.week),
            focusChips: PregnancyEngine.focusChips(forTrimester: pregnancy.trimester),
            averageCalories: averageCalories(in: weekDays),
            calorieTarget: target,
            tendedDays: weekDays.count
        )
        return .ready(RhythmCardModel(
            stage: .pregnant,
            kicker: "YOUR PREGNANCY RHYTHM",
            headline: "Week \(pregnancy.week) · \(model.trimesterTitle)",
            content: .pregnancy(model)
        ))
    }

    private static func buildNursing(
        snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar
    ) -> CardState<RhythmCardModel> {
        guard let birthDate = snapshot.babyBirthDate else {
            return .empty(EmptyReason(
                title: "Your nursing rhythm is waiting",
                message: "Add your baby's birth date to see their age in weeks.",
                nextStep: "Your meal and water notes will appear here when you log them."
            ))
        }

        let nursing = NursingEngine.snapshot(now: now, calendar: calendar, birthDate: birthDate)
        let today = calendar.startOfDay(for: now)
        let cutoff = calendar.date(
            byAdding: .day,
            value: -(nursingWindowDays - 1),
            to: today
        ) ?? today
        let recentDays = availableDays(snapshot, now: now, calendar: calendar).filter { day in
            let date = calendar.startOfDay(for: day.date)
            return day.lifeStage.stage == .breastfeeding && date >= cutoff
        }
        let mealDays = recentDays.filter(\.isTended)
        let waterDays = recentDays.filter { $0.waterMilliliters > 0 }
        guard !mealDays.isEmpty || !waterDays.isEmpty else {
            return .empty(EmptyReason(
                title: "Your nursing rhythm is taking shape",
                message: "Your recent meal and water averages will appear as you log them.",
                nextStep: "A meal note or a water entry is enough to begin."
            ))
        }

        let waterAverage = averageWater(in: waterDays)
        let target = targetCalories(in: snapshot, for: .breastfeeding)
        let model = NursingRhythmModel(
            ageWeeks: nursing.ageWeeks,
            averageCalories: averageCalories(in: mealDays),
            calorieTarget: target,
            tendedMealDays: mealDays.count,
            averageWaterMilliliters: waterAverage,
            hydrationGoalMilliliters: Int(HydrationGoal.milliliters(for: .breastfeeding).rounded()),
            waterDays: waterDays.count,
            calorieFloorNote: nursingFloorNote(from: snapshot.dailyTarget)
        )
        return .ready(RhythmCardModel(
            stage: .breastfeeding,
            kicker: "YOUR NURSING RHYTHM",
            headline: nursing.ageWeeks == 1 ? "Baby · 1 week" : "Baby · \(nursing.ageWeeks) weeks",
            content: .nursing(model)
        ))
    }

    private static func buildNormal(
        snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar
    ) -> CardState<RhythmCardModel> {
        let days = tendedDays(snapshot, stage: .normal, now: now, calendar: calendar)
        guard days.count >= minimumNormalTendedDays else {
            return .empty(EmptyReason(
                title: "Your weekday rhythm is still forming",
                message: "Fourteen tended days help reveal a weekday pattern.",
                nextStep: "Keep logging meals when it feels useful; only your notes are counted."
            ))
        }

        let weekdays = weekdayAverages(days, calendar: calendar)
        let model = NormalRhythmModel(
            weekdays: weekdays,
            tendedDays: days.count,
            observation: weekdayObservation(weekdays)
        )
        return .ready(RhythmCardModel(
            stage: .normal,
            kicker: "YOUR WEEKDAY RHYTHM",
            headline: "Your week, in your own notes.",
            content: .normal(model)
        ))
    }

    private static func availableDays(
        _ snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar
    ) -> [DaySummary] {
        let today = calendar.startOfDay(for: now)
        return snapshot.days.filter { calendar.startOfDay(for: $0.date) <= today }
    }

    private static func tendedDays(
        _ snapshot: SixtyDaysSnapshot,
        stage: LifeStage,
        now: Date,
        calendar: Calendar
    ) -> [DaySummary] {
        availableDays(snapshot, now: now, calendar: calendar)
            .filter { $0.lifeStage.stage == stage && $0.isTended }
    }

    private static func loggedCycleDays(
        snapshot: SixtyDaysSnapshot,
        cycleLength: Int,
        now: Date,
        calendar: Calendar
    ) -> [RhythmCycleLoggedDay] {
        var latestByCycleDay: [Int: DaySummary] = [:]
        for day in availableDays(snapshot, now: now, calendar: calendar) {
            guard day.lifeStage.stage == .cycle,
                  let cycleDay = day.lifeStage.cycleDay,
                  (1...cycleLength).contains(cycleDay) else { continue }
            if let existing = latestByCycleDay[cycleDay], existing.date > day.date { continue }
            latestByCycleDay[cycleDay] = day
        }

        return latestByCycleDay.keys.sorted().compactMap { cycleDay in
            guard let day = latestByCycleDay[cycleDay] else { return nil }
            return RhythmCycleLoggedDay(
                cycleDay: cycleDay,
                date: day.date,
                phase: day.lifeStage.phase,
                calories: day.isTended ? day.calories : nil,
                mealCount: day.mealCount
            )
        }
    }

    private static func averageCalories(in days: [DaySummary]) -> Int? {
        guard !days.isEmpty else { return nil }
        let average = days.reduce(0.0) { $0 + Double($1.calories) } / Double(days.count)
        guard average.isFinite, average < Double(Int.max), average >= Double(Int.min) else { return nil }
        return Int(average.rounded())
    }

    private static func averageWater(in days: [DaySummary]) -> Int? {
        guard !days.isEmpty else { return nil }
        let average = days.reduce(0.0) { $0 + $1.waterMilliliters } / Double(days.count)
        guard average.isFinite, average < Double(Int.max), average >= 0 else { return nil }
        return Int(average.rounded())
    }

    private static func targetCalories(in snapshot: SixtyDaysSnapshot, for stage: LifeStage) -> Int? {
        if let target = snapshot.dailyTarget,
           target.activeLifeStage == stage,
           target.estimatedCalories.isFinite,
           target.estimatedCalories > 0,
           target.estimatedCalories < Double(Int.max) {
            return Int(target.estimatedCalories.rounded())
        }
        guard snapshot.goalKcal > 0 else { return nil }
        return snapshot.goalKcal
    }

    private static func cycleObservation(
        phaseDays: [SixtyDaysCyclePhase?: [DaySummary]]
    ) -> String? {
        let otherPhases: [SixtyDaysCyclePhase] = [.menstrual, .follicular, .midCycle]
        guard let lutealDays = phaseDays[.luteal], lutealDays.count >= minimumPhaseDaysForObservation,
              otherPhases.allSatisfy({ (phaseDays[$0]?.count ?? 0) >= minimumPhaseDaysForObservation }),
              let lutealAverage = averageCalories(in: lutealDays) else { return nil }
        let comparisonDays = otherPhases.flatMap { phaseDays[$0] ?? [] }
        guard let comparisonAverage = averageCalories(in: comparisonDays), comparisonAverage > 0 else { return nil }
        let difference = (Double(lutealAverage) - Double(comparisonAverage))
            / Double(comparisonAverage) * 100
        guard difference.isFinite, abs(difference) >= minimumObservationDifferencePercent else { return nil }
        let amount = Int(abs(difference).rounded()).formatted()
        let direction = difference > 0 ? "more" : "fewer"
        return "Your logs average about \(amount)% \(direction) calories on luteal days than in the other phases."
    }

    private static func weekdayAverages(
        _ days: [DaySummary],
        calendar: Calendar
    ) -> [RhythmWeekdayAverage] {
        let firstWeekday = min(max(calendar.firstWeekday, 1), 7)
        let symbols = calendar.shortWeekdaySymbols
        return (0..<7).compactMap { offset in
            let weekday = ((firstWeekday - 1 + offset) % 7) + 1
            guard symbols.indices.contains(weekday - 1) else { return nil }
            let matchingDays = days.filter { calendar.component(.weekday, from: $0.date) == weekday }
            return RhythmWeekdayAverage(
                weekday: weekday,
                label: symbols[weekday - 1],
                averageCalories: averageCalories(in: matchingDays),
                tendedDays: matchingDays.count
            )
        }
    }

    private static func weekdayObservation(_ weekdays: [RhythmWeekdayAverage]) -> String? {
        let observed = weekdays.filter {
            $0.tendedDays >= minimumWeekdaySamplesForObservation && $0.averageCalories != nil
        }
        guard let highest = observed.max(by: { ($0.averageCalories ?? 0) < ($1.averageCalories ?? 0) }),
              let lowest = observed.min(by: { ($0.averageCalories ?? 0) < ($1.averageCalories ?? 0) }),
              highest.weekday != lowest.weekday,
              let highAverage = highest.averageCalories,
              let lowAverage = lowest.averageCalories,
              lowAverage > 0 else { return nil }
        let difference = (Double(highAverage) - Double(lowAverage)) / Double(lowAverage) * 100
        guard difference.isFinite, difference >= minimumWeekdayDifferencePercent else { return nil }
        let amount = Int(difference.rounded()).formatted()
        return "Your logs average about \(amount)% more calories on \(highest.label) than on \(lowest.label)."
    }

    private static func nursingFloorNote(from target: DailyTarget?) -> String? {
        guard let target, target.activeLifeStage == .breastfeeding else { return nil }
        return target.explanation
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { line in
                let lowercased = line.lowercased()
                return lowercased.contains("gently raised")
                    && lowercased.contains("supportive")
                    && lowercased.contains("floor")
            }
            .map { $0.replacingOccurrences(of: "• ", with: "") }
    }

    private static func dotState(for state: CycleTickState) -> RhythmCycleDotState {
        switch state {
        case .period: .period
        case .passed: .passed
        case .today: .today
        case .future: .future
        }
    }

    private static func trimesterTitle(_ trimester: PregnancyTrimester) -> String {
        switch trimester {
        case .first: "First trimester"
        case .second: "Second trimester"
        case .third: "Third trimester"
        }
    }
}
