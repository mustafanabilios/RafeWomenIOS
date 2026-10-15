//
//  HomePresentationModel.swift
//  RafeWomen
//
//  Pure presentation values for the redesigned Home screen. Everything
//  here is derived from existing domain data with no side effects: no
//  persistence, no networking, no notifications. Views only format and
//  display what these functions return.
//

import Foundation
import SwiftUI

/// Consumed calories and macros for one calendar day.
struct HomeDayTotals: Equatable {
    var calories: Double = 0
    var proteinGrams: Double = 0
    var carbohydrateGrams: Double = 0
    var fatGrams: Double = 0
}

/// One macro column of the summary card.
struct HomeMacroReadout: Equatable, Identifiable {
    let id: String
    let title: String
    let iconName: String
    let consumedGrams: Int
    let targetGrams: Int

    /// Bar progress, capped at full — over-target macros never alarm.
    var fraction: Double {
        guard targetGrams > 0 else { return 0 }
        return min(Double(consumedGrams) / Double(targetGrams), 1)
    }
}

/// One meal-type row of the meals list.
struct HomeMealRowModel: Identifiable {
    let id: String
    let type: MealType
    /// Display name; the snack slot reads plural on Home.
    let title: String
    let iconName: String
    /// Logged calories for the whole slot, 0 when empty.
    let kcal: Int
    let isEmpty: Bool
    /// True only on Today, for the slot matching the current time.
    let isCurrentMeal: Bool
    let summary: String
    /// Logged meals in the slot, newest first; empty when the slot is empty.
    let meals: [Meal]
}

/// The life-stage pill under the greeting.
struct HomeStagePillModel: Equatable {
    var text: String
    var iconName: String
    /// True when the cycle day cannot be computed from stored data.
    var isCycleDayUnknown = false
}

enum HomePresenter {

    // MARK: - Dates

    /// The calendar day for a switcher offset (0 = today).
    static func date(forDayOffset offset: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: .now))
            ?? calendar.startOfDay(for: .now)
    }

    /// Meals logged on the given calendar day, newest first.
    static func meals(on date: Date, from allMeals: [Meal], calendar: Calendar = .current) -> [Meal] {
        allMeals
            .filter { calendar.isDate($0.createdAt, inSameDayAs: date) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - Totals

    static func totals(for meals: [Meal]) -> HomeDayTotals {
        meals.reduce(HomeDayTotals()) { totals, meal in
            HomeDayTotals(
                calories: totals.calories + meal.calories,
                proteinGrams: totals.proteinGrams + meal.proteinGrams,
                carbohydrateGrams: totals.carbohydrateGrams + meal.carbohydrateGrams,
                fatGrams: totals.fatGrams + meal.fatGrams
            )
        }
    }

    /// Logged share of the target in whole percent; the ring itself is
    /// capped at full but the shown percentage stays truthful.
    static func percentLogged(_ totals: HomeDayTotals, target: DailyTarget?) -> Int {
        guard let target, target.estimatedCalories > 0 else { return 0 }
        return Int((totals.calories / target.estimatedCalories * 100).rounded())
    }

    /// Positive when calories remain, negative when over target.
    static func remainingCalories(_ totals: HomeDayTotals, target: DailyTarget?) -> Double {
        (target?.estimatedCalories ?? 0) - totals.calories
    }

    static func macroReadouts(_ totals: HomeDayTotals, target: DailyTarget?) -> [HomeMacroReadout] {
        [
            HomeMacroReadout(
                id: "protein",
                title: "Protein",
                iconName: "fork.knife",
                consumedGrams: Int(totals.proteinGrams.rounded()),
                targetGrams: Int((target?.proteinTargetGrams ?? 0).rounded())
            ),
            HomeMacroReadout(
                id: "carbs",
                title: "Carbs",
                iconName: "leaf",
                consumedGrams: Int(totals.carbohydrateGrams.rounded()),
                targetGrams: Int((target?.carbohydrateTargetGrams ?? 0).rounded())
            ),
            HomeMacroReadout(
                id: "fat",
                title: "Fat",
                iconName: "drop",
                consumedGrams: Int(totals.fatGrams.rounded()),
                targetGrams: Int((target?.fatTargetGrams ?? 0).rounded())
            )
        ]
    }

    // MARK: - Current meal

    /// The slot matching the current time of day: breakfast 05:00-10:59,
    /// lunch 11:00-15:59, dinner 16:00-21:59, otherwise snacks.
    static func currentMealType(at date: Date = .now, calendar: Calendar = .current) -> MealType {
        switch calendar.component(.hour, from: date) {
        case 5...10: return .breakfast
        case 11...15: return .lunch
        case 16...21: return .dinner
        default: return .snack
        }
    }

    // MARK: - Meal rows

    /// One row per meal type, in breakfast-lunch-dinner-snacks order,
    /// including the empty slots.
    static func rows(
        for meals: [Meal],
        isToday: Bool,
        currentMealType: MealType
    ) -> [HomeMealRowModel] {
        MealType.allCases.map { type in
            let group = meals
                .filter { $0.mealType == type }
                .sorted { $0.createdAt > $1.createdAt }
            let isCurrentMeal = isToday && type == currentMealType

            let summary: String
            if group.isEmpty {
                summary = isCurrentMeal
                    ? "Describe your \(type.title.lowercased()) with the + button"
                    : "Nothing logged yet"
            } else {
                summary = group
                    .map(\.title)
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
            }

            return HomeMealRowModel(
                id: type.rawValue,
                type: type,
                title: type == .snack ? "Snacks" : type.title,
                iconName: type.iconName,
                kcal: Int(group.reduce(0) { $0 + $1.calories }.rounded()),
                isEmpty: group.isEmpty,
                isCurrentMeal: isCurrentMeal,
                summary: summary,
                meals: group
            )
        }
    }

    // MARK: - Life-stage pill

    /// "<life stage> · <goal>" with the stage's own details. Cycle days
    /// are computed for the displayed day and only when the stored data
    /// allows it — a missing last-period date is never invented. The
    /// normal stage keeps its previous pill exactly.
    static func stagePill(
        for profile: WomanProfile?,
        on date: Date,
        pregnancyWeek: Int? = nil,
        nursingWeeks: Int? = nil,
        cycleDayOverride: Int? = nil,
        calendar: Calendar = .current
    ) -> HomeStagePillModel {
        let stage = profile?.activeLifeStage ?? .normal
        let goal = profile?.nutritionGoal.title ?? NutritionGoal.maintainHealth.title

        switch stage {
        case .normal:
            return HomeStagePillModel(text: "\(stage.title) · \(goal)", iconName: stage.iconName)
        case .cycle:
            // A live override comes from the card's own period logs, so
            // the pill matches the cycle card right after a log or an
            // edit from the card menu.
            if let cycleDayOverride {
                return HomeStagePillModel(
                    text: "Cycle day \(cycleDayOverride) · \(goal)",
                    iconName: "arrow.2.circlepath"
                )
            }
            if let start = profile?.lastPeriodStartDate,
               let length = profile?.cycleLengthDays, length > 0 {
                let day = cycleDay(from: start, on: date, length: length, calendar: calendar)
                return HomeStagePillModel(
                    text: "Cycle day \(day) · \(goal)",
                    iconName: "arrow.2.circlepath"
                )
            }
            return HomeStagePillModel(
                text: "Cycle · \(goal)",
                iconName: "arrow.2.circlepath",
                isCycleDayUnknown: true
            )
        case .pregnant:
            // The pill always shows the real current week, never a
            // slider preview or a week the user typed in earlier.
            let week = pregnancyWeek ?? profile?.pregnancyWeek ?? 1
            return HomeStagePillModel(
                text: "Pregnancy · Week \(week)",
                iconName: "heart"
            )
        case .breastfeeding:
            return HomeStagePillModel(
                text: "Nursing · \(nursingWeeks ?? 0) weeks",
                iconName: "leaf"
            )
        }
    }

    /// Repeating 1-based cycle day for the given day.
    static func cycleDay(
        from start: Date,
        on date: Date,
        length: Int,
        calendar: Calendar = .current
    ) -> Int {
        let days = calendar.dateComponents([.day], from: start, to: date).day ?? 0
        return ((days % length) + length) % length + 1
    }
}
