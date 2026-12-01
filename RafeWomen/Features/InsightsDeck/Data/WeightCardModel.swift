//
//  WeightCardModel.swift
//  RafeWomen
//
//  A value-only projection of WeightStore history for the Insights card.
//  The builder owns range filtering, downsampling and pace calculation;
//  the views only format and draw the prepared result.
//

import Foundation

/// The preference is local to weight presentation; logging remains available
/// while a user chooses to keep weight values out of view.
enum WeightNumberVisibility {
    static let key = "rafe.insights.hideWeightNumbers"

    static func display(
        _ value: String,
        label: String,
        hidden: Bool
    ) -> String {
        guard hidden else { return value }
        let text = "\(label) \(value)".lowercased()
        let tokens = text.split { !$0.isLetter }
        let hasWeightUnit = tokens.contains { token in
            ["kg", "lb", "lbs", "st", "stone", "stones"].contains(String(token))
        }
        return label.localizedCaseInsensitiveContains("weight") || hasWeightUnit ? "Hidden" : value
    }
}

/// Rafe stores weights in kilograms. Display follows the device's existing
/// locale-based measurement convention, also used by the Lightness Path pace.
enum WeightDisplayUnit: Equatable {
    case kilograms
    case pounds
    case stones

    static var preferred: WeightDisplayUnit { preferred(for: .current) }

    static func preferred(for locale: Locale) -> WeightDisplayUnit {
        switch locale.measurementSystem {
        case .us: .pounds
        case .uk: .stones
        default: .kilograms
        }
    }

    private var unitMass: UnitMass {
        switch self {
        case .kilograms: .kilograms
        case .pounds: .pounds
        case .stones: .stones
        }
    }

    var symbol: String {
        switch self {
        case .kilograms: "kg"
        case .pounds: "lb"
        case .stones: "st"
        }
    }

    func value(fromKilograms kilograms: Double) -> Double {
        Measurement(value: kilograms, unit: UnitMass.kilograms)
            .converted(to: unitMass).value
    }

    func kilograms(fromValue value: Double) -> Double {
        Measurement(value: value, unit: unitMass)
            .converted(to: .kilograms).value
    }

    func formatted(
        kilograms: Double,
        locale: Locale = .current,
        fractionDigits: Int = 1
    ) -> String {
        guard kilograms.isFinite else { return "—" }
        let value = value(fromKilograms: kilograms)
        guard value.isFinite else { return "—" }
        let amount = value.formatted(
            .number.locale(locale).precision(.fractionLength(fractionDigits))
        )
        return "\(amount) \(symbol)"
    }

    func formattedChange(
        kilograms: Double,
        locale: Locale = .current
    ) -> String {
        guard kilograms.isFinite else { return "—" }
        let value = value(fromKilograms: kilograms)
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "")
        return "\(sign)\(formatted(kilograms: abs(kilograms), locale: locale))"
    }
}

struct WeightRangeSummary: Equatable {
    let recordCount: Int
    /// The original points used to draw the chart, capped by the builder.
    let chartEntries: [WeightRecord]
    let firstEntry: WeightRecord?
    let latestEntry: WeightRecord?
    let paceKilogramsPerWeek: Double?
    let chartStart: Date
    let chartEnd: Date

    var chartDomain: ClosedRange<Date> { chartStart...chartEnd }

    var changeKilograms: Double? {
        guard let firstEntry, let latestEntry else { return nil }
        let change = latestEntry.kg - firstEntry.kg
        return change.isFinite ? change : nil
    }

    static func empty(start: Date, end: Date) -> WeightRangeSummary {
        WeightRangeSummary(
            recordCount: 0,
            chartEntries: [],
            firstEntry: nil,
            latestEntry: nil,
            paceKilogramsPerWeek: nil,
            chartStart: start,
            chartEnd: end
        )
    }
}

struct WeightDirectionPoint: Identifiable, Equatable {
    let record: WeightRecord
    let progress: Double

    var id: UUID { record.id }
}

struct WeightCardMilestone: Identifiable, Equatable {
    let title: String
    let detail: String
    let symbol: String
    let achieved: Bool

    var id: String { title }
}

struct WeightCardCopy: Equatable {
    let eyebrow: String
    let headline: String
    let supportingLine: String

    static func forStage(_ stage: LifeStage) -> WeightCardCopy {
        switch stage {
        case .normal:
            WeightCardCopy(
                eyebrow: "YOUR · LIGHTNESS PATH",
                headline: "The scale is one small note, not the whole story.",
                supportingLine: "A longer view gathers the check-ins you choose to make."
            )
        case .cycle:
            WeightCardCopy(
                eyebrow: "YOUR · LIGHTNESS PATH",
                headline: "The scale is one small note, not the whole story.",
                supportingLine: "Each check-in is one moment in a wider record."
            )
        case .pregnant:
            WeightCardCopy(
                eyebrow: "YOUR · LIGHTNESS PATH",
                headline: "A gentle record through pregnancy.",
                supportingLine: "These are your own check-ins, not a pace or target."
            )
        case .breastfeeding:
            WeightCardCopy(
                eyebrow: "YOUR · LIGHTNESS PATH",
                headline: "A gentle record while breastfeeding.",
                supportingLine: "Your check-ins remain a record, never a direction to meet."
            )
        }
    }
}

struct WeightCardModel: Equatable {
    let stage: LifeStage
    let entryCount: Int
    let ranges: [WeightJourneyRange: WeightRangeSummary]
    let goalKilograms: Double?
    let recentChangeKilograms: Double?
    let directionProgress: Double?
    let directionPoints: [WeightDirectionPoint]
    let sixtyDayTrend: WeightRangeSummary
    let milestones: [WeightCardMilestone]
    let copy: WeightCardCopy

    var subtitle: String { copy.headline }

    func range(_ range: WeightJourneyRange) -> WeightRangeSummary {
        ranges[range] ?? .empty(start: .distantPast, end: .distantFuture)
    }

    func latestWeightText(
        for range: WeightJourneyRange,
        hidden: Bool,
        unit: WeightDisplayUnit = .preferred,
        locale: Locale = .current
    ) -> String {
        guard let latest = self.range(range).latestEntry else { return "No check-ins in this range" }
        return WeightNumberVisibility.display(
            unit.formatted(kilograms: latest.kg, locale: locale),
            label: "Weight",
            hidden: hidden
        )
    }

    func paceText(
        for range: WeightJourneyRange,
        hidden: Bool,
        unit: WeightDisplayUnit = .preferred,
        locale: Locale = .current
    ) -> String? {
        guard stage != .pregnant, stage != .breastfeeding,
              let pace = self.range(range).paceKilogramsPerWeek else { return nil }
        if hidden { return "Hidden" }
        return unit.formattedChange(kilograms: pace, locale: locale) + "/week"
    }
}

enum WeightCardBuilder {
    static let minimumEntries = 2
    static let maximumChartPoints = 40
    static let trendWindowDays = 60

    static func build(
        entries: [WeightRecord],
        stage: LifeStage,
        now: Date,
        goalKilograms: Double? = nil,
        calendar: Calendar = .current
    ) -> CardState<WeightCardModel> {
        let ordered = entries
            .filter { $0.kg.isFinite && (30...300).contains($0.kg) && $0.date <= now }
            .sorted { $0.date < $1.date }

        guard ordered.count >= minimumEntries else {
            return .empty(EmptyReason(
                title: "Your path is just beginning",
                message: "Two check-ins make a line to look back on.",
                nextStep: "Log a weight check-in whenever it feels useful."
            ))
        }

        var ranges: [WeightJourneyRange: WeightRangeSummary] = [:]
        for range in WeightJourneyRange.allCases {
            let visible = filteredEntries(in: ordered, range: range, now: now, calendar: calendar)
            let domain = chartDomain(for: visible, range: range, now: now, calendar: calendar)
            ranges[range] = rangeSummary(visible, domain: domain)
        }

        let today = calendar.startOfDay(for: now)
        let trendStart = calendar.date(
            byAdding: .day,
            value: -(trendWindowDays - 1),
            to: today
        ) ?? today
        let trendEnd = max(now, trendStart.addingTimeInterval(86_400))
        let trendEntries = ordered.filter { $0.date >= trendStart }
        let trend = rangeSummary(trendEntries, domain: trendStart...trendEnd)
        let savedGoal = goalKilograms.flatMap { value in
            value.isFinite && (30...300).contains(value) ? value : nil
        }
        let firstWeight = ordered.first?.kg
        let latestWeight = ordered.last?.kg
        let canShowPace = stage != .pregnant && stage != .breastfeeding
        let directionPoints: [WeightDirectionPoint]
        let directionProgress: Double?
        if canShowPace, let savedGoal, let firstWeight {
            directionPoints = downsample(ordered, maximumPoints: maximumChartPoints).map { record in
                WeightDirectionPoint(
                    record: record,
                    progress: progress(from: firstWeight, to: record.kg, goal: savedGoal)
                )
            }
            directionProgress = latestWeight.map { progress(from: firstWeight, to: $0, goal: savedGoal) }
        } else {
            directionPoints = []
            directionProgress = nil
        }

        return .ready(WeightCardModel(
            stage: stage,
            entryCount: ordered.count,
            ranges: ranges,
            goalKilograms: savedGoal,
            recentChangeKilograms: recentChange(in: ordered, calendar: calendar),
            directionProgress: directionProgress,
            directionPoints: directionPoints,
            sixtyDayTrend: trend,
            milestones: milestones(for: ordered, goal: savedGoal, stage: stage),
            copy: WeightCardCopy.forStage(stage)
        ))
    }

    static func downsample(_ entries: [WeightRecord], maximumPoints: Int) -> [WeightRecord] {
        guard maximumPoints > 0 else { return [] }
        guard entries.count > maximumPoints,
              let first = entries.first, let last = entries.last else { return entries }
        if maximumPoints == 1 { return [first] }
        if maximumPoints == 2 { return [first, last] }

        let interiorCount = entries.count - 2
        if maximumPoints == 3 {
            let span = last.kg - first.kg
            var selected: (index: Int, record: WeightRecord, deviation: Double)?
            for (index, record) in entries.enumerated() where index > 0 && index < entries.count - 1 {
                let fraction = Double(index) / Double(entries.count - 1)
                let expected = first.kg + span * fraction
                let deviation = abs(record.kg - expected)
                if let current = selected {
                    if deviation > current.deviation {
                        selected = (index, record, deviation)
                    }
                } else {
                    selected = (index, record, deviation)
                }
            }
            guard let selected else { return [first, last] }
            return [first, selected.record, last]
        }

        let bucketCount = max((maximumPoints - 2) / 2, 1)
        var result = [first]
        for bucket in 0..<bucketCount {
            let start = 1 + bucket * interiorCount / bucketCount
            let end = 1 + (bucket + 1) * interiorCount / bucketCount
            var minimum: (index: Int, record: WeightRecord)?
            var maximum: (index: Int, record: WeightRecord)?

            for (index, record) in entries.enumerated() where index >= start && index < end {
                if let currentMinimum = minimum {
                    if record.kg < currentMinimum.record.kg {
                        minimum = (index, record)
                    }
                } else {
                    minimum = (index, record)
                }
                if let currentMaximum = maximum {
                    if record.kg > currentMaximum.record.kg {
                        maximum = (index, record)
                    }
                } else {
                    maximum = (index, record)
                }
            }

            if let minimum, let maximum {
                if minimum.index == maximum.index {
                    result.append(minimum.record)
                } else if minimum.index < maximum.index {
                    result.append(minimum.record)
                    result.append(maximum.record)
                } else {
                    result.append(maximum.record)
                    result.append(minimum.record)
                }
            } else if let minimum {
                result.append(minimum.record)
            }
        }
        result.append(last)
        return result
    }

    private static func rangeSummary(
        _ entries: [WeightRecord],
        domain: ClosedRange<Date>
    ) -> WeightRangeSummary {
        WeightRangeSummary(
            recordCount: entries.count,
            chartEntries: downsample(entries, maximumPoints: maximumChartPoints),
            firstEntry: entries.first,
            latestEntry: entries.last,
            paceKilogramsPerWeek: WeightPace.kilogramsPerWeek(for: entries),
            chartStart: domain.lowerBound,
            chartEnd: domain.upperBound
        )
    }

    private static func recentChange(in entries: [WeightRecord], calendar: Calendar) -> Double? {
        guard let latest = entries.last,
              let cutoff = calendar.date(byAdding: .day, value: -30, to: latest.date),
              let earlier = entries.last(where: { $0.date <= cutoff })
                ?? entries.first(where: { $0.date < latest.date }) else { return nil }
        let change = latest.kg - earlier.kg
        return change.isFinite ? change : nil
    }

    private static func progress(from start: Double, to current: Double, goal: Double) -> Double {
        let distance = start - goal
        guard abs(distance) > 0.01 else { return abs(current - goal) < 0.05 ? 1 : 0 }
        return min(max((start - current) / distance, 0), 1)
    }

    private static func milestones(
        for entries: [WeightRecord],
        goal: Double?,
        stage: LifeStage
    ) -> [WeightCardMilestone] {
        let latest = entries.last?.kg
        let goalIsNotAProgressTarget = stage == .pregnant || stage == .breastfeeding
        let reachedGoal = !goalIsNotAProgressTarget
            && (goal.map { target in latest.map { abs($0 - target) < 0.05 } ?? false } ?? false)
        let goalDetail: String
        if goal == nil {
            goalDetail = "Set a direction that feels right for you"
        } else if goalIsNotAProgressTarget {
            goalDetail = "Saved direction"
        } else if reachedGoal {
            goalDetail = "Reached with care"
        } else {
            goalDetail = "A direction, never a deadline"
        }
        return [
            WeightCardMilestone(
                title: "First check-in",
                detail: entries.first?.date.formatted(date: .abbreviated, time: .omitted) ?? "Waiting for your first note",
                symbol: "leaf",
                achieved: !entries.isEmpty
            ),
            WeightCardMilestone(
                title: "Seven check-ins",
                detail: entries.count >= 7 ? "Seven moments recorded" : "\(entries.count) of 7 moments",
                symbol: "7.circle",
                achieved: entries.count >= 7
            ),
            WeightCardMilestone(
                title: "A month of showing up",
                detail: entries.count >= 30 ? "Thirty moments recorded" : "\(entries.count) of 30 moments",
                symbol: "calendar",
                achieved: entries.count >= 30
            ),
            WeightCardMilestone(
                title: "Your chosen goal",
                detail: goalDetail,
                symbol: "target",
                achieved: reachedGoal
            )
        ]
    }

    private static func filteredEntries(
        in entries: [WeightRecord],
        range: WeightJourneyRange,
        now: Date,
        calendar: Calendar
    ) -> [WeightRecord] {
        guard let days = range.days,
              let cutoff = calendar.date(byAdding: .day, value: -days, to: now) else { return entries }
        return entries.filter { $0.date >= cutoff }
    }

    private static func chartDomain(
        for entries: [WeightRecord],
        range: WeightJourneyRange,
        now: Date,
        calendar: Calendar
    ) -> ClosedRange<Date> {
        let start: Date
        if let days = range.days {
            start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        } else {
            start = entries.first?.date ?? calendar.date(byAdding: .day, value: -30, to: now) ?? now
        }
        let end = max(now, start.addingTimeInterval(86_400))
        return start...end
    }
}
