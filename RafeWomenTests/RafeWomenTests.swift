//
//  RafeWomenTests.swift
//  RafeWomen
//

import Foundation
import SwiftData
import Testing
@testable import RafeWomen

extension OneAtATime {
@Suite(.serialized)
struct RafeWomenTests {

    /// The analysis pipeline asks nobody until she has agreed to AI estimates,
    /// so on a clean simulator these tests agree first.
    init() { AIConsent.granted = true }

    /// Runs the app-target Talk to log suites (nutrition, tools, gate and a
    /// session over a fake wire) so they execute with the rest of the tests.
    @Test @MainActor func talkToLogEnginePassesItsSuites() async {
        let failures = await TalkToLogTests.runAll()
        #expect(failures.isEmpty, "Talk to log: \(failures.joined(separator: "; "))")
    }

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
            let newProducer = try await AnalysisPipeline(modelService: MockAIService())
                .analyzeMealText(input, options: AnalysisOptions(countsTowardWeeklyLimit: false))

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

    @Test func rootNormalizationUsesCachedPatternsWithoutChangingResults() {
        #expect(RootNorm.key("  Crème   brûlée  250 GRAMS ") == "creme brulee 250 g")
        #expect(RootNorm.grams(in: "1,5 kilograms") == 1500)
        #expect(RootNorm.grams(in: "250 ml") == 250)
        #expect(RootNorm.grams(in: "one serving") == nil)
    }

    @Test @MainActor func rootIndexGroupsNormalizedNamesAndScalesFromTheLatestPortion() {
        let defaults = UserDefaults.standard
        let oldCache = defaults.data(forKey: "rafe.roots.cache")
        let oldForgotten = defaults.stringArray(forKey: "rafe.roots.forgotten")
        defaults.removeObject(forKey: "rafe.roots.cache")
        defaults.removeObject(forKey: "rafe.roots.forgotten")
        defer {
            if let oldCache { defaults.set(oldCache, forKey: "rafe.roots.cache") }
            else { defaults.removeObject(forKey: "rafe.roots.cache") }
            if let oldForgotten { defaults.set(oldForgotten, forKey: "rafe.roots.forgotten") }
            else { defaults.removeObject(forKey: "rafe.roots.forgotten") }
        }

        let index = RootIndex()
        let meals = [
            Meal(createdAt: Date(timeIntervalSince1970: 100), title: "Crème bowl", calories: 200,
                 proteinGrams: 10, carbohydrateGrams: 30, fatGrams: 5, notes: "100 g"),
            Meal(createdAt: Date(timeIntervalSince1970: 200), title: "Creme bowl", calories: 360,
                 proteinGrams: 18, carbohydrateGrams: 54, fatGrams: 9, notes: "200 g")
        ]
        index.rebuild(from: meals)
        let cached = defaults.data(forKey: "rafe.roots.cache")
        index.rebuild(from: meals)

        #expect(index.roots.count == 1)
        #expect(index.roots.first?.count == 2)
        #expect(index.roots.first?.name == "Creme bowl")
        #expect(index.roots.first?.kcalPerG == 1.8)
        #expect(index.search("crème").first?.key == "creme bowl")
        #expect(defaults.data(forKey: "rafe.roots.cache") == cached)
    }

    @Test @MainActor func dailyTargetRepositorySkipsSameDayNoOpSaves() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = ModelContext(container)
        let repository = DailyTargetRepository(modelContext: context)
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: .now)
        var target = DailyTarget(
            date: day.addingTimeInterval(120), estimatedCalories: 1800, minimumCalories: nil,
            proteinTargetGrams: 100, carbohydrateTargetGrams: 200, fatTargetGrams: 60,
            activeLifeStage: .normal, explanation: "A steady daily estimate.",
            isEducationalEstimate: true, calculationVersion: "1"
        )

        try repository.save(target)
        let savedDate = try repository.target(on: day, calendar: calendar)?.date
        target.date = day.addingTimeInterval(300)
        try repository.save(target)

        #expect(try repository.target(on: day, calendar: calendar)?.date == savedDate)

        target.estimatedCalories = 1850
        target.date = day.addingTimeInterval(600)
        try repository.save(target)
        let updated = try repository.target(on: day, calendar: calendar)
        #expect(updated?.estimatedCalories == 1850)
        #expect(updated?.date == target.date)
    }

    @Test func cacheReturnsTheCompleteAnalysisWithoutCallingTheModel() async throws {
        let input = "moonberry custard cache test \(UUID().uuidString)"
        let options = AnalysisOptions(countsTowardWeeklyLimit: false)
        let first = try await AnalysisPipeline(modelService: ModelAnswerService()).analyzeMealText(input, options: options)
        let cached = try await AnalysisPipeline(modelService: OfflineFailingService()).analyzeMealText(input, options: options)
        #expect(first.title == cached.title)
        #expect(first.calories == cached.calories)
        #expect(first.items.map(\.name) == cached.items.map(\.name))
        #expect(first.items.map(\.calories) == cached.items.map(\.calories))
    }
}
}

/// Only real model answers are kept in the cache, so this one says it is one.
private struct ModelAnswerService: AIService {
    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
        var result = try await MockAIService().analyzeMealText(text)
        result.isModelGenerated = true
        return result
    }
    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        try await MockAIService().analyzeMealImage(imageData)
    }
}

private struct OfflineFailingService: AIService {
    private struct OfflineError: Error {}
    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult { throw OfflineError() }
    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult { throw OfflineError() }
}
