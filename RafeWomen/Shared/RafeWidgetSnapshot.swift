// MIRROR COPY — keep byte-identical to its twin (Shared/ vs RafeWidget/).

import Foundation

struct RafeGardenSnapshot: Codable, Equatable {
    var dayKey: String = ""
    var loggedKcal: Double = 0
    var targetKcal: Double = 0
    var pL: Double = 0
    var pG: Double = 0
    var cL: Double = 0
    var cG: Double = 0
    var fL: Double = 0
    var fG: Double = 0
    var water: Int = 0
    var waterGoal: Int = 8
    var waterMilliliters: Double? = nil
    var waterGoalMilliliters: Double? = nil
    var stems: [StemSnap] = []
    var weekFlowers: [Bool] = Array(repeating: false, count: 7)
    var cycleDay: Int? = nil
    var phaseName: String? = nil
    var topRoot: RootSnap? = nil
    var loggedToday: Bool = false
    var premium: Bool = false

    struct StemSnap: Codable, Identifiable, Equatable {
        var id: UUID
        var name: String
        var time: String
        var kcal: Double
    }

    struct RootSnap: Codable, Equatable {
        var name: String
        var kcal: Double
        var portionLabel: String
        var grams: Double?
        var p: Double
        var c: Double
        var f: Double
    }
}

enum RafeWidgetKit {
    static let group = "group.com.mustafanabil.rafe.shared"
    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func dayKey() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    static var waterKey: String { "rafe.water.\(dayKey())" }

    static func load() -> RafeGardenSnapshot {
        guard let data = defaults.data(forKey: "rafe.widget.snapshot"),
              let snapshot = try? JSONDecoder().decode(RafeGardenSnapshot.self, from: data) else {
            return .init()
        }
        guard snapshot.dayKey == dayKey() else {
            var fresh = RafeGardenSnapshot()
            fresh.premium = snapshot.premium
            return fresh
        }
        return snapshot
    }

    @discardableResult
    static func save(_ snapshot: RafeGardenSnapshot) -> Bool {
        guard load() != snapshot,
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: "rafe.widget.snapshot")
        return true
    }

    static func water() -> Int { defaults.integer(forKey: waterKey) }

    struct PendingLog: Codable {
        var id: UUID
        var name: String
        var type: String
        var date: Date
        var kcal: Double
        var p: Double
        var c: Double
        var f: Double
        var grams: Double?
    }

    static func pending() -> [PendingLog] {
        guard let data = defaults.data(forKey: "rafe.widget.pending"),
              let logs = try? JSONDecoder().decode([PendingLog].self, from: data) else { return [] }
        return logs
    }

    static func appendPending(_ log: PendingLog) {
        var logs = pending()
        logs.append(log)
        defaults.set(try? JSONEncoder().encode(logs), forKey: "rafe.widget.pending")
    }

    static func clearPending() { defaults.removeObject(forKey: "rafe.widget.pending") }

    static func mealType(byHour date: Date = .init()) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case ..<11: "breakfast"
        case ..<17: "lunch"
        case ..<22: "dinner"
        default: "snack"
        }
    }
}
