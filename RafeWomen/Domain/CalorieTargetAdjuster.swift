//
//  CalorieTargetAdjuster.swift
//  RafeWomen
//
//  Stage-aware daily target adjustment on top of the user's maintenance
//  target. All numbers come from LifeStageClinicalConfig. Guardrails:
//  no weight-loss deficit during pregnancy; while nursing, no deficit in
//  the first weeks after birth, never more than a gentle maximum, and
//  never below the nursing floor.
//

import Foundation

struct CalorieTargetAdjuster {

    enum NoteKey {
        static let normal = "normal"
        static let cycle = "cycle"
        static let pregnancyFirstTrimester = "pregnancyFirstTrimester"
        static let pregnancySecondTrimester = "pregnancySecondTrimester"
        static let pregnancyThirdTrimester = "pregnancyThirdTrimester"
        static let nursing = "nursing"
        static let nursingWithDeficit = "nursingWithDeficit"
        static let nursingAtFloor = "nursingAtFloor"
    }

    /// Adjusts a maintenance target for the current life stage.
    ///
    /// - Parameters:
    ///   - baseTarget: the user's maintenance target in kcal.
    ///   - goalDeficit: the deficit the user's weight-loss goal would
    ///     apply outside pregnancy and nursing; 0 otherwise.
    ///   - stage: the active life stage.
    ///   - trimester: current pregnancy trimester when pregnant.
    ///   - babyAgeWeeks: baby's age in weeks when nursing.
    /// - Returns: the adjusted total, the stage extra applied (net of
    ///   any deficit), and a note key for explanation copy.
    func adjust(
        baseTarget: Int,
        goalDeficit: Int,
        stage: LifeStage,
        trimester: PregnancyTrimester?,
        babyAgeWeeks: Int?
    ) -> (total: Int, extra: Int, noteKey: String) {
        switch stage {
        case .normal:
            return (baseTarget, 0, NoteKey.normal)
        case .cycle:
            return (baseTarget, 0, NoteKey.cycle)
        case .pregnant:
            // Weight loss never applies during pregnancy.
            let trimesterValue = trimester ?? .first
            let extra = LifeStageClinicalConfig.Calories.pregnancyAdditionalCalories(for: trimesterValue)
            return (baseTarget + extra, extra, pregnancyNoteKey(for: trimesterValue))
        case .breastfeeding:
            let addition = LifeStageClinicalConfig.Calories.nursingAdditionalCalories
            let weeks = babyAgeWeeks ?? 0
            let deficitAllowed = weeks >= LifeStageClinicalConfig.Guardrails.nursingNoDeficitWeeks
            let allowedDeficit = deficitAllowed
                ? min(max(goalDeficit, 0), LifeStageClinicalConfig.Guardrails.nursingMaxDeficitKcal)
                : 0
            let beforeFloor = baseTarget + addition - allowedDeficit
            let floor = LifeStageClinicalConfig.Guardrails.nursingFloorKcal
            if beforeFloor < floor {
                return (floor, floor - baseTarget, NoteKey.nursingAtFloor)
            }
            let noteKey = allowedDeficit > 0 ? NoteKey.nursingWithDeficit : NoteKey.nursing
            return (beforeFloor, addition - allowedDeficit, noteKey)
        }
    }

    private func pregnancyNoteKey(for trimester: PregnancyTrimester) -> String {
        switch trimester {
        case .first: return NoteKey.pregnancyFirstTrimester
        case .second: return NoteKey.pregnancySecondTrimester
        case .third: return NoteKey.pregnancyThirdTrimester
        }
    }
}
