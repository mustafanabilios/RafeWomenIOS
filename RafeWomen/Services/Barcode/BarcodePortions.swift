//
//  BarcodePortions.swift
//  RafeWomen
//
//  How much of a product she had, in the words the pack uses: a drink is
//  counted in ml, a small bar is eaten whole, and what she had last time
//  comes first. Pure values, no UI.
//

import Foundation

/// What a pack is measured in.
enum FoodMeasure: String, Codable, Sendable {
    case grams = "g"
    case milliliters = "ml"

    var spoken: String { self == .grams ? "grams" : "milliliters" }

    /// "g", "ml", "cl", "L", "مل": nil for anything that isn't weight or volume.
    init?(unit: String?) {
        switch unit?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "g", "gr", "grm", "gram", "grams", "kg", "mg", "غ", "غرام", "جم": self = .grams
        case "ml", "mlt", "cl", "dl", "l", "liter", "litre", "مل", "مللي", "لتر": self = .milliliters
        default: return nil
        }
    }

    /// Reads "330 ml", "33cl" or "1,5 L" out of what is written on a pack.
    /// A weight beside it ("580 g (500 ml)") wins: that is what the numbers are for.
    init?(written text: String?) {
        guard let text else { return nil }
        let units = text.lowercased().matches(of: /[0-9]\s*([a-z\x{0621}-\x{064A}]+)/)
            .compactMap { FoodMeasure(unit: String($0.1)) }
        if units.contains(.grams) {
            self = .grams
        } else if units.contains(.milliliters) {
            self = .milliliters
        } else {
            return nil
        }
    }
}

struct BarcodePortion: Equatable, Identifiable, Sendable {
    enum Kind: String, Sendable {
        /// What she had of it last time.
        case usual
        /// The serving the maker states.
        case serving
        /// A pack for one: the whole can, the whole bar.
        case pack
        case hundred
    }

    var kind: Kind
    /// Grams or milliliters.
    var amount: Double
    var id: Kind { kind }
}

enum BarcodePortions {

    /// Up to this much, a pack without a stated serving is taken as eaten whole.
    private static func isForOne(_ amount: Double, _ measure: FoodMeasure) -> Bool {
        amount <= (measure == .milliliters ? 500 : 150)
    }

    /// Up to this much, "all of it" is worth a button.
    private static func canBeAllEaten(_ amount: Double, _ measure: FoodMeasure) -> Bool {
        amount <= (measure == .milliliters ? 1000 : 500)
    }

    /// The portions to choose from, without the ones that say the same twice.
    static func choices(serving: Double?, pack: Double?, usual: Double?, measure: FoodMeasure) -> [BarcodePortion] {
        var choices: [BarcodePortion] = []
        func offer(_ kind: BarcodePortion.Kind, _ amount: Double?) {
            guard let amount, amount.isFinite, amount > 0, amount <= 2000, abs(amount - 100) >= 0.5,
                  !choices.contains(where: { abs($0.amount - amount) < 0.5 }) else { return }
            choices.append(BarcodePortion(kind: kind, amount: amount))
        }
        offer(.usual, usual)
        offer(.serving, serving)
        if let pack, canBeAllEaten(pack, measure) { offer(.pack, pack) }
        choices.append(BarcodePortion(kind: .hundred, amount: 100))
        return choices
    }

    /// The one that is most likely right: her own, then the maker's serving,
    /// then a pack for one, and 100 only when nothing better is known.
    static func first(among choices: [BarcodePortion], usual: Double?, measure: FoodMeasure) -> BarcodePortion.Kind {
        if usual != nil { return choices.contains { $0.kind == .usual } ? .usual : .hundred }
        if choices.contains(where: { $0.kind == .serving }) { return .serving }
        if let pack = choices.first(where: { $0.kind == .pack }), isForOne(pack.amount, measure) { return .pack }
        return .hundred
    }

    /// "5x84g", "20g *24 pcs", "x10 (350g)", "4 Buns (62.5g each)": the number
    /// on the pack is for several, so it says nothing about one.
    static func isSeveral(_ quantity: String?) -> Bool {
        guard let quantity = quantity?.lowercased() else { return false }
        return quantity.contains(/[x×*]\s*[0-9]/) || quantity.contains(/[0-9]\s*[x×*]/)
            || quantity.contains(/each|pcs|piece|pack|buns|bars|bags|sachets|capsules|حبة|حبات|قطع/)
    }
}

extension BarcodeProduct {
    /// Drinks are counted in ml. A serving in grams wins over a pack in ml
    /// (ice cream), because the serving is what the numbers were made for.
    var measure: FoodMeasure {
        // The library writes "g" beside a serving it doesn't have.
        let serving = statedServing == nil ? nil
            : FoodMeasure(unit: servingUnit) ?? FoodMeasure(written: servingSizeDescription)
        let pack = FoodMeasure(unit: packUnit) ?? FoodMeasure(written: quantity)
        return serving ?? pack ?? .grams
    }

    /// The size of a pack that holds one thing, in the product's own measure.
    var singlePack: Double? {
        guard let packAmount, packAmount > 0, !BarcodePortions.isSeveral(quantity),
              FoodMeasure(unit: packUnit) ?? FoodMeasure(written: quantity) ?? .grams == measure else { return nil }
        return packAmount
    }

    /// The serving the maker states, in grams or ml.
    var statedServing: Double? {
        let stated = servingQuantityGrams ?? servingSizeDescription.flatMap(BarcodeServingParser.grams)
        // More than a liter is the bottle, whatever the record says.
        guard let stated, stated > 0, stated <= 1000 else { return nil }
        return stated
    }

    /// Calories are known, but not every macro: worth showing, with a word about it.
    var missingMacros: [String] {
        let per100 = BarcodeProductMapper.per100Values(for: self)
        guard per100.kcal != nil else { return [] }
        return [("protein", per100.proteinGrams), ("carbs", per100.carbohydrateGrams), ("fat", per100.fatGrams)]
            .filter { $0.1 == nil }
            .map { $0.0 }
    }

    var hasCalories: Bool {
        BarcodeProductMapper.per100Values(for: self).kcal != nil
    }
}

/// A scanned or typed-in food on its way into the diary.
struct ScannedFood: Equatable, Sendable {
    var name: String
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var amount: Double
    var measure: FoodMeasure = .grams

    /// "330 ml", "37.5 g".
    var amountText: String {
        "\(ScannerScreen.gramsText(amount)) \(measure.rawValue)"
    }
}
