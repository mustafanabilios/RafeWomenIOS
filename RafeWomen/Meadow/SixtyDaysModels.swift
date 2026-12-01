import Foundation

/// The two presentations share the same selection and day summaries.
enum SixtyDaysMode: String, CaseIterable, Identifiable {
    case garden
    case rhythm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garden: "Garden"
        case .rhythm: "Rhythm"
        }
    }
}

enum GardenHistoryRoute: Equatable {
    case paywall
    case history

    static func destination(isPro: Bool) -> GardenHistoryRoute {
        isPro ? .history : .paywall
    }
}

enum MealSlot: String, CaseIterable, Identifiable {
    case breakfast
    case lunch
    case snack
    case dinner

    var id: String { rawValue }

    var title: String {
        rawValue.capitalized
    }

    static func resolve(
        storedType: MealType?,
        calories: Double,
        at date: Date,
        calendar: Calendar = .current
    ) -> MealSlot {
        if calories.isFinite, calories < 100 { return .snack }
        if let storedType {
            switch storedType {
            case .breakfast: return .breakfast
            case .lunch: return .lunch
            case .dinner: return .dinner
            case .snack: return .snack
            }
        }
        switch calendar.component(.hour, from: date) {
        case ..<11: return .breakfast
        case 11..<16: return .lunch
        case 16..<18: return .snack
        default: return .dinner
        }
    }
}

struct MealMacroValues: Equatable {
    var protein: Double
    var carbs: Double
    var fat: Double
}

/// A display-safe projection of the persisted SwiftData meal.
struct SixtyDaysMealEntry: Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var title: String
    var calories: Int
    var slot: MealSlot
    var macros: MealMacroValues?
    /// How much of the reference serving this entry was logged with.
    var servingMultiplier: Double = 1
    /// Grams in one reference serving, when the logged meal knows its weight.
    var gramsPerServing: Double? = nil

    init(
        id: UUID,
        createdAt: Date,
        title: String,
        calories: Int,
        slot: MealSlot,
        macros: MealMacroValues? = nil,
        servingMultiplier: Double = 1,
        gramsPerServing: Double? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.title = title
        self.calories = calories
        self.slot = slot
        self.macros = macros
        self.servingMultiplier = servingMultiplier
        self.gramsPerServing = gramsPerServing
    }
}

enum SixtyDaysCyclePhase: String, CaseIterable, Identifiable {
    case menstrual
    case follicular
    case midCycle
    case luteal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .menstrual: "Menstrual"
        case .follicular: "Follicular"
        case .midCycle: "Mid-cycle"
        case .luteal: "Luteal"
        }
    }

    var colorName: String { rawValue }

    init?(cyclePhase: CyclePhase) {
        switch cyclePhase {
        case .menstrual: self = .menstrual
        case .follicular: self = .follicular
        case .midCycle: self = .midCycle
        case .luteal: self = .luteal
        }
    }
}

struct DayLifeStageInfo: Equatable {
    var stage: LifeStage
    var cycleDay: Int?
    var phase: SixtyDaysCyclePhase?
    var pregnancyWeek: Int?

    static func empty(stage: LifeStage = .normal) -> DayLifeStageInfo {
        DayLifeStageInfo(stage: stage, cycleDay: nil, phase: nil, pregnancyWeek: nil)
    }
}

struct DaySummary: Identifiable, Equatable {
    var id: Date { date }
    var date: Date
    var meals: [SixtyDaysMealEntry]
    var waterMilliliters: Double
    var lifeStage: DayLifeStageInfo

    init(
        date: Date,
        meals: [SixtyDaysMealEntry] = [],
        waterMilliliters: Double = 0,
        lifeStage: DayLifeStageInfo = .empty()
    ) {
        self.date = date
        self.meals = meals.sorted { $0.createdAt < $1.createdAt }
        self.waterMilliliters = waterMilliliters.isFinite ? max(waterMilliliters, 0) : 0
        self.lifeStage = lifeStage
    }

    var mealCount: Int { meals.count }
    var calories: Int { meals.reduce(0) { $0 + $1.calories } }
    var proteinGrams: Double { meals.reduce(0) { $0 + ($1.macros?.protein ?? 0) } }
    var carbohydrateGrams: Double { meals.reduce(0) { $0 + ($1.macros?.carbs ?? 0) } }
    var fatGrams: Double { meals.reduce(0) { $0 + ($1.macros?.fat ?? 0) } }
    var isTended: Bool { !meals.isEmpty }
}

struct SixtyDaysStatistics: Equatable {
    var tendedDays: Int
    var longestStreak: Int
    var averageCalories: Int

    static func calculate(_ days: [DaySummary], calendar: Calendar = .current) -> SixtyDaysStatistics {
        let tended = days.filter(\.isTended).sorted { $0.date < $1.date }
        var longest = 0
        var streak = 0
        var previousDate: Date?

        for day in tended {
            if let previousDate,
               calendar.dateComponents([.day], from: previousDate, to: day.date).day == 1 {
                streak += 1
            } else {
                streak = 1
            }
            longest = max(longest, streak)
            previousDate = day.date
        }

        let average = tended.isEmpty
            ? 0
            : Int((Double(tended.reduce(0) { $0 + $1.calories }) / Double(tended.count)).rounded())
        return SixtyDaysStatistics(
            tendedDays: tended.count,
            longestStreak: longest,
            averageCalories: average
        )
    }
}

struct SixtyDaysWindow: Equatable {
    var startDate: Date
    var endDateExclusive: Date
    var days: [Date]

    static func make(now: Date = .now, calendar: Calendar = .current) -> SixtyDaysWindow {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -59, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let days = (0..<60).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start)
        }
        return SixtyDaysWindow(startDate: start, endDateExclusive: end, days: days)
    }
}

struct GardenGridLayout {
    static func leadingOffset(for date: Date, calendar: Calendar = .current) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    static func rowCount(dayCount: Int = 60, leadingOffset: Int) -> Int {
        guard dayCount > 0 else { return 0 }
        return (leadingOffset + dayCount + 6) / 7
    }
}

struct HistoricalCycleContext: Equatable {
    var dayOfCycle: Int
    var phase: SixtyDaysCyclePhase
}

enum SixtyDaysHistoricalCycle {
    static func context(
        on date: Date,
        periodLogs: [PeriodLogRecord],
        settings: CycleSettingsRecord,
        calendar: Calendar = .current
    ) -> HistoricalCycleContext? {
        let day = calendar.startOfDay(for: date)
        let applicable = periodLogs.filter { calendar.startOfDay(for: $0.startDate) <= day }
        guard !applicable.isEmpty,
              let phase = CycleEngine.snapshot(now: day, calendar: calendar, logs: applicable, settings: settings).phase,
              let displayPhase = SixtyDaysCyclePhase(cyclePhase: phase) else { return nil }
        let snapshot = CycleEngine.snapshot(now: day, calendar: calendar, logs: applicable, settings: settings)
        return HistoricalCycleContext(dayOfCycle: snapshot.dayOfCycle, phase: displayPhase)
    }
}

struct SixtyDaysSnapshot {
    var days: [DaySummary]
    var currentStage: LifeStage
    var goalKcal: Int
    var goalProtein: Int
    var goalCarbs: Int
    var goalFat: Int
    var statistics: SixtyDaysStatistics
    var hasEverLoggedMeal: Bool
    var dailyTarget: DailyTarget? = nil
    var periodLogs: [PeriodLogRecord] = []
    var cycleSettings: CycleSettingsRecord = CycleSettingsRecord()
    var pregnancyDueDate: Date? = nil
    var babyBirthDate: Date? = nil

    var selectedDay: DaySummary {
        days.last ?? DaySummary(date: .now)
    }

    static func placeholder(now: Date = .now, calendar: Calendar = .current) -> SixtyDaysSnapshot {
        let window = SixtyDaysWindow.make(now: now, calendar: calendar)
        let days = window.days.map { DaySummary(date: $0) }
        return SixtyDaysSnapshot(
            days: days,
            currentStage: .normal,
            goalKcal: 0,
            goalProtein: 0,
            goalCarbs: 0,
            goalFat: 0,
            statistics: SixtyDaysStatistics(tendedDays: 0, longestStreak: 0, averageCalories: 0),
            hasEverLoggedMeal: false
        )
    }
}
