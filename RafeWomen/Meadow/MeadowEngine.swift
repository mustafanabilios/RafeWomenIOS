import SwiftUI

struct MeadowInputDay {
    let date: Date
    let kcal: Int
    let meals: Int
    let protein: Double, carbs: Double, fat: Double
    let water: Bool
    let topMeal: String?
}

struct MeadowDay: Identifiable {
    let date: Date
    let cycleDay: Int
    let kcal: Int
    let petals: Int
    let proteinGrams: Double
    let carbohydrateGrams: Double
    let fatGrams: Double
    let bloom: CGFloat          // 0.4 ... 1.2
    let color: Color
    let isOver: Bool
    let isFallow: Bool
    let water: Bool
    let topMeal: String?

    var id: Date { date }
    var size: CGFloat { 9 + 9 * bloom }        // 340-grid units
}

enum MeadowEngine {
    /// Protein, carbohydrate and fat use the established Rafe support colors.
    /// The dominant logged macro gives each bloom its recognizable hue.
    static func mix(_ protein: Double, _ carbs: Double, _ fat: Double) -> Color {
        guard protein + carbs + fat > 0 else { return Theme.accent }
        if protein >= carbs && protein >= fat { return Theme.protein }
        if carbs >= fat { return Theme.butter }
        return Theme.periwinkle
    }

    static func day(from input: MeadowInputDay, target: Int, cycleDay: Int) -> MeadowDay {
        let bloom = min(max(CGFloat(input.kcal) / CGFloat(max(target, 1)), 0.4), 1.2)
        return MeadowDay(
            date: input.date,
            cycleDay: cycleDay,
            kcal: input.kcal,
            petals: min(max(input.meals, 3), 6),
            proteinGrams: input.protein,
            carbohydrateGrams: input.carbs,
            fatGrams: input.fat,
            bloom: bloom,
            color: mix(input.protein, input.carbs, input.fat),
            isOver: Double(input.kcal) > Double(target) * 1.08,
            isFallow: input.kcal == 0,
            water: input.water,
            topMeal: input.topMeal
        )
    }

    static func ringPosition(cycleDay: Int, in size: CGFloat) -> CGPoint {
        let a = CGFloat(cycleDay - 1) / 28 * 2 * .pi - .pi / 2
        let r = size * 0.36
        return CGPoint(x: size / 2 + cos(a) * r, y: size / 2 + sin(a) * r)
    }

    /// Three grounded notes derived only from the displayed two-week window.
    static func notes(days: [MeadowDay], target: Int) -> [String] {
        let logged = days.filter { !$0.isFallow }
        let restingCount = days.filter(\.isFallow).count
        let closest = logged.min(by: { abs($0.kcal - target) < abs($1.kcal - target) })
        let fullest = logged.max(by: { $0.kcal < $1.kcal })

        let first: String
        if target > 0, let closest {
            let date = closest.date.formatted(.dateTime.month(.abbreviated).day())
            first = "\(date) sat closest to your \(target.formatted()) kcal target at \(closest.kcal.formatted()) kcal."
        } else {
            first = "Your meadow is ready for its first meal log."
        }

        let second: String
        if restingCount > 0 {
            second = "\(restingCount) quiet day\(restingCount == 1 ? "" : "s") with no meals logged in this two-week window. A pause belongs in a rhythm too."
        } else {
            second = "Every day in this two-week view has at least one meal logged."
        }

        let third: String
        if let fullest {
            let date = fullest.date.formatted(.dateTime.month(.abbreviated).day())
            third = "Your fullest calorie day was \(date), with \(fullest.kcal.formatted()) kcal logged."
        } else {
            third = "A first meal will give this ring its first bloom."
        }

        return [first, second, third]
    }
}
