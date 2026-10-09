//
//  OnboardingModel.swift
//  RafeWomen
//
//  State machine for the onboarding flow. Answers live in a value-type
//  draft; nothing is persisted until the final step, where the profile
//  is written through the repository.
//

import Foundation
import Observation

@Observable
@MainActor
final class OnboardingModel {

    enum Step: Int, CaseIterable {
        case welcome
        case lifeStage
        case bodyData
        case activityAndGoal
        case stageContext
        case clinicianTarget
        case targetExplanation
    }

    private(set) var step: Step = .welcome
    var draft = WomanProfileDraft()

    private let calculator: NutritionCalculating

    init(calculator: NutritionCalculating = VersionedNutritionCalculator()) {
        self.calculator = calculator
    }

    // MARK: - Flow

    /// Stages other than normal get contextual follow-up questions.
    var needsStageContext: Bool {
        draft.lifeStage != .normal && draft.lifeStage != nil
    }

    func advance() {
        guard canContinue else { return }
        switch step {
        case .welcome:
            step = .lifeStage
        case .lifeStage:
            step = .bodyData
        case .bodyData:
            step = .activityAndGoal
        case .activityAndGoal:
            step = needsStageContext ? .stageContext : .clinicianTarget
        case .stageContext:
            step = .clinicianTarget
        case .clinicianTarget:
            step = .targetExplanation
        case .targetExplanation:
            break
        }
    }

    func back() {
        switch step {
        case .lifeStage:
            step = .welcome
        case .bodyData:
            step = .lifeStage
        case .activityAndGoal:
            step = .bodyData
        case .stageContext:
            step = .activityAndGoal
        case .clinicianTarget:
            step = needsStageContext ? .stageContext : .activityAndGoal
        case .targetExplanation, .welcome:
            break
        }
    }

    // MARK: - Validation

    var canContinue: Bool {
        switch step {
        case .welcome:
            return true
        case .lifeStage:
            return draft.lifeStage != nil
        case .bodyData:
            return draft.age != nil && draft.heightCentimeters != nil && draft.currentWeightKilograms != nil
        case .activityAndGoal:
            return draft.activityLevel != nil && draft.nutritionGoal != nil
        case .stageContext:
            if draft.lifeStage == .breastfeeding {
                return draft.breastfeedingMode != nil
            }
            return true
        case .clinicianTarget:
            return draft.usesClinicianTarget ? draft.clinicianProvidedTarget != nil : true
        case .targetExplanation:
            return true
        }
    }

    // MARK: - Target preview

    /// The target shown on the explanation screen, computed live from
    /// the current answers.
    var target: DailyTarget {
        calculator.calculateTarget(for: draft.snapshot(), date: .now)
    }

    // MARK: - Completion

    /// Persists the profile through the repository, marking onboarding
    /// and the target explanation as seen.
    func complete(in repository: ProfileRepository) throws {
        try repository.saveProfile(from: draft)
    }
}
