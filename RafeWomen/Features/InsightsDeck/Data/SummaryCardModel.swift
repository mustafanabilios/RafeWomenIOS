//
//  SummaryCardModel.swift
//  RafeWomen
//
//  A pure digest of the other Insights cards and the user's visible history.
//

import Foundation

enum SummaryTileStatus: Equatable {
    case loading
    case empty
    case ready
    case locked
    case failed
}

enum SummaryGardenDotState: Equatable {
    case bloom
    case light
    case rest
    case unavailable
}

enum SummaryTileVisual: Equatable {
    case none
    case gardenDots([SummaryGardenDotState])
    case macroBars([Double?])
    case weightSparkline([Double])
    case cycleRing(Double)
}

struct SummaryWeeklyMacros: Equatable {
    let macroDayCount: Int
    let averageProteinGrams: Double
    let averageCarbsGrams: Double
    let averageFatGrams: Double
    let proteinGoalGrams: Int
    let carbsGoalGrams: Int
    let fatGoalGrams: Int

    func percentage(for kind: MacroKind) -> Int? {
        let average = average(for: kind)
        let goal = goal(for: kind)
        guard goal > 0, average.isFinite else { return nil }
        let percentage = average / Double(goal) * 100
        guard percentage.isFinite, percentage >= 0, percentage < Double(Int.max) else { return nil }
        return Int(percentage.rounded())
    }

    func gap(for kind: MacroKind) -> Int? {
        let average = average(for: kind)
        let goal = goal(for: kind)
        guard goal > 0, average.isFinite else { return nil }
        let difference = max(Double(goal) - average, 0).rounded()
        guard difference.isFinite, difference < Double(Int.max) else { return nil }
        return Int(difference)
    }

    var barWidths: [Double?] {
        MacroKind.allCases.map { kind in
            let average = average(for: kind)
            let goal = goal(for: kind)
            guard goal > 0, average.isFinite else { return nil }
            return min(max(average / Double(goal) * 100, 0), 100)
        }
    }

    private func average(for kind: MacroKind) -> Double {
        switch kind {
        case .protein: averageProteinGrams
        case .carbs: averageCarbsGrams
        case .fat: averageFatGrams
        }
    }

    private func goal(for kind: MacroKind) -> Int {
        switch kind {
        case .protein: proteinGoalGrams
        case .carbs: carbsGoalGrams
        case .fat: fatGoalGrams
        }
    }
}

struct SummaryTileModel: Identifiable, Equatable {
    let card: InsightsCardID
    let status: SummaryTileStatus
    let value: String
    let detail: String?
    let weightKilograms: Double?
    let visual: SummaryTileVisual

    var id: InsightsCardID { card }
    var label: String { card.title.uppercased() }

    func displayValue(
        hideWeightNumbers: Bool,
        unit: WeightDisplayUnit,
        locale: Locale
    ) -> String {
        guard card == .weight, let weightKilograms else { return value }
        guard !hideWeightNumbers else { return "•••" }
        return unit.formatted(kilograms: weightKilograms, locale: locale)
    }
}

struct SummaryWindowStatistics: Equatable {
    let historyDays: Int
    let availableDays: Int
    let tendedDays: Int
    let currentStreak: Int
    let longestStreak: Int
    let averageCalories: Int?
    let bloomingDays: Int
    let lastSevenBloomDays: Int
    let lastSevenDots: [SummaryGardenDotState]
    let weeklyMacros: SummaryWeeklyMacros?

    init(
        historyDays: Int,
        availableDays: Int,
        tendedDays: Int,
        currentStreak: Int,
        longestStreak: Int,
        averageCalories: Int?,
        bloomingDays: Int = 0,
        lastSevenBloomDays: Int = 0,
        lastSevenDots: [SummaryGardenDotState] = [],
        weeklyMacros: SummaryWeeklyMacros? = nil
    ) {
        self.historyDays = historyDays
        self.availableDays = availableDays
        self.tendedDays = tendedDays
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.averageCalories = averageCalories
        self.bloomingDays = max(bloomingDays, 0)
        self.lastSevenBloomDays = min(max(lastSevenBloomDays, 0), 7)
        self.lastSevenDots = lastSevenDots
        self.weeklyMacros = weeklyMacros
    }

    static func calculate(
        days: [DaySummary],
        historyDays: Int,
        now: Date,
        calendar: Calendar,
        goalProteinGrams: Int = 0,
        goalCarbsGrams: Int = 0,
        goalFatGrams: Int = 0,
        includeGardenDetails: Bool = true,
        includeWeeklyMacros: Bool = true
    ) -> SummaryWindowStatistics {
        let today = calendar.startOfDay(for: now)
        let available = days
            .filter { calendar.startOfDay(for: $0.date) <= today }
            .sorted { calendar.startOfDay(for: $0.date) < calendar.startOfDay(for: $1.date) }
        let windowDays = max(historyDays, 0)
        let window = GardenCardBuilder.windowedDays(available, days: windowDays)
        let statistics = SixtyDaysStatistics.calculate(window, calendar: calendar)
        let bloomingDays = Set(window
            .filter { $0.mealCount >= 2 }
            .map { calendar.startOfDay(for: $0.date) })
        let daysByDate = Dictionary(grouping: available) { calendar.startOfDay(for: $0.date) }
        let recentSevenDays: [DaySummary?] = (0..<7).map { offset in
            let date = calendar.date(byAdding: .day, value: offset - 6, to: today) ?? today
            return daysByDate[calendar.startOfDay(for: date)]?.last
        }
        let dotStates = recentSevenDays.map { day -> SummaryGardenDotState in
            guard let day else { return .unavailable }
            if day.mealCount >= 2 { return .bloom }
            return day.mealCount == 1 ? .light : .rest
        }
        let lastSevenBloomDays = dotStates.filter { $0 == .bloom }.count
        let tendedDates = Set(window.filter(\.isTended).map { calendar.startOfDay(for: $0.date) })

        let weeklyMacroDays = recentSevenDays.compactMap { $0 }.filter(MacrosCardBuilder.hasMacroValues)
        let weeklyMacros: SummaryWeeklyMacros?
        if includeWeeklyMacros, !weeklyMacroDays.isEmpty {
            weeklyMacros = SummaryWeeklyMacros(
                macroDayCount: weeklyMacroDays.count,
                averageProteinGrams: MacrosCardBuilder.averageGrams(.protein, over: weeklyMacroDays),
                averageCarbsGrams: MacrosCardBuilder.averageGrams(.carbs, over: weeklyMacroDays),
                averageFatGrams: MacrosCardBuilder.averageGrams(.fat, over: weeklyMacroDays),
                proteinGoalGrams: max(goalProteinGrams, 0),
                carbsGoalGrams: max(goalCarbsGrams, 0),
                fatGoalGrams: max(goalFatGrams, 0)
            )
        } else {
            weeklyMacros = nil
        }

        var currentStreak = 0
        var cursor: Date?
        if tendedDates.contains(today) {
            cursor = today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
                  tendedDates.contains(calendar.startOfDay(for: yesterday)) {
            cursor = calendar.startOfDay(for: yesterday)
        }

        while let date = cursor,
              currentStreak < window.count,
              tendedDates.contains(date) {
            currentStreak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { break }
            let normalizedPrevious = calendar.startOfDay(for: previous)
            guard normalizedPrevious < date else { break }
            cursor = normalizedPrevious
        }

        return SummaryWindowStatistics(
            historyDays: windowDays,
            availableDays: window.count,
            tendedDays: statistics.tendedDays,
            currentStreak: currentStreak,
            longestStreak: statistics.longestStreak,
            averageCalories: statistics.tendedDays > 0 ? statistics.averageCalories : nil,
            bloomingDays: bloomingDays.count,
            lastSevenBloomDays: lastSevenBloomDays,
            lastSevenDots: includeGardenDetails ? dotStates : [],
            weeklyMacros: weeklyMacros
        )
    }
}

enum SummaryGardenLinePriority: Equatable {
    case stage
    case currentStreak
    case longestStreak
    case loggedDays
    case noData
}

struct SummaryCardModel: Equatable {
    let kicker: String
    let headline: String
    let subtitle: String
    let tiles: [SummaryTileModel]
    let gentleTitle: String
    let gentleBody: String
    let gardenersLine: String
    let gardenersLinePriority: SummaryGardenLinePriority
    let lastUpdated: String
    let statistics: SummaryWindowStatistics
    let stage: LifeStage
    let isPro: Bool
}

enum SummaryComposer {
    static let tileCards: [InsightsCardID] = [.garden, .macros, .weight, .rhythm]

    static func compose(
        cardStates: [InsightsCardID: CardState<InsightsCardModel>],
        statistics: SummaryWindowStatistics,
        stage: LifeStage,
        isPro: Bool,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> SummaryCardModel {
        let weeklyMacros = readyWeeklyMacros(in: cardStates) ? statistics.weeklyMacros : nil
        let tiles = tileCards.map { card in
            tile(
                for: card,
                state: cardStates[card] ?? .loading,
                statistics: statistics,
                weeklyMacros: weeklyMacros
            )
        }
        let line = gardenersLine(statistics: statistics, stage: stage)
        let kicker = weekdayKicker(now: now, calendar: calendar, locale: locale, cardStates: cardStates)
        let bloomSentence = "\(statistics.lastSevenBloomDays) of your last 7 days came into bloom."
        let headline: String
        if let weeklyMacros,
           weeklyMacros.proteinGoalGrams > 0,
           weeklyMacros.percentage(for: .protein) != nil,
           let gap = weeklyMacros.gap(for: .protein) {
            headline = bloomSentence + " " + (gap > 0
                ? "Protein is the one thing worth a little love."
                : "Your protein is right where you wanted it.")
        } else {
            headline = bloomSentence
        }
        let gentle = gentleNote(weeklyMacros: weeklyMacros)
        let subtitle = isPro
            ? "Your full 60-day picture"
            : "Your recent \(statistics.historyDays)-day picture"

        return SummaryCardModel(
            kicker: kicker,
            headline: headline,
            subtitle: subtitle,
            tiles: tiles,
            gentleTitle: gentle.title,
            gentleBody: gentle.body,
            gardenersLine: line.message,
            gardenersLinePriority: line.priority,
            lastUpdated: lastUpdated(now: now, calendar: calendar, locale: locale),
            statistics: statistics,
            stage: stage,
            isPro: isPro
        )
    }

    private static func readyWeeklyMacros(
        in cardStates: [InsightsCardID: CardState<InsightsCardModel>]
    ) -> Bool {
        guard let state = cardStates[.macros], case .ready(.macros(_)) = state else { return false }
        return true
    }

    private static func weekdayKicker(
        now: Date,
        calendar: Calendar,
        locale: Locale,
        cardStates: [InsightsCardID: CardState<InsightsCardModel>]
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE"
        var parts = [formatter.string(from: now).uppercased(with: locale)]

        if let state = cardStates[.rhythm], case .ready(.rhythm(let rhythm)) = state,
           case .cycle(let cycle) = rhythm.content {
            parts.append("DAY \(cycle.dayOfCycle)")
            if let phase = cycle.phaseName { parts.append(phase.uppercased(with: locale)) }
        }
        return parts.joined(separator: " · ")
    }

    private static func gentleNote(weeklyMacros: SummaryWeeklyMacros?) -> (title: String, body: String) {
        guard let weeklyMacros else {
            return (
                "Your notes are taking shape",
                "A few more meal notes can help this picture settle. There is nothing to fix today."
            )
        }
        guard weeklyMacros.proteinGoalGrams > 0,
              let gap = weeklyMacros.gap(for: .protein),
              let protein = MacroAmountText.nonnegativeInteger(weeklyMacros.averageProteinGrams) else {
            return (
                "Nothing to fix today",
                "Your meal notes are here without a protein goal to compare. Keep listening to your appetite."
            )
        }
        guard gap > 0 else {
            return (
                "Nothing to fix today",
                "Your protein is right where you wanted it. Just keep listening to your appetite."
            )
        }
        let dayWord = weeklyMacros.macroDayCount == 1 ? "day" : "days"
        return (
            "Add a little protein",
            "Protein is averaging \(protein) g across \(weeklyMacros.macroDayCount) recent \(dayWord), about \(gap) g under your gentle goal."
        )
    }

    private static func tile(
        for card: InsightsCardID,
        state: CardState<InsightsCardModel>,
        statistics: SummaryWindowStatistics,
        weeklyMacros: SummaryWeeklyMacros?
    ) -> SummaryTileModel {
        switch state {
        case .loading:
            return SummaryTileModel(card: card, status: .loading, value: "Updating", detail: nil, weightKilograms: nil, visual: .none)
        case .empty(let reason):
            return SummaryTileModel(card: card, status: .empty, value: "Taking shape", detail: reason.title, weightKilograms: nil, visual: .none)
        case .locked:
            return SummaryTileModel(card: card, status: .locked, value: "Rafe Pro", detail: "Tap to explore", weightKilograms: nil, visual: .none)
        case .failed:
            return SummaryTileModel(card: card, status: .failed, value: "Unavailable", detail: "Try again in a moment", weightKilograms: nil, visual: .none)
        case .ready(let model):
            switch model {
            case .summary(let summary):
                return SummaryTileModel(
                    card: card,
                    status: .ready,
                    value: summary.subtitle,
                    detail: summary.headline,
                    weightKilograms: nil,
                    visual: .none
                )
            case .garden:
                return SummaryTileModel(
                    card: card,
                    status: .ready,
                    value: "\(statistics.lastSevenBloomDays)/7",
                    detail: "days in bloom",
                    weightKilograms: nil,
                    visual: .gardenDots(statistics.lastSevenDots)
                )
            case .macros:
                guard let weeklyMacros else {
                    return SummaryTileModel(
                        card: card,
                        status: .ready,
                        value: "Taking shape",
                        detail: "Recent meal notes are still forming",
                        weightKilograms: nil,
                        visual: .none
                    )
                }
                let value: String
                let detail: String
                if let percentage = weeklyMacros.percentage(for: .protein) {
                    value = "\(percentage)%"
                    detail = "of protein goal"
                } else if let protein = MacroAmountText.nonnegativeInteger(weeklyMacros.averageProteinGrams) {
                    value = "\(protein) g"
                    detail = "average protein"
                } else {
                    value = "Taking shape"
                    detail = "Recent meal notes are still forming"
                }
                return SummaryTileModel(
                    card: card,
                    status: .ready,
                    value: value,
                    detail: detail,
                    weightKilograms: nil,
                    visual: .macroBars(weeklyMacros.barWidths)
                )
            case .weight(let weight):
                let range = weight.range(.month)
                let latest = range.latestEntry
                return SummaryTileModel(
                    card: card,
                    status: .ready,
                    value: latest == nil ? "No recent check-in" : "Latest check-in",
                    detail: latest == nil ? nil : "a calm trend",
                    weightKilograms: latest?.kg,
                    visual: .weightSparkline(Array(range.chartEntries.suffix(7).map(\.kg)))
                )
            case .rhythm(let rhythm):
                return rhythmTile(rhythm)
            case .placeholder(let content):
                return SummaryTileModel(
                    card: card,
                    status: .ready,
                    value: content.subtitle,
                    detail: content.headline,
                    weightKilograms: nil,
                    visual: .none
                )
            }
        }
    }

    private static func rhythmTile(_ rhythm: RhythmCardModel) -> SummaryTileModel {
        let value: String
        let detail: String
        let visual: SummaryTileVisual
        switch rhythm.content {
        case .cycle(let cycle):
            value = "Day \(cycle.dayOfCycle)"
            detail = cycle.phaseName ?? "Cycle rhythm"
            let length = max(cycle.cycleLength, 1)
            visual = .cycleRing(min(max(Double(cycle.dayOfCycle) / Double(length), 0), 1))
        case .pregnancy(let pregnancy):
            value = "Week \(pregnancy.week)"
            detail = pregnancy.trimesterTitle
            visual = .none
        case .nursing(let nursing):
            value = nursing.ageWeeks == 1 ? "Baby · 1 week" : "Baby · \(nursing.ageWeeks) weeks"
            detail = "Nursing rhythm"
            visual = .none
        case .normal:
            value = "Weekday rhythm"
            detail = "Your meal notes"
            visual = .none
        }
        return SummaryTileModel(
            card: .rhythm,
            status: .ready,
            value: value,
            detail: detail,
            weightKilograms: nil,
            visual: visual
        )
    }

    private static func gardenersLine(
        statistics: SummaryWindowStatistics,
        stage: LifeStage
    ) -> (message: String, priority: SummaryGardenLinePriority) {
        switch stage {
        case .cycle:
            return ("Your cycle notes are one part of your wider picture.", .stage)
        case .pregnant:
            return ("Your pregnancy notes can follow the pace that feels right to you.", .stage)
        case .breastfeeding:
            return ("Your nursing notes can follow the pace that feels right to you.", .stage)
        case .normal:
            break
        }

        if statistics.currentStreak > 0 {
            let dayWord = statistics.currentStreak == 1 ? "day" : "days"
            return ("Your current stretch is \(statistics.currentStreak) logged \(dayWord).", .currentStreak)
        }
        if statistics.longestStreak > 0 {
            let dayWord = statistics.longestStreak == 1 ? "day" : "days"
            return ("Your longest stretch is \(statistics.longestStreak) logged \(dayWord).", .longestStreak)
        }
        if statistics.tendedDays > 0 {
            return ("Each logged day adds a note to your own picture.", .loggedDays)
        }
        return ("Your garden can begin with one note, whenever you choose.", .noData)
    }

    private static func lastUpdated(now: Date, calendar: Calendar, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return "Last updated \(formatter.string(from: now))"
    }
}
