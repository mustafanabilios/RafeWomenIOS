//
//  WeightEntry.swift
//  RafeWomen
//
//  A single timestamped weight check-in. Entries are stored locally (and
//  sync through iCloud when enabled) and feed the simple trend sparkline
//  on the Profile screen. Educational framing only — Rafe never draws
//  medical conclusions from weight.
//

import Foundation
import SwiftData

@Model
final class WeightEntry {

    // Defaults keep every attribute CloudKit-syncable (SwiftData iCloud
    // sync requires optional or defaulted attributes).
    var id: UUID = UUID()
    var weightKilograms: Double = 0
    var loggedAt: Date = Date.now

    init(weightKilograms: Double, loggedAt: Date = .now) {
        self.weightKilograms = weightKilograms
        self.loggedAt = loggedAt
    }
}
