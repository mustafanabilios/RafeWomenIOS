//
//  WaterLog.swift
//  RafeWomen
//
//  A single hydration entry plus the gentle, stage-aware daily water
//  goal. Educational guidance only — never a medical prescription.
//

import Foundation
import SwiftData

@Model
final class WaterLog {

    // Defaults keep every attribute CloudKit-syncable (SwiftData iCloud
    // sync requires optional or defaulted attributes).
    var id: UUID = UUID()
    var amountMilliliters: Double = 0
    var loggedAt: Date = Date.now

    init(amountMilliliters: Double, loggedAt: Date = .now) {
        self.id = UUID()
        self.amountMilliliters = amountMilliliters
        self.loggedAt = loggedAt
    }
}

// MARK: - Daily goal

/// Gentle daily water goals by life stage, in millilitres. Conservative
/// by design and framed as educational guidance.
enum HydrationGoal {

    static func milliliters(for stage: LifeStage) -> Double {
        switch stage {
        case .normal, .cycle:
            return 2000
        case .pregnant:
            return 2300
        case .breastfeeding:
            return 2700
        }
    }

    /// A short, stage-aware supporting line shown under the goal.
    static func note(for stage: LifeStage) -> String {
        switch stage {
        case .normal:
            return "A gentle daily aim for everyday balance."
        case .cycle:
            return "Steady sips support you across your cycle."
        case .pregnant:
            return "Pregnancy gently raises your fluid needs."
        case .breastfeeding:
            return "Feeding raises your fluid needs — keep a bottle nearby."
        }
    }
}
