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

    static func goalName(_ goal: Int?) -> String {
        switch goal {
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
        var snapshot = fallback
        snapshot.activeLifeStage = lifeStage(data.stage, fallback: fallback.activeLifeStage)
        snapshot.age = Int(data.age.rounded())
        snapshot.heightCentimeters = data.height
        snapshot.currentWeightKilograms = currentWeight(data)
        snapshot.activityLevel = ActivityLevel.allCases[min(max(data.activity, 0), ActivityLevel.allCases.count - 1)]
        switch data.goal {
        case .some(-400): snapshot.nutritionGoal = .loseWeight
        case .some(200): snapshot.nutritionGoal = .gainMuscle
        default: snapshot.nutritionGoal = .maintainHealth
        }
        if data.stage == .cycle, let cycleStart = data.cycleStart {
            snapshot.lastPeriodStartDate = cycleStart
        }
        if data.stage == .pregnant { snapshot.pregnancyWeek = Int(data.week.rounded()) }
        if data.stage == .breast {
            switch data.babyAge {
            case "0–6 m": snapshot.babyAgeMonths = 3
            case "6–12 m": snapshot.babyAgeMonths = 9
            default: snapshot.babyAgeMonths = 15
            }
            switch data.feed {
            case "Breast": snapshot.breastfeedingMode = .exclusive
            case "Formula": snapshot.breastfeedingMode = .supplementing
            default: snapshot.breastfeedingMode = .combination
            }
        }
        snapshot.clinicianProvidedTarget = data.clinicianTarget.map(Double.init)
        return snapshot
    }

    static func target(age: Double, height: Double, weight: Double,
                                              activity: Int, goal: Int?, clinician: Int?) -> Int {
        let mult = [1.2, 1.375, 1.55, 1.725][min(max(activity, 0), 3)]
        let bmr = 10 * weight + 6.25 * height - 5 * age - 161
        return clinician ?? Int((bmr * mult + Double(goal ?? 0)).rounded())
    }

    static func computedTarget(_ s: RafeOnboardingData) -> Int {
        target(age: s.age, height: s.height, weight: s.weight,
               activity: s.activity, goal: s.goal, clinician: nil)
    }

    static func youTarget(_ s: RafeOnboardingData) -> Int {
        s.clinicianTarget ?? computedTarget(s)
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
