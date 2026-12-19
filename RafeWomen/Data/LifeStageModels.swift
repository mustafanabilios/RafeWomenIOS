//
//  LifeStageModels.swift
//  RafeWomen
//
//  Persistence models for the life-stage mini-app cards. All attributes
//  carry defaults so the schema stays CloudKit-syncable, mirroring the
//  convention in WomanProfile. Water is intentionally not modelled here:
//  hydration already lives in WaterLog and is reused.
//

import Foundation
import SwiftData

/// A logged period start (start of day) and optional end.
@Model
final class PeriodLog {
    var id: UUID = UUID()
    var startDate: Date = Date.now
    var endDate: Date?
    var source: String = "user"

    init(startDate: Date, endDate: Date? = nil, source: String = "user") {
        self.id = UUID()
        self.startDate = startDate
        self.endDate = endDate
        self.source = source
    }
}

/// Cycle tracking preferences. Defaults match typical averages.
@Model
final class CycleSettings {
    var id: UUID = UUID()
    /// Allowed range 21...45; clamped on read and write.
    var typicalCycleLength: Int = 28
    /// Allowed range 2...10; clamped on read and write.
    var typicalPeriodLength: Int = 5
    var remindersOn: Bool = true
    var healthSyncOn: Bool = false

    init(
        typicalCycleLength: Int = 28,
        typicalPeriodLength: Int = 5,
        remindersOn: Bool = true,
        healthSyncOn: Bool = false
    ) {
        self.id = UUID()
        self.typicalCycleLength = typicalCycleLength
        self.typicalPeriodLength = typicalPeriodLength
        self.remindersOn = remindersOn
        self.healthSyncOn = healthSyncOn
    }
}

/// Pregnancy tracking preferences.
@Model
final class PregnancySettings {
    var id: UUID = UUID()
    var dueDate: Date?
    var weeklyTipsOn: Bool = true
    var healthSyncOn: Bool = false

    init(dueDate: Date? = nil, weeklyTipsOn: Bool = true, healthSyncOn: Bool = false) {
        self.id = UUID()
        self.dueDate = dueDate
        self.weeklyTipsOn = weeklyTipsOn
        self.healthSyncOn = healthSyncOn
    }
}

/// Nursing tracking preferences.
@Model
final class NursingSettings {
    var id: UUID = UUID()
    var babyBirthDate: Date?
    /// Allowed range 4...16; clamped on read and write.
    var waterGoalGlasses: Int = 8
    var remindersOn: Bool = true

    init(babyBirthDate: Date? = nil, waterGoalGlasses: Int = 8, remindersOn: Bool = true) {
        self.id = UUID()
        self.babyBirthDate = babyBirthDate
        self.waterGoalGlasses = waterGoalGlasses
        self.remindersOn = remindersOn
    }
}

enum DailyFlagKind: String, Codable, CaseIterable {
    case prenatalVitamin
    // Cycle mini app: one flow level a day, any number of symptoms.
    case flowSpotting, flowLight, flowMedium, flowHeavy
    case cramps, headache, bloating, cravings, tired, moodLow, moodHappy, acne, tenderBreasts
}

/// A per-day boolean the stage cards toggle (for example, the prenatal
/// vitamin taken today).
@Model
final class DailyFlag {
    var id: UUID = UUID()
    /// Always the start of day for the day the flag belongs to.
    var day: Date = Date.now
    var kindRaw: String = DailyFlagKind.prenatalVitamin.rawValue
    var isOn: Bool = false

    var kind: DailyFlagKind {
        get { DailyFlagKind(rawValue: kindRaw) ?? .prenatalVitamin }
        set { kindRaw = newValue.rawValue }
    }

    init(day: Date, kind: DailyFlagKind = .prenatalVitamin, isOn: Bool = false) {
        self.id = UUID()
        self.day = day
        self.kindRaw = kind.rawValue
        self.isOn = isOn
    }
}
