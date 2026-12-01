//
//  MacrosCardModel.swift
//  RafeWomen
//
//  The Macros card's real numbers: protein, carbohydrate and fat averages
//  over the last thirty days, calories and water against her goals, and a
//  discrete "what if I add protein" idea. Pure: the builder takes the
//  snapshot, the date and a calendar, and nothing else.
//

import Foundation

enum MacroAmountText {
    static func wholeNumber(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0)))
    }

    static func nonnegativeInteger(_ value: Double) -> Int? {
        let rounded = value.rounded()
        guard rounded.isFinite, rounded >= 0, rounded < Double(Int.max) else { return nil }
        return Int(rounded)
    }
}

enum MacroKind: String, CaseIterable, Identifiable {
    case protein
    case carbs
    case fat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }

    var kcalPerGram: Double {
        self == .fat ? 9 : 4
    }
}

struct MacroLine: Identifiable, Equatable {
    let kind: MacroKind
    let averageGrams: Double
    /// 0 means there is no goal to compare against.
    let goalGrams: Double
    /// Share of the three-macro energy, 0...1.
    let share: Double

    var id: String { kind.rawValue }
    var hasGoal: Bool { goalGrams.isFinite && goalGrams > 0 }
    /// Clamped so a heavy week cannot draw outside its track (SPEC: 0...1.6).
    var ratio: Double? {
        guard hasGoal, averageGrams.isFinite else { return nil }
        let value = averageGrams / goalGrams
        guard value.isFinite else { return nil }
        return min(max(value, 0), 1.6)
    }
    var averageKcal: Double { averageGrams * kind.kcalPerGram }
}

enum MacrosCardRange: Int, CaseIterable, Identifiable {
    case sevenDays = 7
    case thirtyDays = 30

    var id: Int { rawValue }
    var dayCount: Int { rawValue }
    var title: String { "\(rawValue) days" }
}

struct MacrosCardPeriodModel: Equatable {
    let range: MacrosCardRange
    let dayCount: Int
    let macroDayCount: Int
    /// Protein, carbs, fat — empty until this range has enough real data.
    let lines: [MacroLine]
    let calorieDayCount: Int
    let averageCalories: Int?
    let goalCalories: Int
    let averageWaterMilliliters: Int?
    let waterGoalMilliliters: Int
    let waterDayCount: Int
    let currentStage: LifeStage
    let minimumCalories: Double
    let proteinInput: ProteinWhatIf.Input?

    var isReady: Bool {
        macroDayCount >= MacrosCardBuilder.minimumMacroDays && lines.count == MacroKind.allCases.count
    }

    var calorieRatio: Double? {
        guard goalCalories > 0, let averageCalories else { return nil }
        return min(max(Double(averageCalories) / Double(goalCalories), 0), 1.6)
    }

    var waterRatio: Double? {
        guard waterDayCount > 0, waterGoalMilliliters > 0,
              let averageWaterMilliliters else { return nil }
        return min(max(Double(averageWaterMilliliters) / Double(waterGoalMilliliters), 0), 1.6)
    }

    var calorieNote: String {
        guard let averageCalories else { return "No calorie entries in this period yet." }
        guard goalCalories > 0 else {
            return "Your calorie goal is not set, so this is simply a logged-day average."
        }
        switch currentStage {
        case .pregnant:
            return "Your logged average is one small view; needs can shift through pregnancy."
        case .breastfeeding:
            return "Your logged average is one small view; needs can shift while breastfeeding."
        case .normal, .cycle:
            break
        }

        let ratio = Double(averageCalories) / Double(goalCalories)
        let lower = Double(goalCalories) * 0.85
        let upper = Double(goalCalories) * 1.15
        let range = "\(lower.formatted(.number.precision(.fractionLength(0)))) to \(upper.formatted(.number.precision(.fractionLength(0)))) kcal"
        if ratio >= 0.85 && ratio <= 1.15 {
            return "Right inside your comfort range of \(range)."
        }
        if ratio < 0.85 {
            return "A little under your comfort range. Easy days happen."
        }
        return "A little over your comfort range. It is a stretch of days, not a verdict."
    }

    func proteinIdea(extraGrams: Int) -> ProteinWhatIf.Result? {
        guard let proteinInput else { return nil }
        return ProteinWhatIf.result(proteinInput, extraGrams: extraGrams)
    }

    func orbScales(extraGrams: Int) -> [Double] {
        guard isReady else { return Array(repeating: 1, count: MacroKind.allCases.count) }
        return MacrosCardModel.orbScales(for: lines, extraGrams: extraGrams)
    }
}

struct MacrosCardModel: Equatable {
    let sevenDays: MacrosCardPeriodModel
    let thirtyDays: MacrosCardPeriodModel

    func period(for range: MacrosCardRange) -> MacrosCardPeriodModel {
        switch range {
        case .sevenDays: sevenDays
        case .thirtyDays: thirtyDays
        }
    }

    // The 30-day view remains the card's default prepared summary for the
    // poster and existing consumers; the sheet can select either period.
    var dayCount: Int { thirtyDays.dayCount }
    var macroDayCount: Int { thirtyDays.macroDayCount }
    var lines: [MacroLine] { thirtyDays.lines }
    var averageCalories: Int { thirtyDays.averageCalories ?? 0 }
    var goalCalories: Int { thirtyDays.goalCalories }
    var averageWaterMilliliters: Int { thirtyDays.averageWaterMilliliters ?? 0 }
    var waterGoalMilliliters: Int { thirtyDays.waterGoalMilliliters }
    var waterDayCount: Int { thirtyDays.waterDayCount }
    var currentStage: LifeStage { thirtyDays.currentStage }
    var minimumCalories: Double { thirtyDays.minimumCalories }
    var proteinInput: ProteinWhatIf.Input? { thirtyDays.proteinInput }

    var headline: String {
        let parts = lines.map { line in
            "\(MacroAmountText.wholeNumber(line.averageGrams)) g \(line.kind.title.lowercased())"
        }
        return "On a usual day: " + parts.joined(separator: ", ") + "."
    }

    var calorieRatio: Double? { thirtyDays.calorieRatio }
    var waterRatio: Double? { thirtyDays.waterRatio }

    func proteinIdea(extraGrams: Int) -> ProteinWhatIf.Result? {
        thirtyDays.proteinIdea(extraGrams: extraGrams)
    }

    /// The three orbs in protein / carbs / fat order, resized for the
    /// chosen step. Only the orbs move — nothing else on the card changes.
    func orbScales(extraGrams: Int) -> [Double] {
        thirtyDays.orbScales(extraGrams: extraGrams)
    }

    func orbScales(range: MacrosCardRange, extraGrams: Int) -> [Double] {
        period(for: range).orbScales(extraGrams: extraGrams)
    }

    static func orbScales(for lines: [MacroLine], extraGrams: Int) -> [Double] {
        let extraKcal = Double(max(extraGrams, 0)) * MacroKind.protein.kcalPerGram
        let kcal = lines.map { line in
            line.kind == .protein ? line.averageKcal + extraKcal : line.averageKcal
        }
        let total = kcal.reduce(0, +)
        guard total.isFinite, total > 0 else { return lines.map { _ in 1 } }
        return kcal.map { value in
            let share = value / total
            // A tiny macro never disappears; a large one never swallows
            // the poster.
            return min(max(0.45 + share * 2.2, 0.6), 1.35)
        }
    }
}

// MARK: - What if I add protein

enum ProteinWhatIf {

    /// Discrete steps only: no continuous slider, no invented precision.
    static let steps = [0, 10, 20, 30]

    static let disclaimer = "A gentle idea, not a rule."

    struct Input: Equatable {
        var averageProteinGrams: Double
        var goalProteinGrams: Double
        var averageKcal: Double
        var goalKcal: Double
        var minimumKcal: Double
        var stage: LifeStage
    }

    struct Result: Equatable {
        var extraGrams: Int
        var proteinGrams: Double
        var kcalAdded: Double
        var newKcal: Double
        /// Protein's share of the day's energy after the addition, 0...1.
        var proteinShare: Double
        var note: String?
        var meetsGoal: Bool
        var stepsAvailable: Bool
        var line: String
        var isEducationalEstimate: Bool
    }

    /// The same supportive floor the target service uses: the nursing
    /// floor for breastfeeding, otherwise the calculator's per-stage map
    /// (the same fallback it uses itself).
    static func calorieFloor(for stage: LifeStage) -> Double {
        if stage == .breastfeeding {
            return Double(LifeStageClinicalConfig.Guardrails.nursingFloorKcal)
        }
        let floors = VersionedNutritionCalculator.ConservativeAdjustments().minimumCaloriesByStage
        return floors[stage] ?? 1200
    }

    private static func safeNonnegative(_ value: Double) -> Double {
        guard value.isFinite, value >= 0, value < Double(Int.max) else { return 0 }
        return value
    }

    static func result(_ input: Input, extraGrams: Int) -> Result {
        let step = min(max(extraGrams, 0), steps.last ?? 0)
        let averageProtein = safeNonnegative(input.averageProteinGrams)
        let goalProtein = safeNonnegative(input.goalProteinGrams)
        let averageKcal = safeNonnegative(input.averageKcal)
        let meetsGoal = goalProtein > 0 && averageProtein >= goalProtein
        let kcalAdded = Double(step) * MacroKind.protein.kcalPerGram
        // Adding is the only direction: a suggestion can never take her
        // below the supportive floor.
        let newKcal = averageKcal + kcalAdded
        let proteinGrams = averageProtein + Double(step)
        let proteinShare = newKcal > 0
            ? min(max(proteinGrams * MacroKind.protein.kcalPerGram / newKcal, 0), 1)
            : 0

        let stepsAvailable = !meetsGoal
        let floor = safeNonnegative(input.minimumKcal)

        let note: String?
        if newKcal < floor {
            note = "Your usual day sits below a supportive \(Int(floor.rounded())) kcal floor. Adding protein is fine — a little more energy alongside it matters more."
        } else if step > 0, input.stage == .pregnant || input.stage == .breastfeeding {
            note = "If you add this, it supports your body's building work. "
                + LifeStageClinicalConfig.TargetNotes.stageMaintain
        } else {
            note = nil
        }

        let line: String
        if meetsGoal {
            line = "You already meet your protein goal on a usual day."
        } else if goalProtein <= 0 {
            line = "No protein goal is set, so this is only the shape of the day."
        } else if step == 0 {
            line = "Add a little protein and the orbs shift."
        } else {
            line = "\(step) g more protein adds \(Int(kcalAdded.rounded())) kcal."
        }

        return Result(
            extraGrams: step,
            proteinGrams: proteinGrams,
            kcalAdded: kcalAdded,
            newKcal: newKcal,
            proteinShare: proteinShare,
            note: note,
            meetsGoal: meetsGoal,
            stepsAvailable: stepsAvailable,
            line: line,
            isEducationalEstimate: true
        )
    }
}

// MARK: - Builder

enum MacrosCardBuilder {

    static let windowDays = MacrosCardRange.thirtyDays.dayCount
    /// Below this many macro days the card shows its empty state rather
    /// than an average built from one plate.
    static let minimumMacroDays = 3

    static func build(
        snapshot: SixtyDaysSnapshot,
        now: Date,
        calendar: Calendar = .current
    ) -> CardState<MacrosCardModel> {
        let today = calendar.startOfDay(for: now)
        let available = snapshot.days
            .filter { calendar.startOfDay(for: $0.date) <= today }
            .sorted { calendar.startOfDay(for: $0.date) < calendar.startOfDay(for: $1.date) }
        let sevenDays = buildPeriod(.sevenDays, from: available, snapshot: snapshot, calendar: calendar)
        let thirtyDays = buildPeriod(.thirtyDays, from: available, snapshot: snapshot, calendar: calendar)

        guard thirtyDays.isReady else {
            return .empty(EmptyReason(
                title: "Your balance is still forming",
                message: "Three tended days with macros fill this card.",
                nextStep: "Add a few meals with macros and your balance appears here."
            ))
        }

        return .ready(MacrosCardModel(sevenDays: sevenDays, thirtyDays: thirtyDays))
    }

    private static func buildPeriod(
        _ range: MacrosCardRange,
        from available: [DaySummary],
        snapshot: SixtyDaysSnapshot,
        calendar: Calendar
    ) -> MacrosCardPeriodModel {
        let window = Array(available.suffix(range.dayCount))
        let macroDays = window.filter(hasMacroValues)
        let hasEnoughMacroData = macroDays.count >= minimumMacroDays

        let lines: [MacroLine]
        let proteinInput: ProteinWhatIf.Input?
        if hasEnoughMacroData {
            let protein = averageGrams(.protein, over: macroDays)
            let carbs = averageGrams(.carbs, over: macroDays)
            let fat = averageGrams(.fat, over: macroDays)

            let proteinKcal = protein * MacroKind.protein.kcalPerGram
            let carbsKcal = carbs * MacroKind.carbs.kcalPerGram
            let fatKcal = fat * MacroKind.fat.kcalPerGram
            let macroKcal = proteinKcal + carbsKcal + fatKcal
            let share: (Double) -> Double = { value in
                guard macroKcal.isFinite, macroKcal > 0 else { return 0 }
                return min(max(value / macroKcal, 0), 1)
            }

            lines = [
                MacroLine(kind: .protein, averageGrams: protein,
                          goalGrams: Double(max(snapshot.goalProtein, 0)), share: share(proteinKcal)),
                MacroLine(kind: .carbs, averageGrams: carbs,
                          goalGrams: Double(max(snapshot.goalCarbs, 0)), share: share(carbsKcal)),
                MacroLine(kind: .fat, averageGrams: fat,
                          goalGrams: Double(max(snapshot.goalFat, 0)), share: share(fatKcal))
            ]

            let calorieStatistics = SixtyDaysStatistics.calculate(window, calendar: calendar)
            proteinInput = ProteinWhatIf.Input(
                averageProteinGrams: protein,
                goalProteinGrams: Double(max(snapshot.goalProtein, 0)),
                averageKcal: Double(calorieStatistics.averageCalories),
                goalKcal: Double(max(snapshot.goalKcal, 0)),
                minimumKcal: ProteinWhatIf.calorieFloor(for: snapshot.currentStage),
                stage: snapshot.currentStage
            )
        } else {
            lines = []
            proteinInput = nil
        }

        // Calories use tended days; water uses only days with an actual entry.
        let calorieStatistics = SixtyDaysStatistics.calculate(window, calendar: calendar)
        let waterDays = window.filter { $0.waterMilliliters > 0 }
        let waterTotal = waterDays.reduce(0.0) { $0 + $1.waterMilliliters }
        let waterAverage = waterDays.isEmpty ? nil : waterTotal / Double(waterDays.count)
        let averageWaterMilliliters = waterAverage.flatMap(MacroAmountText.nonnegativeInteger)
        let minimumCalories = ProteinWhatIf.calorieFloor(for: snapshot.currentStage)

        return MacrosCardPeriodModel(
            range: range,
            dayCount: window.count,
            macroDayCount: macroDays.count,
            lines: lines,
            calorieDayCount: calorieStatistics.tendedDays,
            averageCalories: calorieStatistics.tendedDays > 0 ? calorieStatistics.averageCalories : nil,
            goalCalories: max(snapshot.goalKcal, 0),
            averageWaterMilliliters: averageWaterMilliliters,
            waterGoalMilliliters: Int(HydrationGoal.milliliters(for: snapshot.currentStage).rounded()),
            waterDayCount: waterDays.count,
            currentStage: snapshot.currentStage,
            minimumCalories: minimumCalories,
            proteinInput: proteinInput
        )
    }

    /// A day counts when a meal carries valid macros. Meals without macros are
    /// skipped; malformed measurements never become zero-valued averages.
    static func hasMacroValues(_ day: DaySummary) -> Bool {
        let macroMeals = day.meals.compactMap(\.macros)
        guard day.isTended, !macroMeals.isEmpty else { return false }
        guard macroMeals.allSatisfy({ macros in
            macros.protein.isFinite && macros.protein >= 0
                && macros.carbs.isFinite && macros.carbs >= 0
                && macros.fat.isFinite && macros.fat >= 0
        }) else { return false }
        return MacroKind.allCases.allSatisfy { kind in
            let total = grams(of: kind, in: day)
            return total.isFinite && total >= 0 && total.rounded() < Double(Int.max)
        }
    }

    static func averageGrams(_ kind: MacroKind, over days: [DaySummary]) -> Double {
        guard !days.isEmpty else { return 0 }
        let total = days.reduce(0.0) { sum, day in
            sum + grams(of: kind, in: day)
        }
        let average = total / Double(days.count)
        guard average.isFinite, average >= 0, average.rounded() < Double(Int.max) else { return 0 }
        return average
    }

    static func grams(of kind: MacroKind, in day: DaySummary) -> Double {
        day.meals.reduce(0.0) { sum, meal in
            guard let macros = meal.macros else { return sum }
            switch kind {
            case .protein: return sum + macros.protein
            case .carbs: return sum + macros.carbs
            case .fat: return sum + macros.fat
            }
        }
    }
}
