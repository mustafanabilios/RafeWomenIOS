import AppIntents
import Foundation
import WidgetKit

// Shared by RafeWomen (app) and RafeWidget (extension). Keep it free of app-only types.

enum RafeControlKind {
    static let water250 = "com.mustafanabil.rafe.control.water250"
    static let water500 = "com.mustafanabil.rafe.control.water500"
    static let addMeal = "com.mustafanabil.rafe.control.addMeal"
    static let cameraMeal = "com.mustafanabil.rafe.control.cameraMeal"
    static let logWeight = "com.mustafanabil.rafe.control.logWeight"
    static let talkToLog = "com.mustafanabil.rafe.control.talkToLog"
}

extension Notification.Name {
    static let rafeControlWaterQueued = Notification.Name("rafeControlWaterQueued")
    static let rafeControlRoute = Notification.Name("rafeControlRoute")
}

struct RafePendingWater: Codable, Equatable {
    var id: UUID
    var milliliters: Int
    var date: Date
}

enum RafeControlStore {
    static let pendingWaterKey = "rafe.control.pendingWater.v1"
    static let pendingRouteKey = "rafe.control.pendingRoute.v1"
    static let pendingRouteDateKey = "rafe.control.pendingRouteDate.v1"
    private static let lock = NSLock()
    private static var defaults: UserDefaults { RafeWidgetKit.defaults }

    // MARK: Water queue (the extension appends, the app drains into SwiftData)

    static func pendingWater() -> [RafePendingWater] {
        guard let data = defaults.data(forKey: pendingWaterKey),
              let items = try? JSONDecoder().decode([RafePendingWater].self, from: data) else { return [] }
        return items
    }

    static func pendingWaterToday(now: Date = .now) -> Int {
        pendingWater().filter { Calendar.current.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + max($1.milliliters, 0) }
    }

    /// Queues one add and bumps both widget snapshots optimistically. Returns today's ml.
    @discardableResult
    static func enqueueWater(_ milliliters: Int, at date: Date = .now) -> Int {
        lock.lock(); defer { lock.unlock() }
        let amount = min(max(milliliters, 1), 2000)
        var items = pendingWater()
        guard items.count < 64 else { return currentWaterToday() } // runaway guard
        items.append(RafePendingWater(id: UUID(), milliliters: amount, date: date))
        save(items)
        bumpSnapshots(by: amount, at: date)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadControls(ofKind: RafeControlKind.water250)
        ControlCenter.shared.reloadControls(ofKind: RafeControlKind.water500)
        return currentWaterToday()
    }

    /// The app calls this after saving the drained entries. Only removes what it handled,
    /// so a tap that lands mid-drain is never lost.
    static func removePendingWater(ids: Set<UUID>) {
        lock.lock(); defer { lock.unlock() }
        let remaining = pendingWater().filter { !ids.contains($0.id) }
        if remaining.isEmpty { defaults.removeObject(forKey: pendingWaterKey) } else { save(remaining) }
    }

    static func currentWaterToday() -> Int {
        let s = RafeWidgetKit.load() // already resets on a new day
        let ml = s.waterMilliliters ?? Double(s.water) * 250
        return ml.isFinite ? max(Int(ml.rounded()), 0) : 0
    }

    static func waterGoal() -> Int {
        let raw = rawGarden()
        let goal = raw?.waterGoalMilliliters ?? Double(raw?.waterGoal ?? 8) * 250
        return goal.isFinite ? max(Int(goal.rounded()), 250) : 2000
    }

    private static func save(_ items: [RafePendingWater]) {
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: pendingWaterKey) }
    }

    private static func rawGarden() -> RafeGardenSnapshot? {
        guard let data = defaults.data(forKey: "rafe.widget.snapshot") else { return nil }
        return try? JSONDecoder().decode(RafeGardenSnapshot.self, from: data)
    }

    private static func bumpSnapshots(by amount: Int, at date: Date) {
        // Garden snapshot (Small + accessory widgets, control value)
        var garden = RafeWidgetKit.load()
        let today = RafeWidgetKit.dayKey()
        if garden.dayKey != today, let raw = rawGarden() { // new day: keep the goals only
            garden.dayKey = today
            garden.waterGoal = raw.waterGoal
            garden.waterGoalMilliliters = raw.waterGoalMilliliters
            garden.targetKcal = raw.targetKcal
            garden.pG = raw.pG; garden.cG = raw.cG; garden.fG = raw.fG
        }
        let current = garden.waterMilliliters ?? Double(garden.water) * 250
        let next = max(current.isFinite ? current : 0, 0) + Double(amount)
        garden.waterMilliliters = next
        garden.water = Int((next / 250).rounded())
        RafeWidgetKit.save(garden)

        // v1 snapshot (Medium + Large widgets)
        var v1 = RafeWidgetSnapshot.load()
        if !Calendar.current.isDate(v1.updated, inSameDayAs: date) {
            var fresh = RafeWidgetSnapshot()
            fresh.kcalGoal = v1.kcalGoal; fresh.waterGoal = v1.waterGoal
            fresh.proteinGoal = v1.proteinGoal; fresh.carbsGoal = v1.carbsGoal; fresh.fatGoal = v1.fatGoal
            fresh.themeRaw = v1.themeRaw
            v1 = fresh
        }
        v1.waterMl = max(v1.waterMl, 0) + amount
        v1.updated = date
        if let data = try? JSONEncoder().encode(v1) {
            RafeWidgetShared.defaults.set(data, forKey: RafeWidgetShared.snapshotKey)
        }
    }

    // MARK: Route inbox (an open-app intent writes, RootView takes)

    static func submitRoute(_ url: URL) {
        defaults.set(url.absoluteString, forKey: pendingRouteKey)
        defaults.set(Date().timeIntervalSince1970, forKey: pendingRouteDateKey)
        NotificationCenter.default.post(name: .rafeControlRoute, object: nil)
    }

    static func takeRoute(maxAge: TimeInterval = 120) -> URL? {
        guard let raw = defaults.string(forKey: pendingRouteKey) else { return nil }
        let stamp = defaults.double(forKey: pendingRouteDateKey)
        defaults.removeObject(forKey: pendingRouteKey)
        defaults.removeObject(forKey: pendingRouteDateKey)
        guard Date().timeIntervalSince1970 - stamp <= maxAge else { return nil } // never replay a stale tap
        return URL(string: raw)
    }
}

// MARK: - Intents

/// Background intent: runs in the widget extension from Control Center and never opens the app.
struct RafeAddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Add water"
    static let description = IntentDescription("Adds water to today in Rafe without opening the app.")
    static let isDiscoverable = true

    @Parameter(title: "Amount (ml)", default: 250)
    var milliliters: Int

    init() {}
    init(milliliters: Int) { self.milliliters = milliliters }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let added = min(max(milliliters, 1), 2000)
        let total = RafeControlStore.enqueueWater(added)
        await MainActor.run {
            NotificationCenter.default.post(name: .rafeControlWaterQueued, object: nil)
        }
        return .result(dialog: "Added \(added) ml. \(total) ml today.")
    }
}

enum RafeScreen: String, AppEnum {
    case addMeal, cameraMeal, logWeight, talkToLog

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Rafe screen"
    static let caseDisplayRepresentations: [RafeScreen: DisplayRepresentation] = [
        .addMeal: "Add meal",
        .cameraMeal: "Add meal by camera",
        .logWeight: "Log weight",
        .talkToLog: "Talk to log"
    ]

    var route: URL {
        let raw: String
        switch self {
        case .addMeal: raw = "rafe://meal/add"
        case .cameraMeal: raw = "rafe://meal/add?camera=1"
        case .logWeight: raw = "rafe://weight/log"
        case .talkToLog: raw = "rafe://meal/add?talk=1"
        }
        return URL(string: raw) ?? URL(fileURLWithPath: "/")
    }
}

/// Opens the app (OpenIntent), so perform() runs in the app process.
struct RafeOpenScreenIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open in Rafe"
    static let description = IntentDescription("Opens Rafe on Add meal, Talk to log, the meal camera or Log weight.")

    @Parameter(title: "Screen")
    var target: RafeScreen

    init() {}
    init(_ target: RafeScreen) { self.target = target }

    @MainActor
    func perform() async throws -> some IntentResult {
        RafeControlStore.submitRoute(target.route)
        return .result()
    }
}
