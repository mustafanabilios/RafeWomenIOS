//
//  WinterTouch.swift
//  RafeWomen
//
//  A quiet seasonal layer for December to February: snow that falls once,
//  settles and stays still. Only snow and the season, never the symbols of
//  any holiday. Off in the southern hemisphere, where those months are
//  summer, and off whenever she turns it off in Appearance.
//

import SwiftUI

enum WinterTouch {
    /// Her switch in You › Appearance. On by default while it is winter.
    static let enabledKey = "rafe.winter.enabled"
    /// The day Home last let the first snow fall, so it falls once a day.
    static let homeSnowDayKey = "rafe.winter.homeSnowDay"

    /// Regions south of the equator, where December to February is summer.
    private static let southernRegions: Set<String> = [
        "AO", "AR", "AU", "BO", "BR", "BW", "CL", "FJ", "FK", "ID", "LS", "MG",
        "MU", "MW", "MZ", "NA", "NC", "NZ", "PE", "PF", "PG", "PY", "RE", "SB",
        "SZ", "TL", "TO", "UY", "VU", "WS", "ZA", "ZM", "ZW"
    ]

    /// December, January or February.
    static func isSeason(_ date: Date = .now, calendar: Calendar = .current) -> Bool {
        let month = calendar.component(.month, from: date)
        return month == 12 || month == 1 || month == 2
    }

    static func isNorthern(region: String? = Locale.current.region?.identifier) -> Bool {
        guard let region, !region.isEmpty else { return true }
        return !southernRegions.contains(region.uppercased())
    }

    /// Winter where she lives, today.
    static var isAvailable: Bool { isSeason() && isNorthern() }

    /// Winter where she lives and her switch is on.
    static func isOn(enabled: Bool) -> Bool { enabled && isAvailable }

    /// A stable number for a calendar day, for "once a day" checks.
    static func dayStamp(_ date: Date = .now, calendar: Calendar = .current) -> Double {
        calendar.startOfDay(for: date).timeIntervalSinceReferenceDate
    }
}

private struct RafeWinterKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the winter touch should show. Set once by the shell.
    var rafeWinter: Bool {
        get { self[RafeWinterKey.self] }
        set { self[RafeWinterKey.self] = newValue }
    }
}
