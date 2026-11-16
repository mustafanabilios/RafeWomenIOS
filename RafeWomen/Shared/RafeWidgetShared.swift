// ============================================================================
// FILE 1 of 2 — RafeWidgetShared.swift
// Add to BOTH targets: RafeWomen (app) AND RafeWidget (extension).
// Single source of truth: the APP publishes a snapshot; the WIDGET only reads.
// No store is duplicated, no force-unwraps, every decode is guarded.
// ============================================================================
import Foundation
import WidgetKit

enum RafeWidgetShared {
    static let appGroup = "group.com.mustafanabil.rafe.shared"
    static let snapshotKey = "rafe.widget.snapshot.v1"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
}

struct WidgetMeal: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var kcal: Int
}

struct RafeWidgetSnapshot: Codable, Equatable {
    var consumedKcal: Int = 0
    var kcalGoal: Int = 1441
    var waterMl: Int = 0
    var waterGoal: Int = 2000
    var protein: Int = 0;  var proteinGoal: Int = 90
    var carbs: Int = 0;    var carbsGoal: Int = 162
    var fat: Int = 0;      var fatGoal: Int = 48
    var meals: [WidgetMeal] = []
    var themeRaw: String = "meadowLinen"
    var updated: Date = .distantPast

    static let fallback = RafeWidgetSnapshot()

    /// Widget-side read. Never throws, never crashes.
    static func load() -> RafeWidgetSnapshot {
        guard let data = RafeWidgetShared.defaults.data(forKey: RafeWidgetShared.snapshotKey),
              let snap = try? JSONDecoder().decode(RafeWidgetSnapshot.self, from: data)
        else { return .fallback }
        return snap
    }

    /// App-side write. Call after any meal / water / theme mutation and on
    /// scenePhase == .active; the app reloads timelines only when values change.
    @discardableResult
    static func publish(consumedKcal: Int, kcalGoal: Int,
                        waterMl: Int, waterGoal: Int,
                        protein: Int, proteinGoal: Int,
                        carbs: Int, carbsGoal: Int,
                        fat: Int, fatGoal: Int,
                        meals: [WidgetMeal], themeRaw: String) -> RafeWidgetSnapshot {
        var s = RafeWidgetSnapshot()
        s.consumedKcal = max(0, consumedKcal); s.kcalGoal = max(1, kcalGoal)
        s.waterMl = max(0, waterMl);         s.waterGoal = max(1, waterGoal)
        s.protein = max(0, protein);         s.proteinGoal = max(1, proteinGoal)
        s.carbs = max(0, carbs);             s.carbsGoal = max(1, carbsGoal)
        s.fat = max(0, fat);                 s.fatGoal = max(1, fatGoal)
        s.meals = meals; s.themeRaw = themeRaw
        let current = load()
        guard !current.hasSamePublishedValues(as: s) else { return current }
        s.updated = .now
        guard let data = try? JSONEncoder().encode(s) else { return current }
        RafeWidgetShared.defaults.set(data, forKey: RafeWidgetShared.snapshotKey)
        return s
    }

    var consumedFraction: Double { min(1, max(0, Double(consumedKcal) / Double(kcalGoal))) }
    var consumedPercent: Int { Int((consumedFraction * 100).rounded()) }
    var waterFraction: Double { min(1, max(0, Double(waterMl) / Double(waterGoal))) }

    func hasSamePublishedValues(as other: RafeWidgetSnapshot) -> Bool {
        consumedKcal == other.consumedKcal && kcalGoal == other.kcalGoal &&
        waterMl == other.waterMl && waterGoal == other.waterGoal &&
        protein == other.protein && proteinGoal == other.proteinGoal &&
        carbs == other.carbs && carbsGoal == other.carbsGoal &&
        fat == other.fat && fatGoal == other.fatGoal &&
        meals.count == other.meals.count &&
        meals.elementsEqual(other.meals, by: { $0.name == $1.name && $0.kcal == $1.kcal }) &&
        themeRaw == other.themeRaw
    }
}

/// Deep-link routes (widget never writes data → zero crash surface).
enum RafeWidgetRoute {
    static var addMeal: URL { URL(string: "rafe://meal/add") ?? URL(fileURLWithPath: "/") }
    static func addWater(_ ml: Int) -> URL {
        URL(string: "rafe://water/add?ml=\(ml)") ?? URL(fileURLWithPath: "/")
    }
}
