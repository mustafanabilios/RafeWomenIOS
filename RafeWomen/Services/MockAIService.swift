//
//  MockAIService.swift
//  RafeWomen
//
//  Deterministic stand-in for a real meal-analysis backend. The same
//  input always produces the same output, no network is touched and no
//  credentials are involved. A future `ServerAIService` will implement
//  the same protocol against a secure backend that holds the model
//  credentials server-side; no API key ever ships inside the app.
//

import Foundation

struct MockAIService: AIService {

    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
        let seed = Self.stableSeed(for: text)
        let title = Self.title(from: text)
        let calories = Self.calories(fromSeed: seed)
        let protein = Self.macros(fromSeed: seed &+ 1, shareOf: calories, share: 0.25)
        let carbohydrate = Self.macros(fromSeed: seed &+ 2, shareOf: calories, share: 0.45)
        let fat = Self.macros(fromSeed: seed &+ 3, shareOf: calories, share: 0.30)

        return MealAnalysisResult(
            title: title,
            calories: calories,
            proteinGrams: protein,
            carbohydrateGrams: carbohydrate,
            fatGrams: fat,
            fiberGrams: Double((seed % 9) + 2),
            summary: "Estimated from your description. Review the values and edit anything that looks off — you know your meal best.",
            status: .analyzed,
            items: [
                FoodItem(
                    name: title,
                    portionDescription: "One serving",
                    calories: calories,
                    proteinGrams: protein,
                    carbohydrateGrams: carbohydrate,
                    fatGrams: fat
                )
            ],
            confidence: 0.6
        )
    }

    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        // Deterministic from the image bytes only; nothing leaves the device.
        let seed = Self.stableSeed(for: String(imageData.prefix(64).count) + "-\(imageData.count)")
        let calories = Self.calories(fromSeed: seed)

        return MealAnalysisResult(
            title: "Meal from photo",
            calories: calories,
            proteinGrams: Self.macros(fromSeed: seed &+ 1, shareOf: calories, share: 0.25),
            carbohydrateGrams: Self.macros(fromSeed: seed &+ 2, shareOf: calories, share: 0.45),
            fatGrams: Self.macros(fromSeed: seed &+ 3, shareOf: calories, share: 0.30),
            fiberGrams: Double((seed % 7) + 2),
            summary: "Estimated from your photo. Review the values and edit anything that looks off — you know your meal best.",
            status: .analyzed,
            confidence: 0.6
        )
    }

    // MARK: - Deterministic helpers

    /// Stable FNV-1a-style hash: identical input, identical output,
    /// across launches and devices.
    static func stableSeed(for text: String) -> Int {
        var hash: UInt64 = 0xcbf29ce484222325
        for scalar in text.unicodeScalars {
            hash ^= UInt64(scalar.value)
            hash = hash &* 0x100000001b3
        }
        return Int(hash % UInt64(Int32.max))
    }

    private static func calories(fromSeed seed: Int) -> Double {
        Double((seed % 450) + 300) // 300–749 kcal
    }

    private static func macros(fromSeed seed: Int, shareOf calories: Double, share: Double) -> Double {
        // Gentle jitter around the balanced split, deterministic per seed.
        let jitter = Double(seed % 15) - 7.0 // -7 … +7 g
        let grams = calories * share / (share == 0.30 ? 9 : 4)
        return max(grams + jitter * 0.5, 5).rounded()
    }

    private static func title(from text: String) -> String {
        let words = text
            .split(whereSeparator: \.isWhitespace)
            .prefix(4)
            .joined(separator: " ")
        guard !words.isEmpty else { return "Logged meal" }
        return words.prefix(1).capitalized + words.dropFirst()
    }
}
