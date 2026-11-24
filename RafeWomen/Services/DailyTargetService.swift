import Foundation

enum RafeGoalPolicy {
    static func allows(
        _ goal: NutritionGoal,
        for stage: LifeStage,
        babyAgeWeeks: Int? = nil
    ) -> Bool {
        guard goal == .loseWeight else { return true }
        switch stage {
        case .normal, .cycle:
            return true
        case .pregnant:
            return false
        case .breastfeeding:
            guard let babyAgeWeeks else { return false }
            return babyAgeWeeks > LifeStageClinicalConfig.Guardrails.nursingNoDeficitWeeks
        }
    }

    static func availableGoals(
        for stage: LifeStage,
        babyAgeWeeks: Int? = nil
    ) -> [NutritionGoal] {
        NutritionGoal.allCases.filter { allows($0, for: stage, babyAgeWeeks: babyAgeWeeks) }
    }

    static func normalized(
        _ goal: NutritionGoal,
        for stage: LifeStage,
        babyAgeWeeks: Int? = nil
    ) -> NutritionGoal {
        allows(goal, for: stage, babyAgeWeeks: babyAgeWeeks) ? goal : .maintainHealth
    }

    static func normalized(_ snapshot: WomanProfileSnapshot) -> WomanProfileSnapshot {
        var result = snapshot
        result.nutritionGoal = normalized(
            snapshot.nutritionGoal,
            for: snapshot.activeLifeStage,
            babyAgeWeeks: effectiveBabyAgeWeeks(from: snapshot)
        )
        return result
    }

    static func normalizedGoalValue(
        _ value: Int?,
        for stage: LifeStage,
        babyAgeWeeks: Int? = nil
    ) -> Int? {
        guard value == -400,
              !allows(.loseWeight, for: stage, babyAgeWeeks: babyAgeWeeks) else { return value }
        return 0
    }

    static func goal(for value: Int?) -> NutritionGoal? {
        switch value {
        case -400: .loseWeight
        case 0: .maintainHealth
        case 200: .gainMuscle
        default: nil
        }
    }

    static func value(for goal: NutritionGoal) -> Int {
        switch goal {
        case .loseWeight: -400
        case .maintainHealth: 0
        case .gainMuscle: 200
        }
    }

    static func effectiveBabyAgeWeeks(from snapshot: WomanProfileSnapshot) -> Int? {
        if let weeks = snapshot.babyAgeWeeks { return max(weeks, 0) }
        guard let months = snapshot.babyAgeMonths else { return nil }
        return max(0, Int((Double(months) * 30.44 / 7.0).rounded(.down)))
    }

    /// The first nursing age band is intentionally treated as not yet past
    /// the eight-week safety window; the older bands are safely beyond it.
    static func onboardingBabyAgeWeeks(_ age: String) -> Int? {
        switch age {
        case "0–6 m": 0
        case "6–12 m": 26
        case "12 m+": 52
        default: nil
        }
    }

    static func lifeStage(
        for stage: RafeOnboardingData.Stage?,
        fallback: LifeStage = .normal
    ) -> LifeStage {
        guard let stage else { return fallback }
        return switch stage {
        case .normal: .normal
        case .cycle: .cycle
        case .pregnant: .pregnant
        case .breast: .breastfeeding
        }
    }

    /// Migrates a saved onboarding goal without dropping any other snapshot
    /// fields, including legacy weight history.
    @discardableResult
    static func migrateExistingGoal(in data: RafeOnboardingData) -> Bool {
        guard let value = data.goal else { return false }
        let stage = lifeStage(for: data.stage)
        let babyAgeWeeks = stage == .breastfeeding ? onboardingBabyAgeWeeks(data.babyAge) : nil
        guard let safeValue = normalizedGoalValue(value, for: stage, babyAgeWeeks: babyAgeWeeks),
              safeValue != value else { return false }
        data.goal = safeValue
        return true
    }
}

struct DailyTargetCalculation {
    let target: DailyTarget
    let stageExtra: Int
}

enum DailyTargetService {
    static let defaultProfileSnapshot = WomanProfileSnapshot(
        activeLifeStage: .normal,
        age: 29,
        heightCentimeters: 165,
        currentWeightKilograms: 64,
        activityLevel: .sedentary,
        nutritionGoal: .maintainHealth,
        cycleLengthDays: nil,
        lastPeriodStartDate: nil,
        pregnancyWeek: nil,
        babyAgeMonths: nil,
        breastfeedingMode: nil,
        clinicianProvidedTarget: nil
    )

    static func calculate(
        for profile: WomanProfileSnapshot,
        date: Date = .now
    ) -> DailyTargetCalculation {
        let safeProfile = RafeGoalPolicy.normalized(profile)
        let target = VersionedNutritionCalculator().calculateTarget(for: safeProfile, date: date)
        return DailyTargetCalculation(target: target, stageExtra: stageAdjustment(for: safeProfile).extra)
    }

    static func target(
        for profile: WomanProfileSnapshot,
        date: Date = .now
    ) -> DailyTarget {
        calculate(for: profile, date: date).target
    }

    static func target(
        for data: RafeOnboardingData,
        fallback: WomanProfileSnapshot? = nil,
        date: Date = .now
    ) -> DailyTarget {
        target(for: snapshot(from: data, fallback: fallback), date: date)
    }

    static func snapshot(
        from data: RafeOnboardingData,
        fallback: WomanProfileSnapshot? = nil
    ) -> WomanProfileSnapshot {
        let stage = RafeGoalPolicy.lifeStage(for: data.stage, fallback: fallback?.activeLifeStage ?? .normal)
        var snapshot = fallback ?? defaultProfileSnapshot
        snapshot.activeLifeStage = stage
        snapshot.age = Int(data.age.rounded())
        snapshot.heightCentimeters = data.height
        snapshot.currentWeightKilograms = WeightStore.shared.entries.last?.kg ?? data.weight
        snapshot.activityLevel = ActivityLevel.allCases[
            min(max(data.activity, 0), ActivityLevel.allCases.count - 1)
        ]
        if let goal = RafeGoalPolicy.goal(for: data.goal) {
            snapshot.nutritionGoal = goal
        } else if data.goal != nil {
            snapshot.nutritionGoal = .maintainHealth
        }

        if stage == .cycle {
            snapshot.lastPeriodStartDate = data.cycleStart ?? fallback?.lastPeriodStartDate
        } else if data.stage != nil {
            snapshot.lastPeriodStartDate = nil
        }

        if stage == .pregnant {
            snapshot.pregnancyWeek = Int(data.week.rounded())
        } else if data.stage != nil {
            snapshot.pregnancyWeek = nil
        }

        if stage == .breastfeeding, data.stage == .breast {
            snapshot.babyAgeWeeks = RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            snapshot.babyAgeMonths = switch data.babyAge {
            case "0–6 m": 3
            case "6–12 m": 9
            case "12 m+": 15
            default: nil
            }
            snapshot.breastfeedingMode = switch data.feed {
            case "Breast": .exclusive
            case "Formula": .supplementing
            default: .combination
            }
        } else if stage != .breastfeeding, data.stage != nil {
            snapshot.babyAgeWeeks = nil
            snapshot.babyAgeMonths = nil
            snapshot.breastfeedingMode = nil
        }

        snapshot.clinicianProvidedTarget = data.clinicianTarget.map(Double.init)
            ?? fallback?.clinicianProvidedTarget
        return snapshot
    }

    static func typicalStartingTarget(for stage: LifeStage) -> Int {
        var snapshot = defaultProfileSnapshot
        snapshot.activeLifeStage = stage
        switch stage {
        case .normal, .cycle:
            break
        case .pregnant:
            snapshot.pregnancyWeek = 12
        case .breastfeeding:
            snapshot.babyAgeWeeks = 0
            snapshot.babyAgeMonths = 0
        }
        return Int(target(for: snapshot).estimatedCalories.rounded())
    }

    private static func stageAdjustment(
        for profile: WomanProfileSnapshot
    ) -> (total: Int, extra: Int, noteKey: String) {
        let bmr = VersionedNutritionCalculator.mifflinStJeorBMR(
            weightKilograms: profile.currentWeightKilograms,
            heightCentimeters: profile.heightCentimeters,
            ageYears: profile.age
        )
        let maintenance = Int((bmr * profile.activityLevel.factor).rounded())
        let goalAdjustment = VersionedNutritionCalculator.ConservativeAdjustments()
            .goalCalorieAdjustments[profile.nutritionGoal] ?? 0
        let goalDeficit = goalAdjustment < 0 ? Int((-goalAdjustment).rounded()) : 0
        let trimester = profile.activeLifeStage == .pregnant
            ? LifeStageClinicalConfig.Pregnancy.trimester(forWeek: profile.pregnancyWeek ?? 1)
            : nil
        return CalorieTargetAdjuster().adjust(
            baseTarget: maintenance,
            goalDeficit: goalDeficit,
            stage: profile.activeLifeStage,
            trimester: trimester,
            babyAgeWeeks: RafeGoalPolicy.effectiveBabyAgeWeeks(from: profile)
        )
    }
}
