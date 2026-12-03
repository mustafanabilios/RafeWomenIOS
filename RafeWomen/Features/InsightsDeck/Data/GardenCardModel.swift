//
//  GardenCardModel.swift
//  RafeWomen
//
//  The Garden card's real numbers, built from one SixtyDaysSnapshot.
//  Pure: the builder takes a snapshot, a window, the date and a
//  calendar, and nothing else.
//

import SwiftUI

struct GardenDay: Identifiable, Equatable {
    let summary: DaySummary
    let flowerColor: Color
    let flowerSize: CGFloat
    let isOverGoal: Bool

    init(summary: DaySummary, goalKcal: Int = 0) {
        self.summary = summary
        let protein = summary.proteinGrams
        let carbs = summary.carbohydrateGrams
        let fat = summary.fatGrams
        if protein + carbs + fat > 0 {
            if protein >= carbs && protein >= fat {
                flowerColor = InsightsDeckPalette.highlight
            } else if carbs >= fat {
                flowerColor = InsightsDeckPalette.summaryButter
            } else {
                flowerColor = InsightsDeckPalette.macrosPeriwinkle
            }
        } else {
            flowerColor = InsightsDeckPalette.gardenStem
        }
        isOverGoal = goalKcal > 0 && Double(summary.calories) > Double(goalKcal) * 1.08

        if summary.mealCount >= 2 {
            let ratio = goalKcal > 0 ? Double(summary.calories) / Double(goalKcal) : 0.4
            let scale = min(max((ratio - 0.4) / 0.8, 0), 1)
            flowerSize = CGFloat(18 + 12 * scale)
        } else {
            flowerSize = summary.mealCount == 1 ? 17 : 11
        }
    }

    var id: Date { summary.date }
    var date: Date { summary.date }
    var tended: Bool { summary.isTended }
}

enum GardenGridCell: Equatable {
    case spacer
    case locked(Date)
    case day(index: Int, GardenDay)
}

struct GardenCardModel: Equatable {
    /// The days in the window she can see, oldest first.
    let days: [GardenDay]
    /// The aligned 60-day calendar; dates outside the visible window carry no meal data.
    let gridCells: [GardenGridCell]
    let weekdayLabels: [String]
    let summaries: [DaySummary]
    let tendedFlowers: [Color]
    let statistics: SixtyDaysStatistics
    let currentStage: LifeStage
    let goalKcal: Int
    let goalProtein: Int
    let goalCarbs: Int
    let goalFat: Int
    let hasEverLoggedMeal: Bool
    let selectedDayIndex: Int
    let bloomingDays: Int
    let lightDays: Int
    let restingDays: Int
    let longestBloomStreak: Int

    var dayCount: Int { days.count }
    var tendedDays: Int { statistics.tendedDays }
    var longestStreak: Int { statistics.longestStreak }
    var averageKcal: Int { statistics.averageCalories }

    /// One flower per tended day, capped (the card face is small).
    var flowerCount: Int {
        min(max(tendedDays, GardenCardBuilder.minimumTendedDays), GardenCardBuilder.maximumFlowers)
    }

    var selectedDay: GardenDay? {
        days.indices.contains(selectedDayIndex) ? days[selectedDayIndex] : days.last
    }

    /// Facts from her own logs only.
    var headline: String {
        "You tended \(tendedDays) of \(dayCount) days."
    }

    /// What the reused day card needs to draw goals and stage.
    var snapshot: SixtyDaysSnapshot {
        SixtyDaysSnapshot(
            days: summaries,
            currentStage: currentStage,
            goalKcal: goalKcal,
            goalProtein: goalProtein,
            goalCarbs: goalCarbs,
            goalFat: goalFat,
            statistics: statistics,
            hasEverLoggedMeal: hasEverLoggedMeal
        )
    }
}

enum GardenCardBuilder {

    /// Below this many tended days the card shows its empty state rather
    /// than zeros.
    static let minimumTendedDays = 3
    static let maximumFlowers = 14

    /// - Parameters:
    ///   - snapshot: the sixty days the provider loaded.
    ///   - windowDays: how much of it she may see. The store passes
    ///     `InsightsDeckAccess.historyWindowDays(isPro:)`.
    ///   - now: the anchor for the initial selection; never read from
    ///     inside, and never `Date()` here (RULES A2).
    static func build(
        snapshot: SixtyDaysSnapshot,
        windowDays: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> CardState<GardenCardModel> {
        let today = calendar.startOfDay(for: now)
        let allDays = snapshot.days
            .filter { calendar.startOfDay(for: $0.date) <= today }
            .sorted { calendar.startOfDay(for: $0.date) < calendar.startOfDay(for: $1.date) }
        let window = windowedDays(allDays, days: windowDays)
        let statistics = SixtyDaysStatistics.calculate(window, calendar: calendar)

        guard statistics.tendedDays >= minimumTendedDays else {
            return .empty(EmptyReason(
                title: "Your garden is just beginning",
                message: "Three tended days fill this card.",
                nextStep: "Log a few meals and your garden starts here."
            ))
        }

        let gardenDays = window.map { GardenDay(summary: $0, goalKcal: snapshot.goalKcal) }
        let summaries = gardenDays.map(\.summary)
        let tendedFlowers = gardenDays
            .filter(\.tended)
            .suffix(maximumFlowers)
            .map(\.flowerColor)
        let visibleIndicesByDate = Dictionary(grouping: gardenDays.enumerated()) {
            calendar.startOfDay(for: $0.element.date)
        }
        var gridCells = Array(repeating: GardenGridCell.spacer, count: leadingOffset(for: allDays, calendar: calendar))
        for day in allDays {
            let date = calendar.startOfDay(for: day.date)
            if let index = visibleIndicesByDate[date]?.last?.offset {
                gridCells.append(.day(index: index, gardenDays[index]))
            } else {
                gridCells.append(.locked(date))
            }
        }
        let bloomDays = window.filter { $0.mealCount >= 2 }
        let lightDays = window.filter { $0.mealCount == 1 }
        let restDays = window.filter { $0.mealCount == 0 }

        return .ready(GardenCardModel(
            days: gardenDays,
            gridCells: gridCells,
            weekdayLabels: weekdayLabels(calendar: calendar),
            summaries: summaries,
            tendedFlowers: tendedFlowers,
            statistics: statistics,
            currentStage: snapshot.currentStage,
            goalKcal: snapshot.goalKcal,
            goalProtein: snapshot.goalProtein,
            goalCarbs: snapshot.goalCarbs,
            goalFat: snapshot.goalFat,
            hasEverLoggedMeal: snapshot.hasEverLoggedMeal,
            selectedDayIndex: selectedIndex(in: window, now: now, calendar: calendar),
            bloomingDays: bloomDays.count,
            lightDays: lightDays.count,
            restingDays: restDays.count,
            longestBloomStreak: longestBloomStreak(window, calendar: calendar)
        ))
    }

    /// The newest `days` entries, or everything when the window is wider.
    static func windowedDays(_ days: [DaySummary], days windowDays: Int) -> [DaySummary] {
        guard windowDays > 0 else { return [] }
        guard days.count > windowDays else { return days }
        return Array(days.suffix(windowDays))
    }

    private static func leadingOffset(for days: [DaySummary], calendar: Calendar) -> Int {
        guard let first = days.first else { return 0 }
        let weekday = calendar.component(.weekday, from: first.date)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    private static func weekdayLabels(calendar: Calendar) -> [String] {
        // Short names ("Sat", "Sun") rather than single letters: S/S and T/T on a
        // seven-column calendar cannot be told apart.
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let labels = symbols.isEmpty ? calendar.shortWeekdaySymbols : symbols
        guard !labels.isEmpty else { return [] }
        let firstWeekday = min(max(calendar.firstWeekday, 1), labels.count)
        return (0..<7).map { offset in
            labels[(firstWeekday - 1 + offset) % labels.count]
        }
    }

    private static func longestBloomStreak(_ days: [DaySummary], calendar: Calendar) -> Int {
        var longest = 0
        var current = 0
        var previousDate: Date?
        for day in days {
            let date = calendar.startOfDay(for: day.date)
            if let previousDate,
               calendar.dateComponents([.day], from: previousDate, to: date).day != 1 {
                current = 0
            }
            current = day.mealCount >= 2 ? current + 1 : 0
            longest = max(longest, current)
            previousDate = date
        }
        return longest
    }

    private static func selectedIndex(in days: [DaySummary], now: Date, calendar: Calendar) -> Int {
        let today = calendar.startOfDay(for: now)
        let index = days.lastIndex { calendar.startOfDay(for: $0.date) <= today }
        return index ?? max(days.count - 1, 0)
    }
}
