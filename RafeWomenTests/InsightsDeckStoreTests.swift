import Foundation
import SwiftData
import Testing
@testable import RafeWomen

/// Counts how many times the store actually read the snapshot.
@MainActor
private final class CountingProvider: SixtyDaysProvider {
    private(set) var calls = 0
    private let snapshot: SixtyDaysSnapshot
    private let failure: Error?

    init(snapshot: SixtyDaysSnapshot, failure: Error? = nil) {
        self.snapshot = snapshot
        self.failure = failure
    }

    func loadSnapshot(now: Date) async throws -> SixtyDaysSnapshot {
        calls += 1
        if let failure { throw failure }
        return snapshot
    }
}

private struct StoreTestError: Error {}

@Suite(.serialized)
@MainActor
struct InsightsDeckStoreTests {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainerFactory.makeInMemory()
        return ModelContext(container)
    }

    private func insertMeal(_ context: ModelContext, at date: Date) throws {
        let meal = Meal(
            createdAt: date,
            mealType: .lunch,
            title: "Test meal",
            calories: 400,
            proteinGrams: 20,
            carbohydrateGrams: 40,
            fatGrams: 12
        )
        context.insert(meal)
        try context.save()
    }

    private func makeSnapshot() -> SixtyDaysSnapshot {
        let now = Date()
        let days = (0..<60).compactMap { offset in
            Calendar.current.date(byAdding: .day, value: offset - 59, to: now)
                .map { DaySummary(date: $0) }
        }
        return SixtyDaysSnapshot(
            days: days,
            currentStage: .normal,
            goalKcal: 2_000,
            goalProtein: 100,
            goalCarbs: 220,
            goalFat: 70,
            statistics: SixtyDaysStatistics(tendedDays: 0, longestStreak: 0, averageCalories: 0),
            hasEverLoggedMeal: false
        )
    }

    private func trigger(revision: Int = 0) -> InsightsDeckReloadTrigger {
        InsightsDeckReloadTrigger(
            revision: revision,
            weightSaveCount: 0,
            weightGoalKilograms: nil,
            stage: .normal,
            isPro: true
        )
    }

    @Test func anUnchangedTriggerDoesNotReadAgain() async throws {
        let context = try makeContext()
        try insertMeal(context, at: .now)
        let provider = CountingProvider(snapshot: makeSnapshot())
        let store = InsightsDeckStore()

        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)
        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)

        #expect(provider.calls == 1)
    }

    @Test func aNewMealReadsOnceMore() async throws {
        let context = try makeContext()
        try insertMeal(context, at: .now)
        let provider = CountingProvider(snapshot: makeSnapshot())
        let store = InsightsDeckStore()

        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)
        try insertMeal(context, at: .now.addingTimeInterval(60))
        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)

        #expect(provider.calls == 2)
    }

    @Test func anEditThatLeavesTheCountsAloneReadsOnceMore() async throws {
        let context = try makeContext()
        try insertMeal(context, at: .now)
        let provider = CountingProvider(snapshot: makeSnapshot())
        let store = InsightsDeckStore()

        await store.load(context: context, trigger: trigger(revision: 0), provider: provider, debounceMilliseconds: 0)
        // The same rows and the same latest date; only the meal notification
        // moved, which is what an in-place calorie or portion edit looks like.
        await store.load(context: context, trigger: trigger(revision: 1), provider: provider, debounceMilliseconds: 0)

        #expect(provider.calls == 2)
    }

    @Test func aChangedWeightGoalInvalidatesThePreparedModel() async throws {
        let context = try makeContext()
        try insertMeal(context, at: .now)
        let provider = CountingProvider(snapshot: makeSnapshot())
        let store = InsightsDeckStore()

        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)
        var changedGoal = trigger()
        changedGoal.weightGoalKilograms = 68
        await store.load(context: context, trigger: changedGoal, provider: provider, debounceMilliseconds: 0)

        #expect(provider.calls == 2)
    }

    @Test func aFailedReadMarksEveryCardFailed() async throws {
        let context = try makeContext()
        let provider = CountingProvider(snapshot: makeSnapshot(), failure: StoreTestError())
        let store = InsightsDeckStore()

        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)

        #expect(store.model.state(for: .garden) == .failed)
        #expect(store.model.state(for: .summary) == .failed)
        #expect(provider.calls == 1)
    }

    @Test func retryReadsAgainEvenWhenNothingChanged() async throws {
        let context = try makeContext()
        try insertMeal(context, at: .now)
        let provider = CountingProvider(snapshot: makeSnapshot())
        let store = InsightsDeckStore()

        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)
        await store.load(context: context, trigger: trigger(), provider: provider, debounceMilliseconds: 0)
        await store.retry(context: context, trigger: trigger(), provider: provider)

        #expect(provider.calls == 2)
    }

    @Test func theFingerprintCountsTheRowsItWillRead() throws {
        let context = try makeContext()
        try insertMeal(context, at: .now)
        try insertMeal(context, at: .now.addingTimeInterval(600))

        let fingerprint = InsightsDeckStore.fingerprint(context: context, trigger: trigger(revision: 3))

        #expect(fingerprint.mealCount == 2)
        #expect(fingerprint.waterCount == 0)
        #expect(fingerprint.mealsRevision == 3)
        #expect(fingerprint.latestMealDate != nil)
    }
}
