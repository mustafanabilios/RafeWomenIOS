//
//  FoodAmount.swift
//  RafeWomen
//
//  The amount written beside a food ("150 g", "2 eggs", "½ cup, cooked"),
//  read so she can change it with her thumb and see it written the same way.
//  Pure value types, no UI.
//

import Foundation

struct FoodAmount: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Grams or millilitres.
        case measured
        /// Eggs, cups, slices: anything counted.
        case counted
        /// No number to read: the amount is so many times what was there.
        case times
    }

    private(set) var kind: Kind
    private(set) var value: Double
    /// What follows the number, as it was written: " g", " eggs", " cup, cooked".
    private(set) var rest: String

    /// Reads any amount. Words without a number ("a handful") count as once that.
    init(_ text: String?) {
        let written = FoodUnitNormalizer.normalize(text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if written.hasPrefix("×"), let (value, rest) = Self.number(in: written.dropFirst()) {
            self.init(kind: .times, value: value, rest: rest)
        } else if let (value, rest) = Self.number(in: written[...]) {
            let unit = rest.lowercased().drop { !$0.isLetter }.prefix { $0.isLetter }
            self.init(kind: Self.measures.contains(String(unit)) ? .measured : .counted, value: value, rest: rest)
        } else {
            self.init(kind: .times, value: 1, rest: written.isEmpty ? "" : " " + written)
        }
    }

    private init(kind: Kind, value: Double, rest: String) {
        self.kind = kind
        self.value = value
        self.rest = rest
    }

    var text: String {
        switch kind {
        case .measured, .counted: Self.written(value, kind) + rest
        case .times: value == 1 && !rest.isEmpty
            ? rest.trimmingCharacters(in: .whitespaces)
            : "×" + Self.written(value, kind) + rest
        }
    }

    // MARK: One step more, one step less

    var more: FoodAmount? {
        switch kind {
        case .measured:
            let step: Double = value < 50 ? 5 : value < 100 ? 10 : value < 300 ? 25 : 50
            return at(Self.above(value, step), limit: 5000)
        case .counted, .times:
            return at(value < 0.5 ? 0.5 : Self.above(value, value < 3 ? 0.5 : 1), limit: 50)
        }
    }

    /// Nil when there is no less to have: then the food is taken out instead.
    var less: FoodAmount? {
        switch kind {
        case .measured:
            let step: Double = value <= 50 ? 5 : value <= 100 ? 10 : value <= 300 ? 25 : 50
            return at(Self.below(value, step), limit: 5000)
        case .counted, .times:
            if value <= 0.25 { return nil }
            return at(value <= 0.5 ? 0.25 : Self.below(value, value <= 3 ? 0.5 : 1), limit: 50)
        }
    }

    func times(_ factor: Double) -> FoodAmount {
        FoodAmount(kind: kind, value: value * factor, rest: rest)
    }

    private func at(_ next: Double, limit: Double) -> FoodAmount? {
        guard next > 0.001, next <= limit else { return nil }
        return FoodAmount(kind: kind, value: next, rest: rest)
    }

    /// The next round number, so 137 g goes to 150 and not to 162.
    private static func above(_ value: Double, _ step: Double) -> Double {
        ((value / step + 0.001).rounded(.down) + 1) * step
    }

    private static func below(_ value: Double, _ step: Double) -> Double {
        ((value / step - 0.001).rounded(.up) - 1) * step
    }

    // MARK: Reading and writing numbers

    private static let measures: Set<String> = ["g", "ml", "gram", "grams"]
    private static let fractions: [Character: Double] = [
        "¼": 0.25, "½": 0.5, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3
    ]

    /// "150 g", "1.5 cups", "1½ cups", "1/2 cup", "1 1/2 cups". Not "2-3 pieces":
    /// a range has no one number.
    private static func number(in text: Substring) -> (value: Double, rest: String)? {
        var left = text.drop { $0 == " " }
        func digits() -> Double? {
            let run = left.prefix { $0.isASCII && $0.isNumber }
            guard !run.isEmpty, run.count <= 6 else { return nil }
            left = left.dropFirst(run.count)
            return Double(run)
        }
        func fraction() -> Double? {
            let before = left
            left = left.drop { $0 == " " }
            if let first = left.first, let part = fractions[first] {
                left = left.dropFirst()
                return part
            }
            if let top = digits(), left.first == "/" {
                left = left.dropFirst()
                if let bottom = digits(), bottom > 0 { return top / bottom }
            }
            left = before
            return nil
        }

        var value: Double
        if let part = fraction() {
            value = part
        } else if let whole = digits() {
            value = whole
            if let mark = left.first, mark == "." || mark == ",",
               let next = left.dropFirst().first, next.isASCII, next.isNumber {
                left = left.dropFirst()
                let run = left.prefix { $0.isASCII && $0.isNumber }
                left = left.dropFirst(run.count)
                value += (Double("0." + run) ?? 0)
            } else if let part = fraction() {
                value += part
            }
        } else {
            return nil
        }
        let rest = String(left)
        let next = rest.drop { $0 == " " }.first
        guard value > 0, value.isFinite, next != "-", next != "–", next != "%" else { return nil }
        return (value, rest)
    }

    private static func written(_ value: Double, _ kind: Kind) -> String {
        if kind == .measured { return String(Int(max(1, value.rounded()))) }
        let whole = value.rounded(.down)
        let part = value - whole
        let marks: [(Double, String)] = [(0, ""), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾")]
        if let mark = marks.first(where: { abs($0.0 - part) < 0.02 }), whole > 0 || !mark.1.isEmpty {
            return (whole > 0 ? String(Int(whole)) : "") + mark.1
        }
        if part > 0.98 { return String(Int(whole) + 1) }
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

// MARK: - A plate she can correct

enum PlateMath {
    /// The food at another amount, always counted from how it was first
    /// written down, so going up and down again ends where it began.
    static func food(_ original: FoodItem, at amount: FoodAmount) -> FoodItem {
        let first = FoodAmount(original.portionDescription)
        guard first.value > 0 else { return original }
        if amount == first { return original }
        let factor = amount.value / first.value
        var food = original
        food.portionDescription = amount.text
        food.calories = (original.calories * factor).rounded()
        food.proteinGrams = (original.proteinGrams * factor).rounded()
        food.carbohydrateGrams = (original.carbohydrateGrams * factor).rounded()
        food.fatGrams = (original.fatGrams * factor).rounded()
        food.fiberGrams = original.fiberGrams.map { ($0 * factor).rounded() }
        return food
    }

    /// A total after the foods changed. It follows the difference, so a total
    /// she typed herself keeps what she meant.
    static func total(_ current: Int, before: [Double], after: [Double]) -> Int {
        let change = after.reduce(0, +).rounded() - before.reduce(0, +).rounded()
        return max(0, current + Int(change))
    }
}
