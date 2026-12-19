//
//  LifeStageClinicalConfig.swift
//  RafeWomen
//
//  The single home for every clinical number, estimate and stage copy
//  used by the life-stage mini-app cards. Views never contain these
//  numbers — they read them from here. All guidance is educational and
//  framed as typical averages, never medical advice.
//
// NEEDS CLINICAL REVIEW before release
//

import Foundation

enum LifeStageClinicalConfig {

    // MARK: - Cycle

    enum Cycle {
        /// Phase display names. Mid-cycle is deliberately never called
        /// ovulation; Rafe does not predict ovulation or fertility.
        static let phaseDisplayName: [CyclePhase: String] = [
            .menstrual: "Menstrual",
            .follicular: "Follicular",
            .midCycle: "Mid-cycle",
            .luteal: "Luteal"
        ]

        /// Calm, educational insight text per phase. No warnings, no
        /// guilt, no red-flag framing anywhere.
        static let phaseInsight: [CyclePhase: String] = [
            .menstrual: "Iron and fluids matter most now. Go gently with yourself.",
            .follicular: "Energy often builds. A good time for protein and fibre-rich meals.",
            .midCycle: "Energy is often at its peak. Keep meals balanced and stay hydrated.",
            .luteal: "Appetite often rises in this phase. Plan magnesium-rich snacks and complex carbs."
        ]

        /// Supporting focus chips per phase; short educational labels.
        static let phaseFocusChips: [CyclePhase: [String]] = [
            .menstrual: ["Iron", "Vitamin C", "Hydration"],
            .follicular: ["Protein", "Fibre", "Leafy greens"],
            .midCycle: ["Fibre", "Protein", "Hydration"],
            .luteal: ["Magnesium", "Complex carbs", "Hydration"]
        ]

        /// What the phase means for calories. Rafe keeps the same goal in
        /// every phase; the luteal note reflects a 2026 systematic review
        /// (Frontiers in Physiology) that found resting energy use about
        /// 30-120 kcal a day higher before a period in most studies.
        static let calorieShift: [CyclePhase: (value: String, note: String)] = [
            .menstrual: ("Same as usual", "Your goal stays the same. Iron-rich food and plenty of water help now."),
            .follicular: ("Same as usual", "Your goal stays the same. Energy often builds in these days."),
            .midCycle: ("Same as usual", "Your goal stays the same. Balanced meals and water keep you steady."),
            .luteal: ("+30 to 120 kcal", "Before your period your body may use a little more energy. Your goal stays the same; a small snack fits if you're hungrier.")
        ]

        /// Logging a start closer than this to an existing one asks the
        /// user first, so a mistyped day never splits one cycle in two.
        static let minDaysBetweenPeriodStarts = 10

        /// A late period is described neutrally, never as a problem.
        static func latenessNote(daysLate: Int) -> String {
            "Your period is about \(daysLate) days past your usual span. Cycles often vary a little from month to month, and that is common."
        }

        static let onScheduleNote = "Your next period is expected around the day highlighted in your cycle overview."
    }

    // MARK: - Pregnancy

    enum Pregnancy {
        static let firstTrimesterWeeks = 1...13
        static let secondTrimesterWeeks = 14...27
        static let thirdTrimesterWeeks = 28...40

        static func trimester(forWeek week: Int) -> PregnancyTrimester {
            if week <= 13 { return .first }
            if week <= 27 { return .second }
            return .third
        }

        /// Typical-average size, length and weight comparisons by week.
        /// Purely illustrative and labelled as such wherever shown. The
        /// engine returns the entry with the largest week at or below
        /// the requested week.
        static let babySizes: [(week: Int, size: String, sizeDetail: String)] = [
            (4, "a poppy seed", "under 1 cm"),
            (8, "a raspberry", "1.6 cm · 1 g"),
            (12, "a lime", "5.4 cm · 14 g"),
            (16, "an avocado", "11.6 cm · 100 g"),
            (20, "a banana", "25 cm · 300 g"),
            (24, "an ear of corn", "30 cm · 600 g"),
            (28, "an eggplant", "37 cm · 1 kg"),
            (32, "a squash", "42 cm · 1.7 kg"),
            (36, "a honeydew melon", "47 cm · 2.6 kg"),
            (40, "a watermelon", "51 cm · 3.4 kg")
        ]

        /// The entry with the largest week at or below the requested
        /// week; below the first entry the first comparison is shown.
        static func babySize(forWeek week: Int) -> String {
            babySizes.last(where: { $0.week <= week })?.size ?? babySizes[0].size
        }

        /// The matching length-and-weight line, e.g. "30 cm · 600 g".
        static func babySizeDetail(forWeek week: Int) -> String {
            babySizes.last(where: { $0.week <= week })?.sizeDetail ?? babySizes[0].sizeDetail
        }

        /// Educational focus nutrients per trimester.
        static let focusChipsByTrimester: [PregnancyTrimester: [String]] = [
            .first: ["Folate", "Hydration", "Small meals"],
            .second: ["Iron", "Calcium", "Protein", "Omega-3"],
            .third: ["Iron", "Protein", "Fibre", "Small meals"]
        ]
    }

    // MARK: - Nursing

    enum Nursing {
        /// One "glass" for the water counter, in millilitres, mapped
        /// onto the millilitre-based hydration log the app already keeps.
        static let waterGlassMilliliters: Double = 250

        /// Weeks over which the nursing progress bar gently fills.
        static let progressWeekWindow = 26

        /// Milestones in days from birth (3 months ≈ 91, 6 months ≈ 183).
        static let milestones: [(name: String, ageDays: Int)] = [
            ("Birth", 0),
            ("3 months", 91),
            ("6 months", 183)
        ]

        /// Focus chips shown on the nursing card.
        static let focusChips: [String] = ["Water", "Protein", "Calcium", "Omega-3"]

        /// Card captions.
        static let ageCaption = "Baby's age"
        static let focusCaption = "GOOD TO EAT NOW"

        /// Calm calorie note for the nursing card; the +330 is the same
        /// typical average the CalorieTargetAdjuster applies to targets.
        static let calorieNoteTitle = "Nursing needs about +\(Calories.nursingAdditionalCalories) kcal a day"
        static let calorieNoteSub = "Slow and steady is kinder to your milk supply."
    }

    // MARK: - Calorie extras

    enum Calories {
        /// Additional energy per pregnancy trimester. The first
        /// trimester needs no additional energy in this version.
        static func pregnancyAdditionalCalories(for trimester: PregnancyTrimester) -> Int {
            switch trimester {
            case .first: return 0
            case .second: return 340
            case .third: return 450
            }
        }

        /// Additional energy while nursing, before any gentle deficit.
        static let nursingAdditionalCalories = 330
    }

    // MARK: - Guardrails

    enum Guardrails {
        /// The daily target while nursing never falls below this floor.
        static let nursingFloorKcal = 1800

        /// No weight-loss deficit in the first weeks after birth.
        static let nursingNoDeficitWeeks = 8

        /// Even later, any deficit stays gentle — at most this much.
        static let nursingMaxDeficitKcal = 300
    }

    // MARK: - Target explanation sentences

    /// The one-sentence rule shown wherever a target explanation lives.
    enum TargetNotes {
        static let stageMaintain = "While you are pregnant or nursing, Rafe keeps your goal at maintenance plus what your body needs."
    }

    // MARK: - Card menu copy

    /// The "About these estimates" sheet shown from every card menu.
    enum Estimates {
        static let title = "About these estimates"
        static let body = "Rafe shows typical averages to help you plan meals. Every body is different. Rafe is not medical advice. For questions about your cycle, pregnancy or feeding, talk to your doctor, midwife or lactation consultant."
    }

    /// The quiet inline card on Home when a due date has long passed.
    enum ArrivalCard {
        static let title = "Has your baby arrived?"
        static let message = "If your baby is here, Rafe can switch your card to nursing — your logs stay safe."
        static let yes = "Yes"
        static let notYet = "Not yet"
    }
}
