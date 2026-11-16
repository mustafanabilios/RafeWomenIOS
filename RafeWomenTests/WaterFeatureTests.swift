import Foundation
import SwiftData
import Testing
@testable import RafeWomen

@MainActor
struct WaterFeatureTests {
    @Test func visualLevelClampsButConsumedWaterRemainsAccurate() throws {
        let (container, store) = try makeStore(goal: 2000)
        let result = store.addWater(5200)

        #expect(result.accepted)
        #expect(store.consumedToday == 5200)
        #expect(store.progress == 2.6)
        #expect(store.visualLevel == 1)
        _ = container
    }

    @Test func rapidSecondTapWithinGuardAddsOnlyOnce() throws {
        let (container, store) = try makeStore()
        let start = Date.now
        let first = store.addWater(250, at: start)
        let second = store.addWater(500, at: start.addingTimeInterval(0.2))

        #expect(first.accepted)
        #expect(!second.accepted)
        #expect(store.consumedToday == 250)
        #expect(store.entries.count == 1)
        _ = container
    }

    @Test func refreshInvalidatesCachedSnapshotAfterExternalWrite() throws {
        let (container, store) = try makeStore()
        #expect(store.consumedToday == 0)
        #expect(store.entries.isEmpty)

        try WaterRepository(modelContext: container.mainContext).add(300)
        #expect(store.consumedToday == 0)
        #expect(store.entries.isEmpty)

        store.refresh()
        #expect(store.consumedToday == 300)
        #expect(store.entries.count == 1)
        #expect(store.consumedToday == 300)
    }

    @Test func undoRestoresConsumedTotalAndEntryCount() throws {
        let (container, store) = try makeStore()
        let start = Date.now
        try WaterRepository(modelContext: container.mainContext).add(300, on: start)
        store.refresh()
        _ = store.addWater(250, at: start.addingTimeInterval(1))
        #expect(store.consumedToday == 550)
        #expect(store.entries.count == 2)

        #expect(store.undoLastAdd(on: start.addingTimeInterval(1)))
        #expect(store.consumedToday == 300)
        #expect(store.entries.count == 1)
    }

    @Test func changingGoalRecomputesUnclampedProgress() throws {
        let (container, store) = try makeStore(goal: 2000)
        _ = store.addWater(1000)
        store.setGoal(500)

        #expect(store.goal == 500)
        #expect(store.progress == 2)
        #expect(store.visualLevel == 1)
        _ = container
    }

    @Test func milestonesOnlyFireWhenCrossedUpward() throws {
        let (container, store) = try makeStore(goal: 1000)
        let start = Date.now
        let belowHalf = store.addWater(400, at: start)
        let half = store.addWater(100, at: start.addingTimeInterval(0.4))
        let goal = store.addWater(500, at: start.addingTimeInterval(0.8))
        let beyond = store.addWater(100, at: start.addingTimeInterval(1.2))

        #expect(!belowHalf.crossedHalf && !belowHalf.crossedGoal)
        #expect(half.crossedHalf && !half.crossedGoal)
        #expect(goal.crossedGoal)
        #expect(!beyond.crossedHalf && !beyond.crossedGoal)
        _ = container
    }

    private func makeStore(goal: Int = 2000) throws -> (ModelContainer, WaterStore) {
        let container = try ModelContainerFactory.makeInMemory()
        let defaults = UserDefaults(suiteName: "rafe.water.tests.\(UUID().uuidString)")!
        let store = WaterStore(modelContext: container.mainContext,
                               defaultGoal: goal, defaults: defaults)
        return (container, store)
    }
}
