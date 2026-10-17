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
    let id = UUID()
    let cycleDay: Int
    let kcal: Int
    let petals: Int
    let bloom: CGFloat          // 0.4 ... 1.2
    let color: Color
    let isOver: Bool
    let isFallow: Bool
    let water: Bool
    let topMeal: String?
    var size: CGFloat { 9 + 9 * bloom }        // 340-grid units
}

enum MeadowEngine {
    static let moss  = (r: 47.0,  g: 107.0, b: 90.0)
    static let butter = (r: 242.0, g: 215.0, b: 140.0)
    static let peri  = (r: 169.0, g: 183.0, b: 232.0)

    static func mix(_ p: Double, _ c: Double, _ f: Double) -> Color {
        let t = max(p + c + f, 0.001)
        let w = (p / t, c / t, f / t)
        return Color(red:   (moss.r * w.0 + butter.r * w.1 + peri.r * w.2) / 255,
                     green: (moss.g * w.0 + butter.g * w.1 + peri.g * w.2) / 255,
                     blue:  (moss.b * w.0 + butter.b * w.1 + peri.b * w.2) / 255)
    }

    static func day(from d: MeadowInputDay, target: Int, cycleDay: Int) -> MeadowDay {
        let bloom = min(max(CGFloat(d.kcal) / CGFloat(max(target, 1)), 0.4), 1.2)
        return MeadowDay(
            cycleDay: cycleDay,
            kcal: d.kcal,
            petals: min(max(d.meals, 3), 6),
            bloom: bloom,
            color: mix(d.protein, d.carbs, d.fat),
            isOver: Double(d.kcal) > Double(target) * 1.08,
            isFallow: d.kcal == 0,
            water: d.water,
            topMeal: d.topMeal)
    }

    static func ringPosition(cycleDay: Int, in size: CGFloat) -> CGPoint {
        let a = CGFloat(cycleDay - 1) / 28 * 2 * .pi - .pi / 2
        let r = size * 0.36
        return CGPoint(x: size / 2 + cos(a) * r, y: size / 2 + sin(a) * r)
    }

    /// Three rotating "gardener notes", computed from her own data (the moat).
    static func notes(days: [MeadowDay], target: Int) -> [String] {
        var out: [String] = []
        let logged = days.filter { !$0.isFallow }
        if let best = logged.max(by: { abs($0.kcal - target) < abs($1.kcal - target) }) {
            out.append("Day \(best.cycleDay) was your steadiest — \(best.kcal) against \(target) asked. A quiet bullseye.")
        }
        let rest = days.filter { $0.isFallow }.count
        if rest > 0 {
            out.append("\(rest) resting patch\(rest == 1 ? "" : "es") this ring — and your average barely moved. Consistency is a pattern, not a perfect row.")
        }
        let mossy = logged.max(by: { lhs, _ in lhs.color == mix(1, 0, 0) ? false : true })
        if let m = logged.max(by: { $0.petals < $1.petals }) {
            out.append("Day \(m.cycleDay) grew \(m.petals) petals — your fullest bloom yet. The meadow remembers feasts.")
        }
        _ = mossy
        if out.isEmpty { out.append("Your meadow just broke soil. Log a day and watch the first bloom.") }
        return Array(out.prefix(3))
    }
}
