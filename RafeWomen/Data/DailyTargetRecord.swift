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

    var id: UUID
    var date: Date
    var estimatedCalories: Double
    var minimumCalories: Double?
    var proteinTargetGrams: Double
    var carbohydrateTargetGrams: Double
    var fatTargetGrams: Double

    private var activeLifeStageRaw: String
    var explanation: String
    var isEducationalEstimate: Bool
    var calculationVersion: String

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
