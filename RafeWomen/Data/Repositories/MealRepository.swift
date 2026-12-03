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

    /// Meals saved as reusable templates. Existing saved-source rows are
    /// migrated once so earlier pantry contents remain available.
    func savedMeals() throws -> [Meal] {
        let migrationKey = "rafe.pantry.legacyTemplatesMigrated"
        if !UserDefaults.standard.bool(forKey: migrationKey) {
            let legacy = try modelContext.fetch(FetchDescriptor<Meal>())
                .filter { $0.source == .saved && !$0.isPantryTemplate }
            for meal in legacy { meal.isPantryTemplate = true }
            if !legacy.isEmpty { try modelContext.save() }
            UserDefaults.standard.set(true, forKey: migrationKey)
        }
        let descriptor = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { meal in meal.isPantryTemplate },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor).sorted {
            ($0.pantrySavedAt ?? $0.createdAt) > ($1.pantrySavedAt ?? $1.createdAt)
        }
    }

    /// Find the reusable pantry template that matches a reviewed meal.
    func savedMeal(matching draft: MealDraft) -> Meal? {
        let baseDraft = Self.baseServingDraft(draft)
        return (try? savedMeals())?.first(where: { Self.matches($0, baseDraft) })
    }

    func isSaved(_ draft: MealDraft) -> Bool {
        savedMeal(matching: draft) != nil
    }

    /// Store a reusable template without adding it to a logged day.
    @MainActor
    @discardableResult
    func saveToPantry(_ draft: MealDraft, countSlot: Bool = true) throws -> Meal {
        let baseDraft = Self.baseServingDraft(draft)
        if let existing = savedMeal(matching: baseDraft) { return existing }
        let template = Meal(
            createdAt: .distantPast,
            mealType: baseDraft.mealType,
            title: baseDraft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            calories: baseDraft.calories,
            proteinGrams: baseDraft.proteinGrams,
            carbohydrateGrams: baseDraft.carbohydrateGrams,
            fatGrams: baseDraft.fatGrams,
            fiberGrams: baseDraft.fiberGrams,
            source: .saved,
            analysisStatus: baseDraft.analysisStatus,
            userEditedAfterAnalysis: baseDraft.userEditedAfterAnalysis,
            notes: baseDraft.notes.isEmpty ? nil : baseDraft.notes,
            isPantryTemplate: true,
            pantrySlotCounted: countSlot,
            pantrySavedAt: .now,
            servingMultiplier: 1,
            breakdownData: MealBreakdownSnapshot.encoded(baseDraft.breakdownSnapshot)
        )
        return try add(template)
    }

    /// Releasing a pantry template removes only that local reusable copy.
    @discardableResult
    func releaseFromPantry(_ meal: Meal) throws -> Bool {
        let releasedCountedSlot = meal.pantrySlotCounted
        modelContext.delete(meal)
        try modelContext.save()
        NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
        return releasedCountedSlot
    }

    private static func baseServingDraft(_ draft: MealDraft) -> MealDraft {
        var result = draft
        let multiplier = draft.servingMultiplier.isFinite && draft.servingMultiplier > 0
            ? draft.servingMultiplier
            : 1
        result.calories = (draft.calories / multiplier).rounded()
        result.proteinGrams = (draft.proteinGrams / multiplier).rounded()
        result.carbohydrateGrams = (draft.carbohydrateGrams / multiplier).rounded()
        result.fatGrams = (draft.fatGrams / multiplier).rounded()
        result.fiberGrams = draft.fiberGrams.map { ($0 / multiplier).rounded() }
        result.servingMultiplier = 1
        return result
    }

    private static func matches(_ meal: Meal, _ draft: MealDraft) -> Bool {
        meal.isPantryTemplate
            && meal.title.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare(draft.title.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
            && meal.mealType == draft.mealType
            && abs(meal.calories - draft.calories) < 0.05
            && abs(meal.proteinGrams - draft.proteinGrams) < 0.05
            && abs(meal.carbohydrateGrams - draft.carbohydrateGrams) < 0.05
            && abs(meal.fatGrams - draft.fatGrams) < 0.05
    }

    // MARK: - Save / edit

    @MainActor
    @discardableResult
    func add(_ meal: Meal) throws -> Meal {
        if !meal.isPantryTemplate, LevelStore.shared.needsBackfill, let existingMeals = try? allMeals() {
            LevelStore.shared.backfillIfNeeded(meals: existingMeals)
        }
        modelContext.insert(meal)
        try modelContext.save()
        if !meal.isPantryTemplate {
            LevelStore.shared.recordMeal(id: meal.id.uuidString, day: meal.createdAt)
        }
        NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
        return meal
    }

    /// Persists edits to an existing meal.
    func update(_ meal: Meal) throws {
        try modelContext.save()
        NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
    }

    // MARK: - Delete

    func delete(_ meal: Meal) throws {
        modelContext.delete(meal)
        try modelContext.save()
        NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
    }

    func deleteAllMeals() throws {
        try modelContext.delete(model: Meal.self)
        try modelContext.save()
        NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
    }
}
