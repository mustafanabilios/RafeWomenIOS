//
//  TalkToLogNutrition.swift
//  RafeWomen
//
//  The only place a spoken item's energy is decided. The model carries the
//  identity and the portion; the numbers always come from Rafe's own food
//  data — the local pantry database first, then her saved pantry meals.
//  Nothing here reads a calorie number out of model prose.
//

import Foundation

enum TalkToLogNutritionSource: Equatable {
    /// Resolved by `LocalPantryDB`, the bundled (and refreshable) food list.
    case localMatch
    /// Resolved by one of her own saved pantry meals.
    case pantryTemplate
}

struct TalkToLogResolvedItem: Equatable {
    let item: FoodItem
    let source: TalkToLogNutritionSource
}

enum TalkToLogNutrition {

    /// Coverage under this and the local match is treated as too weak to use.
    static let minimumCoverage = 0.6
    /// A saved meal only answers to a name that is really its name.
    static let minimumNameLength = 3

    /// Resolves one spoken item. `nil` means "we genuinely don't know this
    /// food" — the caller must not invent numbers.
    static func resolve(
        name: String,
        portion: String?,
        pantry: [Meal]
    ) -> TalkToLogResolvedItem? {
        let spokenName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spokenName.isEmpty else { return nil }
        let spokenPortion = (portion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if let local = localMatch(name: spokenName, portion: spokenPortion) {
            return local
        }
        if let saved = pantryMatch(name: spokenName, portion: spokenPortion, pantry: pantry) {
            return saved
        }
        return nil
    }

    // MARK: - Local food list

    private static func localMatch(name: String, portion: String) -> TalkToLogResolvedItem? {
        // One clause, not two: `LocalPantryDB` reads a count or a cup from
        // the same clause as the food, so a comma would drop her portion.
        let query = portion.isEmpty ? name : "\(name) \(portion)"
        guard let match = LocalPantryDB.match(
            query,
            minimumCoverage: minimumCoverage,
            confidence: 0.55,
            note: ""
        ) else { return nil }

        let items = match.analysis.items
        guard !items.isEmpty else { return nil }

        // A spoken item can cover more than one row ("eggs and toast"); the
        // honest answer is the sum of what actually matched.
        let calories = items.reduce(0) { $0 + $1.calories }
        let protein = items.reduce(0) { $0 + $1.proteinGrams }
        let carbohydrates = items.reduce(0) { $0 + $1.carbohydrateGrams }
        let fat = items.reduce(0) { $0 + $1.fatGrams }
        let fibers = items.compactMap(\.fiberGrams)
        let fiber: Double? = fibers.isEmpty ? nil : fibers.reduce(0, +)

        let item = FoodItem(
            name: name,
            portionDescription: portion.isEmpty ? items.first?.portionDescription : portion,
            calories: calories,
            proteinGrams: protein,
            carbohydrateGrams: carbohydrates,
            fatGrams: fat,
            fiberGrams: fiber
        )
        return TalkToLogResolvedItem(item: item, source: .localMatch)
    }

    // MARK: - Her own saved meals

    private static func pantryMatch(name: String, portion: String, pantry: [Meal]) -> TalkToLogResolvedItem? {
        let key = RootNorm.key(name)
        guard key.count >= minimumNameLength else { return nil }

        let exact = pantry.first { RootNorm.key($0.title) == key }
        let loose = exact ?? pantry.first { meal in
            let title = RootNorm.key(meal.title)
            guard title.count >= minimumNameLength else { return false }
            return title.contains(key) || key.contains(title)
        }
        guard let meal = loose else { return nil }

        let servings = servingCount(in: portion)
        let fiber = meal.fiberGrams.map { $0 * servings }
        let item = FoodItem(
            name: name,
            portionDescription: portion.isEmpty ? "1 serving" : portion,
            calories: meal.calories * servings,
            proteinGrams: meal.proteinGrams * servings,
            carbohydrateGrams: meal.carbohydrateGrams * servings,
            fatGrams: meal.fatGrams * servings,
            fiberGrams: fiber
        )
        return TalkToLogResolvedItem(item: item, source: .pantryTemplate)
    }

    /// A saved meal is one serving unless she plainly said how many. Anything
    /// less explicit than a leading count leaves the serving at one, so the
    /// number can never be quietly inflated.
    static func servingCount(in portion: String) -> Double {
        let trimmed = portion.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return 1 }
        let words: [String: Double] = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6]
        for (word, value) in words where trimmed.hasPrefix(word + " ") || trimmed == word {
            return value
        }
        let digits = trimmed.prefix { $0.isNumber }
        guard !digits.isEmpty, let value = Double(digits), (1...6).contains(value) else { return 1 }
        return value
    }

    // MARK: - Draft totals

    /// Draft totals are always the sum of the resolved items.
    static func totals(of items: [FoodItem]) -> (calories: Double, protein: Double, carbohydrates: Double, fat: Double, fiber: Double?) {
        let fibers = items.compactMap(\.fiberGrams)
        return (
            items.reduce(0) { $0 + $1.calories },
            items.reduce(0) { $0 + $1.proteinGrams },
            items.reduce(0) { $0 + $1.carbohydrateGrams },
            items.reduce(0) { $0 + $1.fatGrams },
            fibers.isEmpty ? nil : fibers.reduce(0, +)
        )
    }
}
