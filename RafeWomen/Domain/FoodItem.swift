//
//  FoodItem.swift
//  RafeWomen
//
//  A single food line inside a meal analysis or a saved meal.
//  Value type only — it travels with analysis results and never
//  persists on its own.
//

import Foundation

struct FoodItem: Equatable, Hashable, Codable, Identifiable, Sendable {
    var id: UUID = UUID()
    var name: String
    /// Optional human-readable portion, e.g. "1 cup, cooked".
    var portionDescription: String?
    var calories: Double
    var proteinGrams: Double
    var carbohydrateGrams: Double
    var fatGrams: Double
    var fiberGrams: Double?

    init(
        id: UUID = UUID(),
        name: String,
        portionDescription: String? = nil,
        calories: Double,
        proteinGrams: Double,
        carbohydrateGrams: Double,
        fatGrams: Double,
        fiberGrams: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.portionDescription = portionDescription
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbohydrateGrams = carbohydrateGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
    }
}
