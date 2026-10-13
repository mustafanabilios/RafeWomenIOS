//
//  AIService.swift
//  RafeWomen
//
//  Abstraction for meal analysis. The first version ships with a
//  deterministic mock; a future implementation will call a secure
//  server-backed endpoint, never a key embedded in the app. Analysis
//  output is always a suggestion that the user reviews and edits
//  before saving.
//

import Foundation

/// The result of analyzing a meal description or image. Values are
/// estimates presented for review — never authoritative numbers.
struct MealAnalysisResult: Equatable, Sendable {
    var title: String
    var calories: Double
    var proteinGrams: Double
    var carbohydrateGrams: Double
    var fatGrams: Double
    var fiberGrams: Double?
    var summary: String
    var status: AnalysisStatus
    var items: [FoodItem]

    init(
        title: String,
        calories: Double,
        proteinGrams: Double,
        carbohydrateGrams: Double,
        fatGrams: Double,
        fiberGrams: Double? = nil,
        summary: String,
        status: AnalysisStatus = .analyzed,
        items: [FoodItem] = []
    ) {
        self.title = title
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbohydrateGrams = carbohydrateGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
        self.summary = summary
        self.status = status
        self.items = items
    }
}

protocol AIService {
    /// Analyzes a free-text meal description.
    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult
    /// Analyzes meal photo data. Photo data stays local unless a future
    /// secure service is explicitly connected.
    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult
    /// Whether the analyzer is currently inside a detected busy-hour
    /// window (recent overload responses). Used only for honest
    /// waiting copy — never for gating or state changes.
    var isBusyHour: Bool { get }
}

extension AIService {
    /// Default: a mock or simple analyzer never has busy-hour signals.
    var isBusyHour: Bool { false }
}
