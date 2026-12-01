import Foundation
import SwiftData

@MainActor
protocol SixtyDaysProvider {
    func loadSnapshot(now: Date) async throws -> SixtyDaysSnapshot
}

@MainActor
struct SwiftDataSixtyDaysProvider: SixtyDaysProvider {
    let modelContext: ModelContext
    let onboardingData: RafeOnboardingData
    var calendar: Calendar = .current

    static func lastSevenKcal(
        from meals: [Meal],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Int] {
        let today = calendar.startOfDay(for: now)
        let days = (0..<7).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today)
        }
        guard days.count == 7,
              let start = days.first,
              let end = calendar.date(byAdding: .day, value: 1, to: today) else {
            return Array(repeating: 0, count: 7)
        }
        let recentMeals = meals.filter {
            !$0.isPantryTemplate && $0.createdAt >= start && $0.createdAt < end
        }
        let mealsByDay = Dictionary(grouping: recentMeals) {
            calendar.startOfDay(for: $0.createdAt)
        }
        return days.map { day in
            Int((mealsByDay[day] ?? []).reduce(0) { $0 + $1.calories }.rounded())
        }
    }

    func loadSnapshot(now: Date = .now) async throws -> SixtyDaysSnapshot {
        let window = SixtyDaysWindow.make(now: now, calendar: calendar)
        let start = window.startDate
        let end = window.endDateExclusive

        var mealDescriptor = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { meal in
                meal.createdAt >= start && meal.createdAt < end && !meal.isPantryTemplate
            },
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        mealDescriptor.includePendingChanges = true
        let meals = try modelContext.fetch(mealDescriptor)

        let waterDescriptor = FetchDescriptor<WaterLog>(
            predicate: #Predicate<WaterLog> { log in
                log.loggedAt >= start && log.loggedAt < end
            },
            sortBy: [SortDescriptor(\.loggedAt, order: .forward)]
        )
        let waterLogs = try modelContext.fetch(waterDescriptor)

        let profileDescriptor = FetchDescriptor<WomanProfile>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        let profile = try modelContext.fetch(profileDescriptor).first
        let periodModels = try modelContext.fetch(FetchDescriptor<PeriodLog>())
        let cycleSettings = try modelContext.fetch(FetchDescriptor<CycleSettings>()).first
        let pregnancySettings = try modelContext.fetch(FetchDescriptor<PregnancySettings>()).first
        let nursingSettings = try modelContext.fetch(FetchDescriptor<NursingSettings>()).first
        let targetRecords = try modelContext.fetch(
            FetchDescriptor<DailyTargetRecord>(sortBy: [SortDescriptor(\.date, order: .forward)])
        )
        let mealCount = try modelContext.fetchCount(
            FetchDescriptor<Meal>(predicate: #Predicate<Meal> { !$0.isPantryTemplate })
        )

        let currentStage = YouLogic.lifeStage(
            onboardingData.stage,
            fallback: profile?.activeLifeStage ?? .normal
        )
        let profileSnapshot = profile?.makeSnapshot() ?? WomanProfile().makeSnapshot()
        var liveSnapshot = YouLogic.liveSnapshot(from: onboardingData, fallback: profileSnapshot)
        if currentStage == .pregnant, let dueDate = pregnancySettings?.dueDate {
            liveSnapshot.pregnancyWeek = PregnancyEngine.snapshot(
                now: now,
                calendar: calendar,
                dueDate: dueDate
            ).week
        }
        if currentStage == .breastfeeding,
           let birthDate = nursingSettings?.babyBirthDate {
            liveSnapshot.babyAgeWeeks = NursingEngine.snapshot(
                now: now,
                calendar: calendar,
                birthDate: birthDate
            ).ageWeeks
        }
        let currentTarget = DailyTargetService.target(for: liveSnapshot, date: now)
        let currentCycleSettings = CycleSettingsRecord(
            typicalCycleLength: cycleSettings?.typicalCycleLength ?? profile?.cycleLengthDays ?? 28,
            typicalPeriodLength: cycleSettings?.typicalPeriodLength ?? 5
        )
        var periodLogs = periodModels.map {
            PeriodLogRecord(id: $0.id, startDate: $0.startDate, endDate: $0.endDate)
        }
        if periodLogs.isEmpty,
           let startDate = onboardingData.cycleStart ?? profile?.lastPeriodStartDate {
            periodLogs = [PeriodLogRecord(id: UUID(), startDate: startDate, endDate: nil)]
        }

        let mealsByDay = Dictionary(grouping: meals) { calendar.startOfDay(for: $0.createdAt) }
        let waterByDay = Dictionary(grouping: waterLogs) { calendar.startOfDay(for: $0.loggedAt) }
        let targetHistory = targetRecords.sorted { $0.date < $1.date }

        let days = window.days.map { day in
            let dayMeals = (mealsByDay[day] ?? []).map { meal in
                let macros: MealMacroValues? =
                    meal.proteinGrams > 0 || meal.carbohydrateGrams > 0 || meal.fatGrams > 0
                    ? MealMacroValues(
                        protein: meal.proteinGrams,
                        carbs: meal.carbohydrateGrams,
                        fat: meal.fatGrams
                    )
                    : nil
                return SixtyDaysMealEntry(
                    id: meal.id,
                    createdAt: meal.createdAt,
                    title: meal.title,
                    calories: Int(meal.calories.rounded()),
                    slot: MealSlot.resolve(
                        storedType: meal.mealType,
                        calories: meal.calories,
                        at: meal.createdAt,
                        calendar: calendar
                    ),
                    macros: macros,
                    servingMultiplier: meal.portionMultiplier,
                    gramsPerServing: meal.portionGramsPerServing
                )
            }
            let water = (waterByDay[day] ?? []).reduce(0.0) { total, log in
                guard log.amountMilliliters.isFinite, log.amountMilliliters > 0 else { return total }
                return total + log.amountMilliliters
            }
            let stage = stage(on: day, targetRecords: targetHistory, currentStage: currentStage)
            let cycleContext = stage == .cycle
                ? SixtyDaysHistoricalCycle.context(
                    on: day,
                    periodLogs: periodLogs,
                    settings: currentCycleSettings,
                    calendar: calendar
                )
                : nil
            let pregnancyWeek = stage == .pregnant
                ? weekOfPregnancy(
                    on: day,
                    dueDate: pregnancySettings?.dueDate,
                    currentStage: currentStage,
                    profile: profile,
                    now: now
                )
                : nil
            return DaySummary(
                date: day,
                meals: dayMeals,
                waterMilliliters: water,
                lifeStage: DayLifeStageInfo(
                    stage: stage,
                    cycleDay: cycleContext?.dayOfCycle,
                    phase: cycleContext?.phase,
                    pregnancyWeek: pregnancyWeek
                )
            )
        }

        return SixtyDaysSnapshot(
            days: days,
            currentStage: currentStage,
            goalKcal: Int(currentTarget.estimatedCalories.rounded()),
            goalProtein: Int(currentTarget.proteinTargetGrams.rounded()),
            goalCarbs: Int(currentTarget.carbohydrateTargetGrams.rounded()),
            goalFat: Int(currentTarget.fatTargetGrams.rounded()),
            statistics: SixtyDaysStatistics.calculate(days, calendar: calendar),
            hasEverLoggedMeal: mealCount > 0,
            dailyTarget: currentTarget,
            periodLogs: periodLogs,
            cycleSettings: currentCycleSettings,
            pregnancyDueDate: pregnancySettings?.dueDate,
            babyBirthDate: nursingSettings?.babyBirthDate
        )
    }

    private func stage(
        on day: Date,
        targetRecords: [DailyTargetRecord],
        currentStage: LifeStage
    ) -> LifeStage {
        let dayStart = calendar.startOfDay(for: day)
        return targetRecords.last(where: { calendar.startOfDay(for: $0.date) <= dayStart })?.activeLifeStage
            ?? currentStage
    }

    private func weekOfPregnancy(
        on day: Date,
        dueDate: Date?,
        currentStage: LifeStage,
        profile: WomanProfile?,
        now: Date
    ) -> Int? {
        if let dueDate {
            return PregnancyEngine.snapshot(now: day, calendar: calendar, dueDate: dueDate).week
        }
        guard currentStage == .pregnant else { return nil }
        let currentWeek = onboardingData.stage == .pregnant
            ? Int(onboardingData.week.rounded())
            : profile?.pregnancyWeek
        guard let currentWeek else { return nil }
        let elapsedDays = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: day),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        return min(max(currentWeek - elapsedDays / 7, 1), 40)
    }
}
