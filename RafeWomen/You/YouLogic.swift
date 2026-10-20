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
        s.weights.last?.kg ?? s.weight
    }

    static func logWeight(_ s: RafeOnboardingData, _ kg: Double) {
        s.weights.append(WeightEntry(kg: kg))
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
    }

    static func resetAll(_ s: RafeOnboardingData) {
        s.avatarData = nil
        s.weights = []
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
}
