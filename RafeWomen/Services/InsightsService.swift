//
//  InsightsService.swift
//  RafeWomen
//
//  Generates the weekly Insights summary entirely on-device from the
//  local meal log. No network calls, no analytics: every number and
//  every sentence below is computed from data the user created.
//

import Foundation

// MARK: - Summary model

struct InsightsSummary: Equatable {

    struct DayIntake: Identifiable, Equatable {
        var id: Date { date }
        var date: Date
        var calories: Double
        var proteinGrams: Double
        var carbohydrateGrams: Double
        var fatGrams: Double
        var mealCount: Int
        var isToday: Bool
    }

    struct MacroComparison: Identifiable, Equatable {
        var id: String { name }
        var name: String
        var iconName: String
        var weeklyAverageGrams: Double
        var targetGrams: Double?
    }

    struct MealTypeShare: Identifiable, Equatable {
        var id: String { type.rawValue }
        var type: MealType
        var calories: Double
        var share: Double
        var mealCount: Int
    }

    struct BalanceSummary: Equatable {
        var proteinShare: Double
        var carbohydrateShare: Double
        var fatShare: Double
        var message: String
    }

    /// Seven buckets, oldest first, ending today.
    var days: [DayIntake]
    var daysLogged: Int
    var weeklyAverageCalories: Double
    var macroComparisons: [MacroComparison]
    var mealTypeShares: [MealTypeShare]
    var balance: BalanceSummary?
    var insights: [Insight]
}

// MARK: - Generator

enum InsightsGenerator {

    static func summary(
        meals: [Meal],
        target: DailyTarget?,
        profile: WomanProfileSnapshot?,
        calendar: Calendar = .current,
        now: Date = .now
    ) -> InsightsSummary {
        let todayStart = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart

        // Saved Meals are reusable templates, not logged meals; they
        // never enter the statistics.
        let loggedMeals = meals.filter { $0.source != .saved && $0.createdAt >= weekStart }

        // MARK: Daily buckets

        var days: [InsightsSummary.DayIntake] = []
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { continue }
            let dayMeals = loggedMeals.filter { calendar.isDate($0.createdAt, inSameDayAs: day) }
            days.append(
                InsightsSummary.DayIntake(
                    date: day,
                    calories: dayMeals.reduce(0) { $0 + $1.calories },
                    proteinGrams: dayMeals.reduce(0) { $0 + $1.proteinGrams },
                    carbohydrateGrams: dayMeals.reduce(0) { $0 + $1.carbohydrateGrams },
                    fatGrams: dayMeals.reduce(0) { $0 + $1.fatGrams },
                    mealCount: dayMeals.count,
                    isToday: calendar.isDate(day, inSameDayAs: now)
                )
            )
        }

        let daysLogged = days.filter { $0.mealCount > 0 }.count
        let totalCalories = loggedMeals.reduce(0) { $0 + $1.calories }
        let weeklyAverageCalories = daysLogged > 0 ? totalCalories / Double(daysLogged) : 0

        func weeklyAverage(_ total: Double) -> Double {
            daysLogged > 0 ? total / Double(daysLogged) : 0
        }

        // MARK: Macro comparison

        let totalProtein = loggedMeals.reduce(0) { $0 + $1.proteinGrams }
        let totalCarbohydrate = loggedMeals.reduce(0) { $0 + $1.carbohydrateGrams }
        let totalFat = loggedMeals.reduce(0) { $0 + $1.fatGrams }

        let macroComparisons: [InsightsSummary.MacroComparison] = [
            .init(
                name: "Protein",
                iconName: "fork.knife",
                weeklyAverageGrams: weeklyAverage(totalProtein),
                targetGrams: target.map(\.proteinTargetGrams)
            ),
            .init(
                name: "Carbohydrates",
                iconName: "leaf",
                weeklyAverageGrams: weeklyAverage(totalCarbohydrate),
                targetGrams: target.map(\.carbohydrateTargetGrams)
            ),
            .init(
                name: "Fat",
                iconName: "drop",
                weeklyAverageGrams: weeklyAverage(totalFat),
                targetGrams: target.map(\.fatTargetGrams)
            )
        ]

        // MARK: Meal-type breakdown

        let mealTypeShares: [InsightsSummary.MealTypeShare] = MealType.allCases
            .compactMap { type -> InsightsSummary.MealTypeShare? in
                let typeMeals = loggedMeals.filter { $0.mealType == type }
                guard !typeMeals.isEmpty, totalCalories > 0 else { return nil }
                let typeCalories = typeMeals.reduce(0) { $0 + $1.calories }
                return .init(
                    type: type,
                    calories: typeCalories,
                    share: typeCalories / max(totalCalories, 1),
                    mealCount: typeMeals.count
                )
            }
            .sorted { $0.share > $1.share }

        // MARK: Balance summary

        var balance: InsightsSummary.BalanceSummary?
        if totalCalories > 0 {
            let proteinShare = (totalProtein * 4) / totalCalories
            let carbohydrateShare = (totalCarbohydrate * 4) / totalCalories
            let fatShare = (totalFat * 9) / totalCalories
            balance = .init(
                proteinShare: proteinShare,
                carbohydrateShare: carbohydrateShare,
                fatShare: fatShare,
                message: balanceMessage(
                    proteinShare: proteinShare,
                    carbohydrateShare: carbohydrateShare,
                    fatShare: fatShare
                )
            )
        }

        // MARK: Insights

        var insights: [Insight] = []
        if let profile {
            insights.append(stageInsight(for: profile, now: now))
        }

        if daysLogged >= 3 {
            if let target, target.estimatedCalories > 0 {
                let percent = Int((weeklyAverageCalories / target.estimatedCalories * 100).rounded())
                insights.append(
                    Insight(
                        category: .pattern,
                        title: "A steady average",
                        message: "You averaged \(calories(weeklyAverageCalories)) kcal/day across \(daysLogged) logged days — about \(percent)% of your \(calories(target.estimatedCalories)) kcal target. Steady beats perfect."
                    )
                )
            } else {
                insights.append(
                    Insight(
                        category: .pattern,
                        title: "A steady average",
                        message: "You averaged \(calories(weeklyAverageCalories)) kcal/day across \(daysLogged) logged days."
                    )
                )
            }
        }

        if mealTypeShares.count > 1, let biggest = mealTypeShares.first {
            insights.append(
                Insight(
                    category: .pattern,
                    title: "\(biggest.type.title) carries the week",
                    message: "About \(percent(biggest.share)) of your energy came from \(biggest.type.title.lowercased()) this week."
                )
            )
        }

        if daysLogged >= 2, let peak = days.filter({ $0.mealCount > 0 }).max(by: { $0.calories < $1.calories }) {
            insights.append(
                Insight(
                    category: .pattern,
                    title: "Your fullest day",
                    message: "\(peak.date.formatted(.dateTime.weekday(.wide).month().day())) reached \(calories(peak.calories)) kcal — the highest of the week."
                )
            )
        }

        if daysLogged < 3 {
            insights.append(
                Insight(
                    category: .encouragement,
                    title: "Early days",
                    message: "Log a few more meals and gentle weekly patterns will appear here. Every entry helps."
                )
            )
        }

        return InsightsSummary(
            days: days,
            daysLogged: daysLogged,
            weeklyAverageCalories: weeklyAverageCalories,
            macroComparisons: macroComparisons,
            mealTypeShares: mealTypeShares,
            balance: balance,
            insights: insights
        )
    }

    // MARK: Stage-aware insights

    /// Educational, stage-specific nutrition notes. Always framed as
    /// general patterns, never as medical guidance.
    private static func stageInsight(for profile: WomanProfileSnapshot, now: Date) -> Insight {
        switch profile.activeLifeStage {
        case .normal:
            return Insight(
                category: .stage,
                title: "Everyday balance",
                message: "Most weeks, consistency beats perfection. These patterns come only from your own log — use them as a gentle mirror, not a score."
            )
        case .cycle:
            if let start = profile.lastPeriodStartDate, let length = profile.cycleLengthDays, length > 0 {
                let day = cycleDay(from: start, length: length, now: now)
                return cyclePhaseInsight(day: day)
            }
            return Insight(
                category: .stage,
                title: "Cycle context",
                message: "Add your last period start in Profile and Rafe can connect appetite and energy patterns to your cycle."
            )
        case .pregnant:
            let week = profile.pregnancyWeek ?? 1
            return pregnancyInsight(week: week)
        case .breastfeeding:
            return breastfeedingInsight(mode: profile.breastfeedingMode ?? .combination)
        }
    }

    private static func cyclePhaseInsight(day: Int) -> Insight {
        let title = "Cycle day \(day) · \(cyclePhase(day: day)) phase"
        let message: String
        switch cyclePhase(day: day) {
        case "menstrual":
            message = "Iron-rich meals help many women during this phase, and appetite often dips. Light, warm, regular meals usually sit best."
        case "follicular":
            message = "Energy tends to rise as estrogen climbs. A good window for steady, unhurried meals rather than restriction."
        case "ovulatory":
            message = "Around ovulation, appetite is often lightest while energy peaks. Eat to match the day, not a fixed script."
        default:
            message = "In the luteal phase, appetite and cravings commonly climb before a period. A bigger evening snack some days is normal — not a failure."
        }
        return Insight(category: .stage, title: title, message: message)
    }

    private static func pregnancyInsight(week: Int) -> Insight {
        let title = "Pregnancy · week \(week)"
        let message: String
        if week < 14 {
            message = "In the first trimester no extra energy is usually needed — your target reflects that. Frequent small meals often sit best this stage."
        } else if week < 28 {
            message = "In the second trimester your target already includes a conservative pregnancy addition. Iron, calcium and folate matter most now."
        } else {
            message = "In the third trimester your target includes a gentle addition for your baby's growth. Smaller, more frequent meals can ease fullness."
        }
        return Insight(category: .stage, title: title, message: message)
    }

    private static func breastfeedingInsight(mode: BreastfeedingMode) -> Insight {
        let title = "Breastfeeding · \(mode.title.lowercased())"
        let message: String
        switch mode {
        case .exclusive:
            message = "Feeding your baby takes real energy. Your target already includes conservative extra nourishment — keep water and easy snacks within reach."
        case .combination:
            message = "Combination feeding adds gentle extra needs, and your target includes them conservatively. Steady protein supports your recovery."
        case .supplementing:
            message = "With mostly formula or expressed milk, extra needs are smaller but still real. Your target keeps a gentle addition in place."
        }
        return Insight(category: .stage, title: title, message: message)
    }

    // MARK: Balance copy

    private static func balanceMessage(
        proteinShare: Double,
        carbohydrateShare: Double,
        fatShare: Double
    ) -> String {
        let tolerance = 0.05
        if abs(proteinShare - 0.25) <= tolerance,
           abs(carbohydrateShare - 0.45) <= tolerance,
           abs(fatShare - 0.30) <= tolerance {
            return "This week sat close to the balanced 25 / 45 / 30 energy split. A steady, gentle rhythm."
        }

        let shares: [(name: String, actual: Double, ideal: Double)] = [
            ("protein", proteinShare, 0.25),
            ("carbohydrate", carbohydrateShare, 0.45),
            ("fat", fatShare, 0.30)
        ]
        let leader = shares.max { ($0.actual - $0.ideal) < ($1.actual - $1.ideal) } ?? shares[0]
        return "\(leader.name.capitalized) led your energy this week (\(percent(leader.actual)) versus a balanced \(percent(leader.ideal))). Small shifts are normal — no judgment."
    }

    // MARK: Cycle helpers

    private static func cycleDay(from start: Date, length: Int, now: Date) -> Int {
        let days = Calendar.current.dateComponents([.day], from: start, to: now).day ?? 0
        return ((days % length) + length) % length + 1
    }

    private static func cyclePhase(day: Int) -> String {
        switch day {
        case ...5: return "menstrual"
        case 6...13: return "follicular"
        case 14...16: return "ovulatory"
        default: return "luteal"
        }
    }

    // MARK: Formatting helpers

    private static func calories(_ value: Double) -> String {
        Int(value.rounded()).formatted()
    }

    private static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}
