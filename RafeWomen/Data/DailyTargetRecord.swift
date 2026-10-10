//
//  DailyTargetRecord.swift
//  RafeWomen
//
//  Persistence record for a computed daily target. The calculation
//  version travels with the numbers so future formula changes never
//  silently rewrite historical records.
//

import Foundation
import SwiftData

@Model
final class DailyTargetRecord {

    // Defaults keep every attribute CloudKit-syncable (SwiftData iCloud
    // sync requires optional or defaulted attributes).
    var id: UUID = UUID()
    var date: Date = Date.now
    var estimatedCalories: Double = 0
    var minimumCalories: Double?
    var proteinTargetGrams: Double = 0
    var carbohydrateTargetGrams: Double = 0
    var fatTargetGrams: Double = 0

    private var activeLifeStageRaw: String = LifeStage.normal.rawValue
    var explanation: String = ""
    var isEducationalEstimate: Bool = true
    var calculationVersion: String = "1"

    init(target: DailyTarget) {
        self.id = UUID()
        self.date = target.date
        self.estimatedCalories = target.estimatedCalories
        self.minimumCalories = target.minimumCalories
        self.proteinTargetGrams = target.proteinTargetGrams
        self.carbohydrateTargetGrams = target.carbohydrateTargetGrams
        self.fatTargetGrams = target.fatTargetGrams
        self.activeLifeStageRaw = target.activeLifeStage.rawValue
        self.explanation = target.explanation
        self.isEducationalEstimate = target.isEducationalEstimate
        self.calculationVersion = target.calculationVersion
    }

    var activeLifeStage: LifeStage {
        get { LifeStage(rawValue: activeLifeStageRaw) ?? .normal }
        set { activeLifeStageRaw = newValue.rawValue }
    }

    /// Value view for services and views.
    var asTarget: DailyTarget {
        DailyTarget(
            date: date,
            estimatedCalories: estimatedCalories,
            minimumCalories: minimumCalories,
            proteinTargetGrams: proteinTargetGrams,
            carbohydrateTargetGrams: carbohydrateTargetGrams,
            fatTargetGrams: fatTargetGrams,
            activeLifeStage: activeLifeStage,
            explanation: explanation,
            isEducationalEstimate: isEducationalEstimate,
            calculationVersion: calculationVersion
        )
    }

    /// Refreshes the stored fields from a newly calculated target.
    func apply(_ target: DailyTarget) {
        date = target.date
        estimatedCalories = target.estimatedCalories
        minimumCalories = target.minimumCalories
        proteinTargetGrams = target.proteinTargetGrams
        carbohydrateTargetGrams = target.carbohydrateTargetGrams
        fatTargetGrams = target.fatTargetGrams
        activeLifeStage = target.activeLifeStage
        explanation = target.explanation
        isEducationalEstimate = target.isEducationalEstimate
        calculationVersion = target.calculationVersion
    }
}
