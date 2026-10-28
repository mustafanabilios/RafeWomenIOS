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
struct MealAnalysisResult: Equatable, Sendable, Codable {
    var title: String
    var calories: Double
    var proteinGrams: Double
    var carbohydrateGrams: Double
    var fatGrams: Double
    var fiberGrams: Double?
    var summary: String
    var status: AnalysisStatus
    var items: [FoodItem]
    var confidence: Double?
    var refinementID: UUID?
    var isModelGenerated: Bool?
    var modelName: String?
    var modelHTTPStatus: Int?
    var modelLatencyMilliseconds: Int?

    init(
        title: String,
        calories: Double,
        proteinGrams: Double,
        carbohydrateGrams: Double,
        fatGrams: Double,
        fiberGrams: Double? = nil,
        summary: String,
        status: AnalysisStatus = .analyzed,
        items: [FoodItem] = [],
        confidence: Double? = nil,
        refinementID: UUID? = nil,
        isModelGenerated: Bool? = nil,
        modelName: String? = nil,
        modelHTTPStatus: Int? = nil,
        modelLatencyMilliseconds: Int? = nil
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
        self.confidence = confidence
        self.refinementID = refinementID
        self.isModelGenerated = isModelGenerated
        self.modelName = modelName
        self.modelHTTPStatus = modelHTTPStatus
        self.modelLatencyMilliseconds = modelLatencyMilliseconds
    }
}

protocol Layer3FailureDetails: Error {
    var modelName: String { get }
    var httpStatus: Int? { get }
    var latencyMilliseconds: Int { get }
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
    /// Gives network-backed analyzers a chance to warm their reusable session.
    func prepareForAnalysis()
}

extension AIService {
    /// Default: a mock or simple analyzer never has busy-hour signals.
    var isBusyHour: Bool { false }
    func prepareForAnalysis() {}
}
