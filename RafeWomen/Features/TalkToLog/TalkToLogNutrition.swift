//
//  TalkToLogNutrition.swift
//  RafeWomen
//
//  Numbers come from Rafe's text analysis (`TalkToLogAnalyzer`), the same
//  path as typed meals.
//

import Foundation

enum TalkToLogNutrition {

    /// Parses simple spoken serving counts for the ½/1/2/3 control.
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

    /// Totals are always recomputed from the items currently counted in the draft.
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
