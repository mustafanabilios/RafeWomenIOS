//
//  DailyTarget.swift
//  RafeWomen
//
//  The energy and macro target for a single day. The calculation
//  version is stored alongside the numbers so future formula changes
//  never silently rewrite historical records.
//

import Foundation

struct DailyTarget: Equatable {
    var date: Date
    var estimatedCalories: Double
    var minimumCalories: Double?
    var proteinTargetGrams: Double
    var carbohydrateTargetGrams: Double
    var fatTargetGrams: Double
    var activeLifeStage: LifeStage
    var explanation: String
    /// Always true for computed targets; a clinician-provided value is
    /// surfaced through the explanation instead of pretending precision.
    var isEducationalEstimate: Bool
    var calculationVersion: String
}
