//
//  YouMealSummary.swift
//  RafeWomen
//
//  The few numbers You shows about the journal (meals, first meal, the days
//  she logged), counted on a background context. The math matches
//  MealDayStats with pantry templates included, as You always counted.
//

import Foundation
import SwiftData

struct YouMealSummary: Equatable, Codable {
    var mealsCount = 0
    var firstMealDate: Date?
    var loggedDayDates: [Date] = []

    private static let cacheKey = "rafe.you.mealSummary"

    /// The last numbers counted, so You opens with them instead of zeros
    /// while the fresh count runs.
    static var cached: YouMealSummary {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let summary = try? JSONDecoder().decode(YouMealSummary.self, from: data) else {
            return YouMealSummary()
        }
        return summary
    }

    func saveAsCache() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.cacheKey)
    }

    static func load(container: ModelContainer) async -> YouMealSummary {
        await Task.detached(priority: .userInitiated) {
            YouMealSummary.build(context: ModelContext(container))
        }.value
    }

    static func build(context: ModelContext, calendar: Calendar = .current) -> YouMealSummary {
        let meals = (try? context.fetch(FetchDescriptor<Meal>())) ?? []
        var days: Set<Date> = []
        var first: Date?
        for meal in meals {
            let created = meal.createdAt
            days.insert(calendar.startOfDay(for: created))
            if first == nil || created < first! { first = created }
        }
        return YouMealSummary(
            mealsCount: meals.count,
            firstMealDate: first,
            loggedDayDates: days.sorted()
        )
    }
}
