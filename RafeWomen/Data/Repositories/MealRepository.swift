//
//  MealRepository.swift
//  RafeWomen
//
//  Repository layer around SwiftData for meals. Views never touch the
//  model context directly; they go through repositories so the
//  persistence choice can change without UI changes.
//

import Foundation
import SwiftData

struct MealRepository {

    let modelContext: ModelContext

    // MARK: - Fetch

    /// All meals logged on the given calendar day, newest first.
    func meals(on date: Date, calendar: Calendar = .current) throws -> [Meal] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
            return []
        }
        let descriptor = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { meal in
                meal.createdAt >= start && meal.createdAt < end
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    /// Every stored meal, newest first.
    func allMeals() throws -> [Meal] {
        try modelContext.fetch(
            FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        )
    }

    /// Meals saved as reusable templates (the "Saved Meals" input).
    func savedMeals() throws -> [Meal] {
        let source = MealSource.saved.rawValue
        let descriptor = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { meal in
                meal.sourceRaw == source
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    // MARK: - Save / edit

    @discardableResult
    func add(_ meal: Meal) throws -> Meal {
        modelContext.insert(meal)
        try modelContext.save()
        return meal
    }

    /// Persists edits to an existing meal.
    func update(_ meal: Meal) throws {
        try modelContext.save()
    }

    // MARK: - Delete

    func delete(_ meal: Meal) throws {
        modelContext.delete(meal)
        try modelContext.save()
    }

    func deleteAllMeals() throws {
        try modelContext.delete(model: Meal.self)
        try modelContext.save()
    }
}
