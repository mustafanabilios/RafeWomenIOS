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

        /// Typical-average size comparisons by week. Purely illustrative
        /// and labelled as such wherever shown. The engine returns the
        /// entry with the largest week at or below the requested week.
        static let babySizes: [(week: Int, size: String)] = [
            (4, "a poppy seed"),
            (5, "an apple seed"),
            (6, "a lentil"),
            (7, "a blueberry"),
            (8, "a raspberry"),
            (9, "a cherry"),
            (10, "a kumquat"),
            (11, "a fig"),
            (12, "a lime"),
            (13, "a peach"),
            (14, "a lemon"),
            (15, "an apple"),
            (16, "an avocado"),
            (17, "a pear"),
            (18, "a bell pepper"),
            (19, "a mango"),
            (20, "a banana"),
            (21, "a carrot"),
            (22, "a spaghetti squash"),
            (23, "a large mango"),
            (24, "an ear of corn"),
            (25, "a rutabaga"),
            (26, "a zucchini"),
            (27, "a cauliflower"),
            (28, "an eggplant"),
            (29, "a butternut squash"),
            (30, "a large cabbage"),
            (31, "a coconut"),
            (32, "a pineapple"),
            (33, "a pineapple"),
            (34, "a cantaloupe"),
            (35, "a honeydew melon"),
            (36, "a head of romaine lettuce"),
            (37, "a bunch of Swiss chard"),
            (38, "a small pumpkin"),
            (39, "a small watermelon"),
            (40, "a watermelon")
        ]

        /// The entry with the largest week at or below the requested
        /// week; below the first entry the first comparison is shown.
        static func babySize(forWeek week: Int) -> String {
            babySizes.last(where: { $0.week <= week })?.size ?? babySizes[0].size
        }

        /// Educational focus nutrients per trimester.
        static let focusChipsByTrimester: [PregnancyTrimester: [String]] = [
            .first: ["Folate", "Iron", "Steady hydration"],
            .second: ["Calcium", "Vitamin D", "Protein"],
            .third: ["Iron", "Omega-3", "Fiber"]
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

        /// Calm calorie note for the nursing card; a typical average.
        static let calorieNote = "Feeding adds a gentle +\(Calories.nursingAdditionalCalories) kcal on top of your maintenance needs — a typical average."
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
}
