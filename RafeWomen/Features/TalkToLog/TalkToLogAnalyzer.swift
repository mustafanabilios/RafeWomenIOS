//
//  TalkToLogAnalyzer.swift
//  RafeWomen
//
//  Voice items use the exact text-analysis pipeline used by typed meals.
//  The live companion supplies only the food name and household portion.
//

import Foundation

protocol TalkToLogAnalyzing: Sendable {
    func analyze(name: String, portion: String?) async throws -> TalkToLogAnalysis
    /// `fresh` skips the answer cache and pantry shortcut (used by Re-analyze).
    func analyze(name: String, portion: String?, fresh: Bool) async throws -> TalkToLogAnalysis
}

extension TalkToLogAnalyzing {
    func analyze(name: String, portion: String?, fresh: Bool) async throws -> TalkToLogAnalysis {
        try await analyze(name: name, portion: portion)
    }
}

struct TalkToLogAnalysis: Equatable, Sendable {
    enum Source: Equatable, Sendable {
        case model
        case local
        case cache
    }

    var item: FoodItem
    var grams: Double?
    var source: Source
}

enum TalkToLogAnalysisError: LocalizedError {
    case timeout
    case empty

    var errorDescription: String? {
        switch self {
        case .timeout: "That food is taking a little longer. Try again."
        case .empty: "Rafe couldn't estimate that food yet. Try again."
        }
    }
}

struct TalkToLogLiveAnalyzer: TalkToLogAnalyzing {
    let pipeline: AnalysisPipeline
    var perItemTimeout: TimeInterval = 8

    static func query(name: String, portion: String?) -> String {
        let portion = portion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return portion.isEmpty ? name : "\(name) \(portion)"
    }

    func analyze(name: String, portion: String?) async throws -> TalkToLogAnalysis {
        try await analyze(name: name, portion: portion, fresh: false)
    }

    func analyze(name: String, portion: String?, fresh: Bool) async throws -> TalkToLogAnalysis {
        let spokenName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spokenName.isEmpty else { throw TalkToLogAnalysisError.empty }
        let spokenPortion = portion?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedPortion = spokenPortion?.isEmpty == true ? nil : spokenPortion
        let query = Self.query(name: spokenName, portion: normalizedPortion)
        let timeout = max(0, perItemTimeout)
        let timeoutNanoseconds = UInt64(min(timeout, Double(UInt64.max) / 1_000_000_000) * 1_000_000_000)

        let result = try await withThrowingTaskGroup(of: MealAnalysisResult.self) { group in
            group.addTask {
                try await pipeline.analyzeMealText(query, options: fresh ? .talkToLogFresh : .talkToLog)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: timeoutNanoseconds)
                throw TalkToLogAnalysisError.timeout
            }
            guard let first = try await group.next() else { throw TalkToLogAnalysisError.empty }
            group.cancelAll()
            return first
        }

        if result.calories <= 0 && result.items.isEmpty {
            throw TalkToLogAnalysisError.empty
        }

        let items = result.items
        let calories = items.isEmpty ? result.calories : items.reduce(0) { $0 + $1.calories }
        let protein = items.isEmpty ? result.proteinGrams : items.reduce(0) { $0 + $1.proteinGrams }
        let carbohydrates = items.isEmpty ? result.carbohydrateGrams : items.reduce(0) { $0 + $1.carbohydrateGrams }
        let fat = items.isEmpty ? result.fatGrams : items.reduce(0) { $0 + $1.fatGrams }
        let fibers = items.compactMap(\.fiberGrams)
        let fiber = items.isEmpty ? result.fiberGrams : (fibers.isEmpty ? nil : fibers.reduce(0, +))
        let portions = items.compactMap { $0.portionDescription }
        let grams = portions.compactMap(RootNorm.grams(in:)).reduceOptionalSum()
        let portionDescription = normalizedPortion ?? items.first?.portionDescription
        let item = FoodItem(
            name: spokenName,
            portionDescription: portionDescription,
            calories: calories,
            proteinGrams: protein,
            carbohydrateGrams: carbohydrates,
            fatGrams: fat,
            fiberGrams: fiber
        )
        let source: TalkToLogAnalysis.Source = result.isModelGenerated == true ? .model : .local
        return TalkToLogAnalysis(item: item, grams: grams, source: source)
    }
}

private extension Array where Element == Double {
    func reduceOptionalSum() -> Double? {
        isEmpty ? nil : reduce(0, +)
    }
}
