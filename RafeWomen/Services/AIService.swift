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

struct Layer3Attempt: Equatable, Sendable, Codable {
    var model: String
    var httpStatus: Int?
    var ms: Int
    var err: String?
}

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
    var layer3Attempts: [Layer3Attempt]?
    /// True when nobody could be asked and the numbers come from Rafe's own
    /// short food list. Shown as a guess, never as an estimate.
    var isRoughGuess: Bool?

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
        modelLatencyMilliseconds: Int? = nil,
        layer3Attempts: [Layer3Attempt]? = nil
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
        self.layer3Attempts = layer3Attempts
    }
}

protocol Layer3FailureDetails: Error {
    var modelName: String { get }
    var httpStatus: Int? { get }
    var latencyMilliseconds: Int { get }
    var layer3Attempts: [Layer3Attempt]? { get }
}

extension Layer3FailureDetails {
    var layer3Attempts: [Layer3Attempt]? { nil }
}

protocol AIService {
    /// Analyzes a free-text meal description.
    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult
    /// Analyzes meal photo data. Photo data stays local unless a future
    /// secure service is explicitly connected.
    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult
    /// The same, handing on each food as soon as it is read.
    func analyzeMealImage(_ imageData: Data, onFoods: @escaping FoodsSoFar) async throws -> MealAnalysisResult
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
    /// Default: everything at the end.
    func analyzeMealImage(_ imageData: Data, onFoods: @escaping FoodsSoFar) async throws -> MealAnalysisResult {
        try await analyzeMealImage(imageData)
    }
}
