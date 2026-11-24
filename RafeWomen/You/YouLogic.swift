import SwiftUI

// CONFLICT REPORT · reused:[bmr,multiplier] · renamed:[target→youTarget, WeightEntry→YouLogic.WeightEntry] · added:[computedTarget,displayName,currentWeight,logWeight,resetAll,resetStageData,avatarData,weights,clinicianTarget,remindersEnabled,reminderTimes,appleID,rafeReset] · viewLocal:[Features/Profile/ProfileView.swift:27 target]
enum YouLogic {
    struct WeightEntry: Codable, Identifiable {
        let id: UUID
        let date: Date
        let kg: Double

        init(kg: Double, date: Date = .init()) {
            self.id = UUID()
            self.date = date
            self.kg = kg
        }
    }

    static func displayName(_ s: RafeOnboardingData) -> String {
        let n = s.name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Friend" : n
    }

    static func stageTitle(_ stage: RafeOnboardingData.Stage?, week: Double = 12) -> String {
        switch stage {
        case .normal: "Everyday balance"
        case .cycle: "Cycle-aware"
        case .pregnant: "Pregnancy · wk \(Int(week))"
        case .breast: "Nursing"
        case nil: "Choose your season"
        }
    }

    static func goalName(
        _ goal: Int?,
        stage: LifeStage = .normal,
        babyAgeWeeks: Int? = nil
    ) -> String {
        switch RafeGoalPolicy.normalizedGoalValue(goal, for: stage, babyAgeWeeks: babyAgeWeeks) {
        case -400: "Lose weight"
        case 0: "Maintain"
        case 200: "Gain"
        default: "—"
        }
    }

    static func lifeStage(_ stage: RafeOnboardingData.Stage?, fallback: LifeStage = .normal) -> LifeStage {
        guard let stage else { return fallback }
        switch stage {
        case .normal: return LifeStage.normal
        case .cycle: return LifeStage.cycle
        case .pregnant: return LifeStage.pregnant
        case .breast: return LifeStage.breastfeeding
        }
    }

    static func liveSnapshot(from data: RafeOnboardingData,
                             fallback: WomanProfileSnapshot) -> WomanProfileSnapshot {
        DailyTargetService.snapshot(from: data, fallback: fallback)
    }

    static func target(age: Double, height: Double, weight: Double,
                       activity: Int, goal: Int?, clinician: Int?) -> Int {
        var snapshot = DailyTargetService.defaultProfileSnapshot
        snapshot.age = Int(age.rounded())
        snapshot.heightCentimeters = height
        snapshot.currentWeightKilograms = weight
        snapshot.activityLevel = ActivityLevel.allCases[min(max(activity, 0), ActivityLevel.allCases.count - 1)]
        snapshot.nutritionGoal = RafeGoalPolicy.goal(for: goal) ?? .maintainHealth
        snapshot.clinicianProvidedTarget = clinician.map(Double.init)
        return Int(DailyTargetService.target(for: snapshot).estimatedCalories.rounded())
    }

    static func computedTarget(_ s: RafeOnboardingData) -> Int {
        Int(DailyTargetService.target(for: s).estimatedCalories.rounded())
    }

    static func youTarget(_ s: RafeOnboardingData, fallback: WomanProfileSnapshot? = nil) -> Int {
        Int(DailyTargetService.target(for: s, fallback: fallback).estimatedCalories.rounded())
    }

    static func currentWeight(_ s: RafeOnboardingData) -> Double {
        WeightStore.shared.entries.last?.kg ?? s.weight
    }

    static func logWeight(_ s: RafeOnboardingData, _ kg: Double) {
        guard WeightStore.shared.log(kg) != nil else { return }
        s.weight = kg
        s.persist()
    }

    static func resetStageData(_ s: RafeOnboardingData) {
        s.stage = nil
        s.cycleStart = nil
        s.week = 0
        s.babyAge = ""
        s.feed = ""
        s.clinicianTarget = nil
        s.persist()
        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
    }

    static func resetAll(_ s: RafeOnboardingData) {
        s.avatarData = nil
        s.avatarStyle = nil
        WeightStore.shared.clear()
        s.legacyWeightsForMigration = []
        s.clinicianTarget = nil
        s.remindersEnabled = false
        s.reminderTimes = []
        s.appleID = nil
        s.name = ""
        s.age = 29
        s.height = 165
        s.weight = 64
        s.activity = 0
        s.goal = nil
        resetStageData(s)
        UserDefaults.standard.removeObject(forKey: "rafe.onboarding.v2.snapshot")
        NotificationCenter.default.post(name: .rafeReset, object: nil)
    }
}

extension Notification.Name {
    static let rafeReset = Notification.Name("rafeReset")
    static let rafeProfileChanged = Notification.Name("rafeProfileChanged")
}
