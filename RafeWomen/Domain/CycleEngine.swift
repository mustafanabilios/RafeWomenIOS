//
//  CycleEngine.swift
//  RafeWomen
//
//  Pure cycle calculations. No phase, prediction or lateness copy lives
//  here — numbers and rules only; copy comes from LifeStageClinicalConfig.
//  Fertile window, ovulation estimate and chance of pregnancy live in
//  CycleForecast, on top of this snapshot.
//

import Foundation

enum CyclePhase {
    case menstrual
    case follicular
    case midCycle
    case luteal
}

enum CycleTickState {
    case period
    case passed
    case today
    case future
}

/// Neutral lateness. A late period is never an alarm.
enum CycleLateness: Equatable {
    case notLate
    case late(days: Int)
}

struct CycleSnapshot: Equatable {
    var cycleLength: Int
    var periodLength: Int
    var dayOfCycle: Int
    /// Nil when there is no period data — Rafe does not guess phases.
    var phase: CyclePhase?
    var nextPeriodEstimate: Date?
    var uncertaintyDays: Int
    /// Days from today to the next-period estimate; negative means late.
    var daysUntilNext: Int?
    var lateness: CycleLateness?
    var lastPeriodRange: ClosedRange<Date>?
    /// One entry per day of the current cycle length.
    var tickStates: [CycleTickState]
    /// False when there are no period logs; phase and predictions are
    /// then not computed at all.
    var hasData: Bool
}

enum CycleEngine {

    /// Builds the cycle snapshot.
    ///
    /// - Parameters:
    ///   - now: the "today" anchor; always injected so this is testable.
    ///   - calendar: calendar used for all day arithmetic.
    ///   - logs: period logs in any order; sorted internally.
    ///   - settings: the user's typical cycle and period lengths.
    static func snapshot(
        now: Date,
        calendar: Calendar = .current,
        logs: [PeriodLogRecord],
        settings: CycleSettingsRecord
    ) -> CycleSnapshot {
        let sorted = logs.sorted { $0.startDate < $1.startDate }
        let typicalCycle = min(max(settings.typicalCycleLength, 21), 45)
        let typicalPeriod = min(max(settings.typicalPeriodLength, 2), 10)

        guard let last = sorted.last else {
            return CycleSnapshot(
                cycleLength: typicalCycle,
                periodLength: typicalPeriod,
                dayOfCycle: 0,
                phase: nil,
                nextPeriodEstimate: nil,
                uncertaintyDays: 2,
                daysUntilNext: nil,
                lateness: nil,
                lastPeriodRange: nil,
                tickStates: [],
                hasData: false
            )
        }

        // Cycle length: median of the last up to 6 gaps between
        // consecutive starts, clamped to 21...45. Without at least two
        // starts there are no gaps, so the typical length is used.
        var gaps: [Int] = []
        if sorted.count >= 2 {
            let starts = sorted.map { calendar.startOfDay(for: $0.startDate) }
            for index in 1..<starts.count {
                let gap = calendar.dateComponents([.day], from: starts[index - 1], to: starts[index]).day ?? 0
                gaps.append(gap)
            }
            // A gap of months means periods in between were not logged;
            // it says nothing about her cycle length.
            gaps = Array(gaps.filter { $0 <= 60 }.suffix(6))
        }
        let cycleLength: Int
        if gaps.isEmpty {
            cycleLength = typicalCycle
        } else {
            cycleLength = min(max(Self.median(gaps), 21), 45)
        }

        // Period length: the logged end date of the last period when
        // present, otherwise the typical period length.
        let periodLength: Int
        if let end = last.endDate {
            let days = (calendar.dateComponents([.day], from: calendar.startOfDay(for: last.startDate), to: calendar.startOfDay(for: end)).day ?? 0) + 1
            periodLength = min(max(days, 2), 10)
        } else {
            periodLength = typicalPeriod
        }

        // Day of cycle: days since the last start, plus one. It may
        // exceed the cycle length when the period is late.
        let lastStart = calendar.startOfDay(for: last.startDate)
        let today = calendar.startOfDay(for: now)
        let daysSinceStart = calendar.dateComponents([.day], from: lastStart, to: today).day ?? 0
        let dayOfCycle = max(daysSinceStart + 1, 1)

        // Phase boundaries scale with the cycle length. The mid-cycle
        // phase is never presented as ovulation.
        let follicularEnd = Int((13.0 * Double(cycleLength) / 28.0).rounded())
        let midCycleEnd = Int((16.0 * Double(cycleLength) / 28.0).rounded())
        let phase: CyclePhase
        if dayOfCycle <= periodLength {
            phase = .menstrual
        } else if dayOfCycle <= follicularEnd {
            phase = .follicular
        } else if dayOfCycle <= midCycleEnd {
            phase = .midCycle
        } else {
            phase = .luteal
        }

        let nextPeriodEstimate = calendar.date(byAdding: .day, value: cycleLength, to: lastStart) ?? lastStart
        let daysUntilNext = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: nextPeriodEstimate)).day ?? 0

        // Uncertainty: 2 days by default; when the logged gaps vary a
        // lot, the estimate is honest about it instead.
        var uncertaintyDays = 2
        if gaps.count >= 2 {
            let deviation = Self.standardDeviation(gaps)
            if deviation > 4 {
                uncertaintyDays = min(Int(deviation.rounded(.up)), 7)
            }
        }

        let lateness: CycleLateness = dayOfCycle > cycleLength ? .late(days: dayOfCycle - cycleLength) : .notLate

        let periodEnd = last.endDate ?? calendar.date(byAdding: .day, value: periodLength - 1, to: lastStart) ?? lastStart
        let lastPeriodRange = lastStart...calendar.startOfDay(for: periodEnd)

        // Ticks: today first, then period days, then passed days.
        var tickStates: [CycleTickState] = []
        for day in 1...cycleLength {
            if day == dayOfCycle && dayOfCycle <= cycleLength {
                tickStates.append(.today)
            } else if day <= periodLength {
                tickStates.append(.period)
            } else if day < dayOfCycle {
                tickStates.append(.passed)
            } else {
                tickStates.append(.future)
            }
        }

        return CycleSnapshot(
            cycleLength: cycleLength,
            periodLength: periodLength,
            dayOfCycle: dayOfCycle,
            phase: phase,
            nextPeriodEstimate: nextPeriodEstimate,
            uncertaintyDays: uncertaintyDays,
            daysUntilNext: daysUntilNext,
            lateness: lateness,
            lastPeriodRange: lastPeriodRange,
            tickStates: tickStates,
            hasData: true
        )
    }

    // MARK: - Small statistics helpers

    static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 0, sorted.count >= 2 {
            let average = (Double(sorted[middle - 1]) + Double(sorted[middle])) / 2.0
            return Int(average.rounded())
        }
        return sorted[middle]
    }

    static func standardDeviation(_ values: [Int]) -> Double {
        guard values.count >= 2 else { return 0 }
        let doubles = values.map(Double.init)
        let mean = doubles.reduce(0, +) / Double(doubles.count)
        let squared = doubles.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return (squared / Double(doubles.count)).squareRoot()
    }
}
