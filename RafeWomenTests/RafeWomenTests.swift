//
//  RafeWomenTests.swift
//  RafeWomenTests
//

import Foundation
import Testing
@testable import RafeWomen

struct RafeWomenTests {

    @Test func pipelinePreservesReviewShapeAcrossTenDescriptions() async throws {
        let samples = [
            "moonberry custard", "cloudberry cream tart", "buckwheat crepe pear jam",
            "quinoa tempeh bowl", "sourdough rye fig preserve", "polenta parmesan mushrooms",
            "coconut chia pudding", "artichoke pesto gnocchi", "mango sticky millet",
            "blackberry mascarpone pastry"
        ]

        for sample in samples {
            let input = "\(sample) \(UUID().uuidString)"
            let oldProducer = try await MockAIService().analyzeMealText(input)
            let newProducer = try await AnalysisPipeline(modelService: MockAIService()).analyzeMealText(input)

            #expect(oldProducer.title == newProducer.title)
            #expect(oldProducer.calories == newProducer.calories)
            #expect(oldProducer.proteinGrams == newProducer.proteinGrams)
            #expect(oldProducer.carbohydrateGrams == newProducer.carbohydrateGrams)
            #expect(oldProducer.fatGrams == newProducer.fatGrams)
            #expect(oldProducer.summary == newProducer.summary)
            #expect(oldProducer.confidence == newProducer.confidence)
            #expect(oldProducer.items.count == newProducer.items.count)
            for (oldItem, newItem) in zip(oldProducer.items, newProducer.items) {
                #expect(oldItem.name == newItem.name)
                #expect(oldItem.calories == newItem.calories)
                #expect(oldItem.proteinGrams == newItem.proteinGrams)
                #expect(oldItem.carbohydrateGrams == newItem.carbohydrateGrams)
                #expect(oldItem.fatGrams == newItem.fatGrams)
            }
        }
    }

    @Test func commonPantryFoodsAreBuiltOfflineWithExactTotals() throws {
        let result = LocalPantryDB.analyze(
            "2 eggs and 150 g white rice",
            minimumCoverage: 0.7,
            confidence: 0.8,
            note: "A familiar plate — adjust the portions if needed."
        )
        #expect(result != nil)
        guard let result else { return }
        #expect(result.confidence == 0.8)
        #expect(result.items.count == 2)
        #expect(result.items.reduce(0) { $0 + $1.calories } == result.calories)
        #expect(result.items.reduce(0) { $0 + $1.proteinGrams } == result.proteinGrams)
        #expect(result.items.reduce(0) { $0 + $1.carbohydrateGrams } == result.carbohydrateGrams)
        #expect(result.items.reduce(0) { $0 + $1.fatGrams } == result.fatGrams)
    }

    @Test func expandedSharesConserveEveryMacroExactly() {
        let items = AnalysisPipeline.expand(
            items: [(n: "first", s: 33), (n: "second", s: 67)],
            totals: (kcal: 541, p: 37, c: 82, f: 16)
        )
        #expect(items.reduce(0) { $0 + $1.calories } == 541)
        #expect(items.reduce(0) { $0 + $1.proteinGrams } == 37)
        #expect(items.reduce(0) { $0 + $1.carbohydrateGrams } == 82)
        #expect(items.reduce(0) { $0 + $1.fatGrams } == 16)
    }

    @Test func cacheReturnsTheCompleteAnalysisWithoutCallingTheModel() async throws {
        let input = "moonberry custard cache test \(UUID().uuidString)"
        let first = try await AnalysisPipeline(modelService: MockAIService()).analyzeMealText(input)
        let cached = try await AnalysisPipeline(modelService: OfflineFailingService()).analyzeMealText(input)
        #expect(first.title == cached.title)
        #expect(first.calories == cached.calories)
        #expect(first.items.map(\.name) == cached.items.map(\.name))
        #expect(first.items.map(\.calories) == cached.items.map(\.calories))
    }
}

private struct OfflineFailingService: AIService {
    private struct OfflineError: Error {}
    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult { throw OfflineError() }
    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult { throw OfflineError() }
}
