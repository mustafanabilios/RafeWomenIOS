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
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let today = meals
            .filter { !$0.isPantryTemplate && Calendar.current.isDateInToday($0.createdAt) }
            .sorted { $0.createdAt > $1.createdAt }
        var snapshot = RafeWidgetSnapshot()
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
        snapshot.water = max(0, Int((waterMilliliters / 250).rounded()))
        snapshot.waterGoal = max(waterGoal, 1)
        snapshot.waterMilliliters = max(waterMilliliters, 0)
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
        RafeWidgetKit.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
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
}
