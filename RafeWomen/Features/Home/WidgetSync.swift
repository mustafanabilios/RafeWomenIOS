import Foundation
import SwiftData
import WidgetKit

enum RafeWidgetSync {
    static func publish(
        meals: [Meal],
        target: DailyTarget?,
        premium: Bool,
        waterGoal: Int,
        waterMilliliters: Double,
        waterGoalMilliliters: Double,
        weekFlowers: [Bool],
        cycleDay: Int?,
        phase: String?,
        topRoot: MealMemory?
    ) {
        let signpost = RafePerf.begin("Widget.publish")
        defer { RafePerf.end("Widget.publish", signpost) }
        // Water the controls queued is already "drunk" for the user: show it
        // so the widget and control never dip before the drain runs.
        let queuedWater = Double(RafeControlStore.pendingWaterToday())
        let shownWater = max(waterMilliliters, 0) + queuedWater
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let today = meals
            .filter { !$0.isPantryTemplate && Calendar.current.isDateInToday($0.createdAt) }
            .sorted { $0.createdAt > $1.createdAt }
        var snapshot = RafeGardenSnapshot()
        snapshot.dayKey = RafeWidgetKit.dayKey()
        snapshot.stems = today.map {
            .init(id: $0.id, name: $0.title, time: formatter.string(from: $0.createdAt), kcal: $0.calories)
        }
        snapshot.loggedKcal = today.reduce(0) { $0 + $1.calories }
        snapshot.targetKcal = target?.estimatedCalories ?? 0
        snapshot.pL = today.reduce(0) { $0 + $1.proteinGrams }
        snapshot.pG = target?.proteinTargetGrams ?? 0
        snapshot.cL = today.reduce(0) { $0 + $1.carbohydrateGrams }
        snapshot.cG = target?.carbohydrateTargetGrams ?? 0
        snapshot.fL = today.reduce(0) { $0 + $1.fatGrams }
        snapshot.fG = target?.fatTargetGrams ?? 0
        snapshot.water = max(0, Int((shownWater / 250).rounded()))
        snapshot.waterGoal = max(waterGoal, 1)
        snapshot.waterMilliliters = max(shownWater, 0)
        snapshot.waterGoalMilliliters = max(waterGoalMilliliters, 250)
        snapshot.weekFlowers = Array((weekFlowers + Array(repeating: false, count: 7)).prefix(7))
        snapshot.cycleDay = cycleDay
        snapshot.phaseName = phase
        snapshot.topRoot = topRoot.map {
            .init(name: $0.name, kcal: $0.kcal, portionLabel: $0.portionLabel,
                  grams: $0.grams, p: $0.p, c: $0.c, f: $0.f)
        }
        snapshot.loggedToday = !today.isEmpty
        snapshot.premium = premium
        let previousSnapshot = RafeWidgetKit.load()
        let gardenChanged = RafeWidgetKit.save(snapshot)
        let controlsChanged = previousSnapshot.water != snapshot.water
            || previousSnapshot.waterGoal != snapshot.waterGoal
            || previousSnapshot.waterMilliliters != snapshot.waterMilliliters
            || previousSnapshot.waterGoalMilliliters != snapshot.waterGoalMilliliters
        let sharedChanged = publishSharedSnapshot(today: today, target: target,
                                                  waterMl: shownWater, waterGoalMl: waterGoalMilliliters)
        if gardenChanged || sharedChanged || controlsChanged {
            RafePerf.event("Widget.reload")
            if gardenChanged || sharedChanged {
                WidgetCenter.shared.reloadAllTimelines()
            }
            if controlsChanged {
                ControlCenter.shared.reloadControls(ofKind: RafeControlKind.water250)
                ControlCenter.shared.reloadControls(ofKind: RafeControlKind.water500)
            }
        }
    }

    /// Mirrors the same day into the shared snapshot the Medium and Large
    /// widgets read. The app is the only writer; the widget only reads.
    private static func publishSharedSnapshot(today: [Meal], target: DailyTarget?,
                                              waterMl: Double, waterGoalMl: Double) -> Bool {
        let previous = RafeWidgetSnapshot.load()
        let published = RafeWidgetSnapshot.publish(
            consumedKcal: Int(today.reduce(0.0) { $0 + $1.calories }.rounded()),
            kcalGoal: Int((target?.estimatedCalories ?? 0).rounded()),
            waterMl: Int(max(waterMl, 0).rounded()),
            waterGoal: Int(max(waterGoalMl, 0).rounded()),
            protein: Int(today.reduce(0.0) { $0 + $1.proteinGrams }.rounded()),
            proteinGoal: Int((target?.proteinTargetGrams ?? 0).rounded()),
            carbs: Int(today.reduce(0.0) { $0 + $1.carbohydrateGrams }.rounded()),
            carbsGoal: Int((target?.carbohydrateTargetGrams ?? 0).rounded()),
            fat: Int(today.reduce(0.0) { $0 + $1.fatGrams }.rounded()),
            fatGoal: Int((target?.fatTargetGrams ?? 0).rounded()),
            meals: today.reversed().map {
                WidgetMeal(name: $0.title, kcal: Int($0.calories.rounded()))
            },
            themeRaw: ThemeStore.shared.selectedThemeID.rawValue
        )
        return !previous.hasSamePublishedValues(as: published)
    }

    @MainActor
    @discardableResult
    static func consumePending(into context: ModelContext) -> Bool {
        let logs = RafeWidgetKit.pending()
        guard !logs.isEmpty else { return false }
        let existingIDs = Set((try? context.fetch(FetchDescriptor<Meal>()))?.map(\.id) ?? [])
        var handled = existingIDs
        let repository = MealRepository(modelContext: context)
        for pending in logs where !handled.contains(pending.id) {
            let type: MealType
            switch pending.type.lowercased() {
            case "breakfast": type = .breakfast
            case "lunch": type = .lunch
            case "dinner": type = .dinner
            default: type = .snack
            }
            let meal = Meal(
                id: pending.id,
                createdAt: pending.date,
                mealType: type,
                title: pending.name,
                calories: pending.kcal,
                proteinGrams: pending.p,
                carbohydrateGrams: pending.c,
                fatGrams: pending.f,
                source: .saved,
                notes: pending.grams.map { "\(Int($0)) g" }
            )
            do {
                try repository.add(meal)
                handled.insert(pending.id)
            } catch {
                return false
            }
        }
        RafeWidgetKit.clearPending()
        return true
    }

    /// Control Center / Siri water adds queued in the App Group → real WaterLog rows.
    /// Uses the queued UUID as the row id, so a repeated drain can never double-count.
    @MainActor
    @discardableResult
    static func consumePendingWater(into context: ModelContext) -> Bool {
        let items = RafeControlStore.pendingWater()
        guard !items.isEmpty else { return false }
        let existing = Set((try? context.fetch(FetchDescriptor<WaterLog>()))?.map(\.id) ?? [])
        var handled = Set<UUID>()
        for item in items {
            handled.insert(item.id)
            guard !existing.contains(item.id), item.milliliters > 0 else { continue }
            let log = WaterLog(amountMilliliters: Double(item.milliliters), loggedAt: item.date)
            log.id = item.id
            context.insert(log)
        }
        do {
            if context.hasChanges { try context.save() } // ModelContext.didSave → iCloud Drive sync runs as usual
        } catch {
            context.rollback()
            return false // keep the queue; retry on next activation
        }
        RafeControlStore.removePendingWater(ids: handled)
        return true
    }
}


extension Notification.Name {
    /// Widget deep link arrived: add water through the existing store.
    /// The notification object is the requested amount in millilitres.
    static let rafeWidgetAddWater = Notification.Name("rafeWidgetAddWater")
    /// A theme change is enough to re-publish the widget snapshot.
    static let rafeWidgetRepublish = Notification.Name("rafeWidgetRepublish")
    /// Queued Control Center / Siri water has landed in SwiftData.
    static let rafeWaterChanged = Notification.Name("rafeWaterChanged")
}
