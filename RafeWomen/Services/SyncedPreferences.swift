//
//  SyncedPreferences.swift
//  RafeWomen
//
//  Small preferences that live in UserDefaults but belong to the person,
//  not the phone: theme, appearance, water goal, the first-meal plant, the
//  seed date and the "already seen" flags. They travel as ONE record
//  ("prefs|app-v1") in the private iCloud sync file, so a reinstall or a
//  new iPhone gets them back. Allow-list only; nothing else is copied.
//

import Foundation

enum SyncedPreferences {
    static let keys: [String] = [
        "appearance",
        "rafe.selectedTheme.v1",
        "rafe.water.dailyGoalMilliliters",
        "rafe.talk.companionVoice",
        "rafe.growth.plantedAt",
        "rafe.growth.firstMealTitle",
        "rafe.growth.enabled",
        "rafe.growth.dropPlayed",
        "rafe.seed.start",
        "rafe.seed.ceremonyPlanted",
        "rafe.seed.harvestShown",
        "rafe.seed.harvestChoice",
        "rafe.story.seen",
        "rafe.hasFirstBloom",
        "rafe.paywall.firstBloomShown",
        "rafe.whatsNew.lastSeenCatalogID",
        "rafe.bloom.time"
    ]

    private enum Value: Codable, Equatable {
        case bool(Bool), int(Int), double(Double), string(String), date(Date), data(Data)

        init?(_ object: Any) {
            switch object {
            case let number as NSNumber:
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    self = .bool(number.boolValue)
                } else if CFNumberIsFloatType(number as CFNumber) {
                    self = .double(number.doubleValue)
                } else {
                    self = .int(number.intValue)
                }
            case let string as String: self = .string(string)
            case let date as Date: self = .date(date)
            case let data as Data: self = .data(data)
            default: return nil
            }
        }

        var object: Any {
            switch self {
            case .bool(let value): return value
            case .int(let value): return value
            case .double(let value): return value
            case .string(let value): return value
            case .date(let value): return value
            case .data(let value): return value
            }
        }
    }

    /// Stable JSON (sorted keys), so the sync digest only changes when a
    /// value really changes.
    static func snapshotData(defaults: UserDefaults = .standard) -> Data? {
        var values: [String: Value] = [:]
        for key in keys {
            guard let object = defaults.object(forKey: key), let value = Value(object) else { continue }
            values[key] = value
        }
        guard !values.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(values)
    }

    static func apply(_ payload: Data, defaults: UserDefaults = .standard) {
        guard let values = try? JSONDecoder().decode([String: Value].self, from: payload) else { return }
        let allowed = Set(keys)
        var changed = false
        for (key, value) in values where allowed.contains(key) {
            if let current = defaults.object(forKey: key), Value(current) == value { continue }
            defaults.set(value.object, forKey: key)
            changed = true
        }
        guard changed else { return }
        GrowthPlantStore.shared.reloadFromDefaults()
        // ThemeStore re-reads (and re-validates) the selected theme on this.
        NotificationCenter.default.post(name: .rafeEarnedThemesChanged, object: nil)
    }
}
