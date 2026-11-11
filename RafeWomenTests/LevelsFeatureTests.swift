import Foundation
import Testing
@testable import RafeWomen

struct LevelsFeatureTests {
    @Test func levelBoundariesAndProgressCaptionMatchTheSeasonCurve() {
        let boundaries: [(Int, Int)] = [
            (0, 1), (14, 1), (15, 2), (39, 2), (40, 3), (89, 3),
            (90, 4), (179, 4), (180, 5), (499, 5), (500, 6), (799, 6), (800, 7), (950, 7)
        ]
        for (count, expectedLevel) in boundaries {
            #expect(LevelEngine.level(for: count) == expectedLevel)
        }
        #expect(LevelEngine.litTicks(120) == 16)
        #expect(LevelEngine.mealsToNext(120) == 60)
        #expect(LevelEngine.progressCaption(120) == "60 more meals to Gardener")
    }

    @Test @MainActor func levelCountingIsIdempotentAndCapsAtSixMealsPerDay() {
        let defaults = UserDefaults(suiteName: "RafeLevelsTests-\(UUID().uuidString)")!
        let store = LevelStore(defaults: defaults, keyPrefix: "test.levels", cloudStore: nil, evaluateProGift: false)
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        store.recordMeal(id: "meal-1", day: day)
        store.recordMeal(id: "meal-1", day: day)
        for index in 2...7 { store.recordMeal(id: "meal-\(index)", day: day) }
        #expect(store.count == 6)
        #expect(store.progress.highest == 1)
    }

    @Test @MainActor func levelBackfillCapsPerDayAndNeverLosesCountAfterDeletion() {
        let defaults = UserDefaults(suiteName: "RafeLevelsBackfill-\(UUID().uuidString)")!
        let store = LevelStore(defaults: defaults, keyPrefix: "test.backfill", cloudStore: nil, evaluateProGift: false)
        let base = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        let meals = (0..<9).map { index in
            Meal(id: UUID(), createdAt: index < 7 ? base : Calendar.current.date(byAdding: .day, value: 1, to: base)!,
                 title: "Meal \(index)", calories: 300, proteinGrams: 10, carbohydrateGrams: 40, fatGrams: 8)
        }
        store.backfillIfNeeded(meals: meals)
        #expect(store.count == 8)
        #expect(store.progress.celebrated == store.progress.highest)
        store.backfillIfNeeded(meals: [])
        #expect(store.count == 8)
    }

    @Test @MainActor func levelsCelebrateThe179To180CrossingOnceAndKeepHighestMonotonic() {
        let defaults = UserDefaults(suiteName: "RafeLevelsCelebration-\(UUID().uuidString)")!
        let store = LevelStore(defaults: defaults, keyPrefix: "test.celebration", cloudStore: nil, evaluateProGift: false)
        let calendar = Calendar.current
        let base = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        let history = (0..<179).map { index in
            let day = calendar.date(byAdding: .day, value: index / 6, to: base)!
            return Meal(id: UUID(), createdAt: day, title: "Meal \(index)", calories: 300,
                        proteinGrams: 10, carbohydrateGrams: 40, fatGrams: 8)
        }
        store.backfillIfNeeded(meals: history)
        #expect(store.count == 179)
        #expect(store.progress.celebrated == 4)
        #expect(store.pendingCelebrationLevel == nil)

        let crossingDay = calendar.date(byAdding: .day, value: 179 / 6, to: base)!
        store.recordMeal(id: "crossing-180", day: crossingDay)
        #expect(store.count == 180)
        #expect(store.pendingCelebrationLevel == 5)
        store.markCelebrated(5)
        store.recordMeal(id: "crossing-180", day: crossingDay)
        #expect(store.pendingCelebrationLevel == nil)

        let reloaded = LevelStore(defaults: defaults, keyPrefix: "test.celebration", cloudStore: nil, evaluateProGift: false)
        #expect(reloaded.progress.highest == 5)
        #expect(reloaded.pendingCelebrationLevel == nil)
    }

    @Test @MainActor func earnedThemesAreSeparateFromPurchaseOwnershipAndPersist() {
        let defaults = UserDefaults(suiteName: "RafeLevelsRewards-\(UUID().uuidString)")!
        let store = LevelStore(defaults: defaults, keyPrefix: "test.rewards", cloudStore: nil, evaluateProGift: false)
        let base = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        for index in 0..<180 {
            let day = Calendar.current.date(byAdding: .day, value: index / 6, to: base)!
            store.recordMeal(id: "reward-\(index)", day: day)
        }

        #expect(store.progress.unlockedThemes == ["ivoryOnyx", "pearlPeony"])
        #expect(RafeThemeID.ivoryOnyx.isUnlocked(levelUnlocks: Set(store.progress.unlockedThemes)))
        #expect(!RafeThemeID.velvetVerdigris.isUnlocked(levelUnlocks: Set(store.progress.unlockedThemes)))
        #expect(!RafeThemeID.ivoryOnyx.isUnlocked(verifiedPurchase: false, levelUnlocks: []))
        #expect(RafeThemeID.ivoryOnyx.isUnlocked(verifiedPurchase: true, levelUnlocks: []))
        #expect(ThemeProductCatalog.paidThemes.count == 3)
        #expect(ThemeProductCatalog.productIDs.count == 3)
        #expect(ThemeProductCatalog.productID(for: .meadowLinen) == nil)
        #expect(ThemeProductCatalog.requiredMeals(for: .velvetVerdigris) == 800)

        let reloaded = LevelStore(defaults: defaults, keyPrefix: "test.rewards", cloudStore: nil, evaluateProGift: false)
        #expect(reloaded.progress.unlockedThemes == ["ivoryOnyx", "pearlPeony"])
        LevelThemePreferences.persistSelection(.ivoryOnyx, to: defaults)
        #expect(LevelThemePreferences.selectedTheme(in: defaults) == .ivoryOnyx)
    }

    @Test @MainActor func proGiftWaitsForPaidSubscriptionThenStartsOnceForThirtyDays() {
        let defaults = UserDefaults(suiteName: "RafeProGiftTests-\(UUID().uuidString)")!
        let prefix = "test.proGift"
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let gift = ProGiftStore(defaults: defaults, keyPrefix: prefix, cloudStore: nil, clock: { now })

        gift.evaluate(mealCount: 499, paidSubscriptionActive: false, statusResolved: true)
        #expect(!gift.isEarned)
        gift.evaluate(mealCount: 500, paidSubscriptionActive: false, statusResolved: false)
        #expect(gift.isEarned)
        #expect(gift.isPending)
        #expect(!gift.isActive)
        #expect(gift.startsAt == nil)
        #expect(gift.expirationDate == nil)

        gift.paidSubscriptionStatusDidUpdate(false, statusResolved: false)
        #expect(gift.isPending)
        gift.paidSubscriptionStatusDidUpdate(true, statusResolved: true)
        #expect(gift.isPending)
        now = now.addingTimeInterval(60)
        gift.paidSubscriptionStatusDidUpdate(false, statusResolved: true)
        let startedAt = now
        #expect(gift.isActive)
        #expect(gift.expirationDate == startedAt.addingTimeInterval(30 * 24 * 60 * 60))
        #expect(gift.announcementPending)
        gift.acknowledgeAnnouncement()
        #expect(!gift.announcementPending)

        now = startedAt.addingTimeInterval(31 * 24 * 60 * 60)
        gift.refreshExpiry()
        #expect(!gift.isActive)
        #expect(gift.isExpired)
        gift.evaluate(mealCount: 800, paidSubscriptionActive: false, statusResolved: true)
        #expect(gift.startsAt == startedAt)

        let reloaded = ProGiftStore(defaults: defaults, keyPrefix: prefix, cloudStore: nil, clock: { now })
        #expect(reloaded.isExpired)
        #expect(!reloaded.announcementPending)
        #expect(reloaded.startsAt == startedAt)
    }
}
