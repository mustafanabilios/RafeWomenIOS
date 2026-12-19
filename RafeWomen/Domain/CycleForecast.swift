//
//  CycleForecast.swift
//  RafeWomen
//
//  Calendar-method estimates on top of CycleEngine for the cycle mini app:
//  logged and predicted periods, estimated ovulation, the fertile window,
//  the chance of pregnancy per day, and cycle history.
//
//  Method: the luteal phase is taken as 14 days, so ovulation is estimated
//  14 days before the next period. The fertile window is the 5 days before
//  ovulation, ovulation day and the day after. These are estimates from
//  dates only: every screen that shows them says they are not birth control.
//

import Foundation

enum CycleDayKind: Equatable {
    /// A day inside a logged period.
    case period
    /// A day Rafe expects a period (the rest of a running period, or a future one).
    case predictedPeriod
    /// The estimated ovulation day.
    case ovulation
    /// A day in the estimated fertile window.
    case fertile
    case none
}

enum PregnancyChance: Int, Comparable {
    case low = 0, medium, high

    static func < (lhs: PregnancyChance, rhs: PregnancyChance) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }
}

struct CycleHistoryEntry: Identifiable, Equatable {
    var id: Date { start }
    let start: Date
    let periodDays: Int
    /// Nil for the cycle that is still running.
    let cycleDays: Int?
}

struct CycleRingDay: Identifiable, Equatable {
    var id: Int { index }
    let index: Int
    let date: Date
    let kind: CycleDayKind
    let isToday: Bool
    let isPast: Bool
}

struct CycleForecast {
    static let lutealDays = 14
    static let fertileDaysBefore = 5
    static let fertileDaysAfter = 1
    /// A period with no end logged counts as running for at most this many days.
    static let maxOpenPeriodDays = 10
    /// A gap longer than this means periods in between were not logged.
    static let maxLoggedCycleDays = 60

    let calendar: Calendar
    let today: Date
    let snapshot: CycleSnapshot
    /// Logged period days, one range per logged period.
    let periods: [ClosedRange<Date>]
    /// Days Rafe expects a period: the rest of a running period and the next six.
    let predicted: [ClosedRange<Date>]
    /// Start of each predicted period, soonest first.
    let predictedStarts: [Date]
    /// Estimated ovulation days, oldest first.
    let ovulations: [Date]
    /// The fertile window around each ovulation, same order.
    let fertileRanges: [ClosedRange<Date>]
    let history: [CycleHistoryEntry]
    /// The start of the period that is still running, if any.
    let runningPeriodStart: Date?
    let lastStart: Date?
    /// The current cycle, one entry per day, for the ring. Built once.
    private(set) var ringDays: [CycleRingDay] = []

    var hasData: Bool { snapshot.hasData }
    var isInPeriod: Bool { runningPeriodStart != nil }

    // MARK: Building

    static func make(
        now: Date,
        calendar: Calendar = .current,
        logs: [PeriodLogRecord],
        settings: CycleSettingsRecord
    ) -> CycleForecast {
        let snapshot = CycleEngine.snapshot(now: now, calendar: calendar, logs: logs, settings: settings)
        let today = calendar.startOfDay(for: now)
        let sorted = logs.sorted { $0.startDate < $1.startDate }
        let periodLength = snapshot.periodLength
        let cycleLength = snapshot.cycleLength

        func shift(_ date: Date, _ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: date) ?? date
        }
        func distance(_ from: Date, _ to: Date) -> Int {
            calendar.dateComponents([.day], from: from, to: to).day ?? 0
        }

        var periods: [ClosedRange<Date>] = []
        var predicted: [ClosedRange<Date>] = []
        var predictedStarts: [Date] = []
        var ovulations: [Date] = []
        var history: [CycleHistoryEntry] = []
        var running: Date?

        let starts = sorted.map { calendar.startOfDay(for: $0.startDate) }
        for (index, log) in sorted.enumerated() {
            let start = starts[index]
            let nextStart: Date? = index + 1 < starts.count ? starts[index + 1] : nil
            var end: Date
            if let logged = log.endDate {
                end = max(calendar.startOfDay(for: logged), start)
            } else {
                end = shift(start, periodLength - 1)
            }
            if let nextStart, end >= nextStart { end = shift(nextStart, -1) }

            let isLast = index == sorted.count - 1
            if isLast, start <= today {
                if log.endDate == nil {
                    // Still running until she says it ended, for a few days at most.
                    if distance(start, today) < maxOpenPeriodDays { running = start }
                    let shown = min(end, today)
                    periods.append(start...max(shown, start))
                    if end > today { predicted.append(shift(today, 1)...end) }
                } else {
                    if today <= end { running = start }
                    periods.append(start...end)
                }
            } else {
                periods.append(start...end)
            }

            // Ovulation for this cycle: 14 days before the next start, logged or expected.
            let cycleEnd = nextStart ?? shift(start, cycleLength)
            let ovulation = shift(cycleEnd, -lutealDays)
            if ovulation > end { ovulations.append(ovulation) }

            history.append(CycleHistoryEntry(
                start: start,
                periodDays: distance(start, end) + 1,
                cycleDays: nextStart.map { distance(start, $0) }
            ))
        }

        // The next six periods. A late period is expected from today on.
        if let last = starts.last {
            var nextStart = shift(last, cycleLength)
            if nextStart < today { nextStart = today }
            for _ in 0..<6 {
                predictedStarts.append(nextStart)
                predicted.append(nextStart...shift(nextStart, periodLength - 1))
                // The cycle that begins with this period.
                ovulations.append(shift(nextStart, cycleLength - lutealDays))
                nextStart = shift(nextStart, cycleLength)
            }
            // The running cycle's ovulation follows the expected start when she is late.
            if let firstExpected = predictedStarts.first {
                let expectedOvulation = shift(firstExpected, -lutealDays)
                if expectedOvulation > shift(last, periodLength - 1),
                   !ovulations.contains(expectedOvulation) {
                    ovulations.removeAll { $0 > last && $0 < firstExpected }
                    ovulations.append(expectedOvulation)
                }
            }
        }

        let sortedOvulations = ovulations.sorted()
        var forecast = CycleForecast(
            calendar: calendar,
            today: today,
            snapshot: snapshot,
            periods: periods,
            predicted: predicted,
            predictedStarts: predictedStarts,
            ovulations: sortedOvulations,
            fertileRanges: sortedOvulations.map {
                shift($0, -fertileDaysBefore)...shift($0, fertileDaysAfter)
            },
            history: Array(history.reversed().prefix(6)),
            runningPeriodStart: running,
            lastStart: starts.last
        )
        forecast.ringDays = forecast.buildRingDays()
        return forecast
    }

    // MARK: Days

    private func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    private func shift(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    func days(from: Date, to: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(from), to: startOfDay(to)).day ?? 0
    }

    func kind(of date: Date) -> CycleDayKind {
        let day = startOfDay(date)
        if periods.contains(where: { $0.contains(day) }) { return .period }
        if predicted.contains(where: { $0.contains(day) }) { return .predictedPeriod }
        if ovulations.contains(day) { return .ovulation }
        if fertileRanges.contains(where: { $0.contains(day) }) { return .fertile }
        return .none
    }

    /// Calendar-method chance of pregnancy from unprotected sex on that day.
    func chance(on date: Date) -> PregnancyChance {
        guard hasData else { return .low }
        let day = startOfDay(date)
        switch kind(of: day) {
        case .period, .predictedPeriod: return .low
        default: break
        }
        var best = PregnancyChance.low
        for ovulation in ovulations {
            let toOvulation = days(from: day, to: ovulation)
            if (0...2).contains(toOvulation) { return .high }
            if (3...Self.fertileDaysBefore).contains(toOvulation) || toOvulation == -Self.fertileDaysAfter {
                best = max(best, .medium)
            }
        }
        return best
    }

    /// The ovulation of the current window or the next one.
    var upcomingOvulation: Date? {
        ovulations.first { shift($0, Self.fertileDaysAfter) >= today }
    }

    var fertileWindow: ClosedRange<Date>? {
        guard let ovulation = upcomingOvulation else { return nil }
        return shift(ovulation, -Self.fertileDaysBefore)...shift(ovulation, Self.fertileDaysAfter)
    }

    var isFertileToday: Bool { fertileWindow?.contains(today) ?? false }

    var nextPeriodStart: Date? { predictedStarts.first }

    var daysUntilNextPeriod: Int? { nextPeriodStart.map { days(from: today, to: $0) } }

    var daysLate: Int {
        if case .late(let days)? = snapshot.lateness { return days }
        return 0
    }

    /// Day of the running period, 1-based.
    var periodDayNumber: Int? {
        runningPeriodStart.map { days(from: $0, to: today) + 1 }
    }

    private func buildRingDays() -> [CycleRingDay] {
        guard let start = lastStart else { return [] }
        let count = min(max(snapshot.cycleLength, snapshot.dayOfCycle), 45)
        return (0..<count).map { index in
            let date = shift(start, index)
            return CycleRingDay(
                index: index,
                date: date,
                kind: kind(of: date),
                isToday: date == today,
                isPast: date < today
            )
        }
    }

    /// The phase of a given day of the cycle (1-based), on the engine's boundaries.
    func phase(onCycleDay day: Int) -> CyclePhase {
        let cycleLength = snapshot.cycleLength
        let follicularEnd = Int((13.0 * Double(cycleLength) / 28.0).rounded())
        let midCycleEnd = Int((16.0 * Double(cycleLength) / 28.0).rounded())
        if day <= snapshot.periodLength { return .menstrual }
        if day <= follicularEnd { return .follicular }
        if day <= midCycleEnd { return .midCycle }
        return .luteal
    }

    // MARK: History

    var averageCycleLength: Int { snapshot.cycleLength }

    var averagePeriodLength: Int {
        let ended = history.filter { $0.cycleDays != nil || !isInPeriod }
        guard !ended.isEmpty else { return snapshot.periodLength }
        let total = ended.reduce(0) { $0 + $1.periodDays }
        return Int((Double(total) / Double(ended.count)).rounded())
    }

    /// True when logged cycles vary by more than a week.
    var isIrregular: Bool {
        let lengths = history.compactMap(\.cycleDays).filter { $0 <= Self.maxLoggedCycleDays }
        guard let low = lengths.min(), let high = lengths.max(), lengths.count >= 3 else { return false }
        return high - low > 7
    }
}
