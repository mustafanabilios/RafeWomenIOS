//
//  InsightsDeckStore.swift
//  RafeWomen
//
//  One load per meaningful change. The view hands in a cheap reload
//  trigger (notifications, weight saves or goals, stage, Pro); the store turns it
//  into a fingerprint with fetchCount + a one-row fetch — measured at
//  0.30 ms with 5,000 meals, against 56.89 ms for fetching every row — and
//  only reads the snapshot when that fingerprint actually moved.
//

import Foundation
import Observation
import SwiftData

/// What can change the deck's numbers. Two equal fingerprints mean there is
/// nothing new to read.
struct InsightsDeckFingerprint: Equatable {
    var mealCount: Int
    var latestMealDate: Date?
    var waterCount: Int
    var weightSaveCount: Int
    var weightGoalKilograms: Double?
    var stage: LifeStage
    var isPro: Bool
    /// Bumped on `.rafeMealsChanged`, so an edit that leaves the counts and
    /// the latest date untouched (calories, macros, portion) still reloads.
    var mealsRevision: Int
}

/// What the view can know for free, without touching the store.
struct InsightsDeckReloadTrigger: Equatable {
    var revision: Int
    var weightSaveCount: Int
    var weightGoalKilograms: Double?
    var stage: LifeStage
    var isPro: Bool
}

@MainActor
@Observable
final class InsightsDeckStore {

    private(set) var model: InsightsDeckModel = .loading
    private(set) var isLoading = false

    private var cachedFingerprint: InsightsDeckFingerprint?
    private var cachedModel: InsightsDeckModel?

    /// Typing and dragging should never start a read.
    static let debounceMilliseconds = 300

    func load(
        context: ModelContext,
        trigger: InsightsDeckReloadTrigger,
        provider: any SixtyDaysProvider,
        weightEntries: [WeightRecord] = [],
        now: Date = .now,
        calendar: Calendar = .current,
        debounceMilliseconds: Int = InsightsDeckStore.debounceMilliseconds
    ) async {
        isLoading = true

        if debounceMilliseconds > 0 {
            do {
                try await Task.sleep(for: .milliseconds(debounceMilliseconds))
            } catch {
                // The view went away or the trigger changed again.
                isLoading = false
                return
            }
        }
        guard !Task.isCancelled else {
            isLoading = false
            return
        }

        let fingerprint = Self.fingerprint(context: context, trigger: trigger)
        if cachedFingerprint == fingerprint, let cachedModel {
            model = cachedModel
            isLoading = false
            return
        }

        do {
            let snapshot = try await provider.loadSnapshot(now: now)
            guard !Task.isCancelled else {
                isLoading = false
                return
            }
            let built = InsightsDeckModelBuilder.build(
                snapshot: snapshot,
                isPro: trigger.isPro,
                now: now,
                calendar: calendar,
                weightEntries: weightEntries,
                weightGoalKilograms: trigger.weightGoalKilograms
            )
            model = built
            cachedModel = built
            cachedFingerprint = fingerprint
        } catch {
            // The UI stays alive; the cards offer a quiet retry.
            model = .failed
            cachedModel = nil
            cachedFingerprint = nil
        }

        isLoading = false
    }

    /// A deliberate tap on "Try again": no debounce, no cache.
    func retry(
        context: ModelContext,
        trigger: InsightsDeckReloadTrigger,
        provider: any SixtyDaysProvider,
        weightEntries: [WeightRecord] = [],
        now: Date = .now,
        calendar: Calendar = .current
    ) async {
        cachedFingerprint = nil
        cachedModel = nil
        await load(
            context: context,
            trigger: trigger,
            provider: provider,
            weightEntries: weightEntries,
            now: now,
            calendar: calendar,
            debounceMilliseconds: 0
        )
    }

    /// The cheap pass: counts through `fetchCount`, at most one row each
    /// through `fetchLimit: 1`. Never fetches the meal log itself.
    static func fingerprint(
        context: ModelContext,
        trigger: InsightsDeckReloadTrigger
    ) -> InsightsDeckFingerprint {
        InsightsDeckFingerprint(
            mealCount: (try? context.fetchCount(FetchDescriptor<Meal>())) ?? 0,
            latestMealDate: latestMealDate(context: context),
            waterCount: (try? context.fetchCount(FetchDescriptor<WaterLog>())) ?? 0,
            weightSaveCount: trigger.weightSaveCount,
            weightGoalKilograms: trigger.weightGoalKilograms,
            stage: trigger.stage,
            isPro: trigger.isPro,
            mealsRevision: trigger.revision
        )
    }

    private static func latestMealDate(context: ModelContext) -> Date? {
        var descriptor = FetchDescriptor<Meal>(
            sortBy: [SortDescriptor(\Meal.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first?.createdAt
    }
}
