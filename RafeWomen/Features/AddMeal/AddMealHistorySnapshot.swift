//
//  AddMealHistorySnapshot.swift
//  RafeWomen
//
//  Everything Add meal needs from the journal, read once on a background
//  context when the sheet opens (and again when meals change): the quick
//  suggestions and recents for every meal slot, and the saved meals with
//  their search keys ready. Typing then only looks things up; it never
//  walks the whole journal on the main thread.
//

import Foundation
import SwiftData

struct AddMealHistorySnapshot {
    struct PantryItem {
        let id: UUID
        let name: String
        /// `RootNorm.key` of the name, worked out once.
        let key: String
        let sub: String
    }

    var suggestions: [MealType: [String]] = [:]
    var recents: [MealType: [AddMealPresentationModel.HistoryEntry]] = [:]
    /// Newest saved first.
    var pantry: [PantryItem] = []

    /// Recent meals are plenty for suggestions (a 60-day window) and recents
    /// (five a slot).
    static let historyLimit = 600

    static func load(container: ModelContainer) async -> AddMealHistorySnapshot {
        await Task.detached(priority: .userInitiated) {
            AddMealHistorySnapshot.build(context: ModelContext(container))
        }.value
    }

    static func build(context: ModelContext, now: Date = .now) -> AddMealHistorySnapshot {
        var recentDescriptor = FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        recentDescriptor.fetchLimit = historyLimit
        let meals = (try? context.fetch(recentDescriptor)) ?? []
        let history = meals.map {
            AddMealPresentationModel.HistoryEntry(title: $0.title, mealType: $0.mealType, date: $0.createdAt)
        }

        var snapshot = AddMealHistorySnapshot()
        for type in MealType.allCases {
            snapshot.suggestions[type] = AddMealPresentationModel.suggestions(for: type, history: history, now: now)
            snapshot.recents[type] = AddMealPresentationModel.recents(for: type, history: history)
        }

        let pantryDescriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { $0.isPantryTemplate == true })
        let saved = (try? context.fetch(pantryDescriptor)) ?? []
        snapshot.pantry = saved
            .sorted { ($0.pantrySavedAt ?? $0.createdAt) > ($1.pantrySavedAt ?? $1.createdAt) }
            .map {
                PantryItem(
                    id: $0.id,
                    name: $0.title,
                    key: RootNorm.key($0.title),
                    sub: "\(Int($0.calories.rounded())) kcal"
                )
            }
        return snapshot
    }
}
