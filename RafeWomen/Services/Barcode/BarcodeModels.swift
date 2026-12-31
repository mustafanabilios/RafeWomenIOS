//
//  BarcodeModels.swift
//  RafeWomen
//
//  Value types for the barcode pipeline: the normalized product record,
//  the typed lookup outcomes, serving-size parsing, the sanity check,
//  and the mapper into the app's existing FoodItem / draft model. The
//  data layer is never touched by the pipeline.
//

import Foundation

// MARK: - Product record

enum BarcodeSourceID: String, Codable, Sendable {
    case openFoodFacts = "open_food_facts"
    case usdaBranded = "usda_branded"
    /// A product the user taught Rafe herself, kept in BarcodeMemory.
    case userSaved = "user_saved"

    /// Badge copy shown on the result card.
    var badgeTitle: String {
        switch self {
        case .openFoodFacts: return "Open Food Facts · community data"
        case .usdaBranded: return "USDA Branded · verified"
        case .userSaved: return "Saved by you"
        }
    }
}

/// A nutrient block; every nutrient is optional so a missing value is
/// never presented as a zero.
struct BarcodeNutrition: Codable, Hashable, Sendable {
    var kcal: Double?
    var proteinGrams: Double?
    var carbohydrateGrams: Double?
    var fatGrams: Double?
    var fiberGrams: Double?
    var saltGrams: Double?
    var sodiumGrams: Double?

    /// COMPLETE = kcal (or kJ convertible, resolved at decode time),
    /// protein, carbs and fat present.
    var isComplete: Bool {
        kcal != nil
            && proteinGrams != nil
            && carbohydrateGrams != nil
            && fatGrams != nil
    }
}

struct BarcodeProduct: Codable, Hashable, Sendable {
    var gtin: String
    var name: String
    var brand: String?
    var quantity: String?
    var servingSizeDescription: String?
    /// Serving weight in grams when the source provides it numerically.
    var servingQuantityGrams: Double?
    var per100g: BarcodeNutrition
    var perServing: BarcodeNutrition?
    var source: BarcodeSourceID
    var fetchedAt: Date
    var lastModified: Date?
    var completeness: Double?
    var imageURL: URL?
    /// The pack's size and what it and the serving are measured in. Optional,
    /// so products kept on the phone before these existed still open.
    var packAmount: Double? = nil
    var packUnit: String? = nil
    var servingUnit: String? = nil
    /// Sanity-check flag computed by each source adapter; never blocks.
    var needsReview: Bool = false

    var isComplete: Bool {
        per100g.isComplete || perServing?.isComplete == true
    }
}

// MARK: - Outcomes and stages

enum BarcodeLookupError: Error, Equatable, Sendable {
    case network
    case rateLimited
    case offline
    case timeout
}

enum BarcodeLookupOutcome: Sendable {
    case found(BarcodeProduct)
    case partial(name: String, brand: String?)
    case notFound
    case invalidCode
    case failed(BarcodeLookupError)
}

/// Real pipeline events driving the waiting UI — never fabricated.
enum BarcodeLookupStage: Equatable, Sendable {
    case cache
    case openFoodFacts
    case usda
    case preparing
}

// MARK: - Serving-size parsing

enum BarcodeServingParser {

    /// Parses serving strings like "30 g", "1 cup (240 ml)" into a
    /// numeric amount and unit. Returns nil when nothing parseable.
    static func parse(_ text: String) -> (amount: Double, unit: String)? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = cleaned.firstMatch(of: /([0-9]+(?:[.,][0-9]+)?)\s*([a-zA-Z\x{0621}-\x{064A}]+)?/) else {
            return nil
        }
        let amount = Double(match.1.replacing(".", with: ".").replacing(",", with: "."))
        let unit = String(match.2 ?? "").lowercased()
        guard let amount, amount > 0 else { return nil }
        return (amount, unit)
    }

    /// Grams or ml for a serving string: the first weight or volume in it,
    /// so "1 cup (240 ml)" is 240 and "2 biscuits (30 g)" is 30. A number
    /// alone ("33") could be cl as well as g, and is left alone.
    static func grams(from text: String) -> Double? {
        for match in text.matches(of: /([0-9]+(?:[.,][0-9]+)?)\s*([a-zA-Z\x{0621}-\x{064A}]+)/) {
            guard let amount = Double(match.1.replacing(",", with: ".")), amount > 0 else { continue }
            switch match.2.lowercased() {
            case "g", "gr", "gram", "grams", "غ", "غرام", "جم", "ml", "مل", "مللي": return amount
            case "cl": return amount * 10
            case "dl": return amount * 100
            case "kg", "l", "liter", "litre", "لتر": return amount * 1000
            default: continue
            }
        }
        return nil
    }
}

// MARK: - Sanity check (never blocks, only flags)

enum BarcodeQuality {

    /// Flags "Please review" conditions per the pipeline spec. A flag
    /// never blocks the result.
    static func needsReview(_ product: BarcodeProduct) -> Bool {
        if let kcal = product.per100g.kcal, kcal > 900 { return true }

        let per100 = product.per100g
        if let kcal = per100.kcal {
            let predicted = (per100.proteinGrams ?? 0) * 4
                + (per100.carbohydrateGrams ?? 0) * 4
                + (per100.fatGrams ?? 0) * 9
            if predicted > 0, abs(kcal - predicted) / predicted > 0.2 { return true }
        }

        let macroSum = (per100.proteinGrams ?? 0)
            + (per100.carbohydrateGrams ?? 0)
            + (per100.fatGrams ?? 0)
        if macroSum > 100 { return true }

        return false
    }

    /// Drops impossible values to nil before a record is built — 100 g can
    /// never hold more than 100 g of a macro, and no food carries more than
    /// 950 kcal per 100 g. A block that ends up incomplete flows as
    /// `.partial` instead of showing a wrong number.
    static func sanitized(_ nutrition: BarcodeNutrition) -> BarcodeNutrition {
        var cleaned = nutrition
        if let kcal = cleaned.kcal, !(0...950).contains(kcal) { cleaned.kcal = nil }
        cleaned.proteinGrams = clampedMacro(cleaned.proteinGrams)
        cleaned.carbohydrateGrams = clampedMacro(cleaned.carbohydrateGrams)
        cleaned.fatGrams = clampedMacro(cleaned.fatGrams)
        cleaned.fiberGrams = clampedMacro(cleaned.fiberGrams)
        cleaned.saltGrams = clampedMacro(cleaned.saltGrams)
        let macroSum = (cleaned.proteinGrams ?? 0)
            + (cleaned.carbohydrateGrams ?? 0)
            + (cleaned.fatGrams ?? 0)
        if macroSum > 105 {
            // Impossible together, so none of them can be trusted.
            cleaned.proteinGrams = nil
            cleaned.carbohydrateGrams = nil
            cleaned.fatGrams = nil
        }
        return cleaned
    }

    /// Per-serving blocks obey the same rules once scaled to 100 g, and are
    /// left untouched when the serving weight is unknown.
    static func sanitized(_ nutrition: BarcodeNutrition, servingGrams: Double?) -> BarcodeNutrition {
        guard let servingGrams, servingGrams > 0 else { return nutrition }
        let per100 = sanitized(nutrition.scaled(by: 100 / servingGrams))
        var cleaned = nutrition
        if per100.kcal == nil { cleaned.kcal = nil }
        if per100.proteinGrams == nil { cleaned.proteinGrams = nil }
        if per100.carbohydrateGrams == nil { cleaned.carbohydrateGrams = nil }
        if per100.fatGrams == nil { cleaned.fatGrams = nil }
        if per100.fiberGrams == nil { cleaned.fiberGrams = nil }
        if per100.saltGrams == nil { cleaned.saltGrams = nil }
        return cleaned
    }

    private static func clampedMacro(_ value: Double?) -> Double? {
        guard let value, (0...100).contains(value) else { return nil }
        return value
    }
}

// MARK: - Mapping into the app's existing model

enum BarcodeProductMapper {

    /// Best display name across OFF's name fields: the app language first,
    /// then the plain name, then the other language, then a generic name,
    /// then brand + quantity. Arabic-first per app locale.
    static func displayName(
        name: String?,
        nameArabic: String?,
        nameEnglish: String?,
        genericName: String?,
        brand: String?,
        quantity: String?,
        languageCode: String? = Locale.current.language.languageCode?.identifier
    ) -> String {
        let arabicFirst = languageCode == "ar"
        let candidates = arabicFirst
            ? [nameArabic, name, nameEnglish, genericName]
            : [nameEnglish, name, nameArabic, genericName]
        if let preferred = candidates.compactMap({ $0?.nonEmpty }).first {
            return preferred
        }
        switch (primaryBrand(brand), quantity?.nonEmpty) {
        case let (brand?, quantity?):
            return "\(brand) \(quantity)".trimmingCharacters(in: .whitespaces)
        case let (brand?, nil):
            return brand
        case let (nil, quantity?):
            return quantity
        default:
            return "Unknown product"
        }
    }

    /// The two-name form kept for existing callers.
    static func displayName(name: String?, nameArabic: String?, brand: String?, quantity: String?) -> String {
        displayName(
            name: name,
            nameArabic: nameArabic,
            nameEnglish: nil,
            genericName: nil,
            brand: brand,
            quantity: quantity
        )
    }

    /// OFF stores brands comma separated ("Ferrero, Nutella").
    static func primaryBrand(_ brands: String?) -> String? {
        guard let brands else { return nil }
        return brands
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    /// "<brand> · <quantity>", or whichever of the two exists.
    static func subtitle(for product: BarcodeProduct) -> String? {
        switch (primaryBrand(product.brand), product.quantity?.nonEmpty) {
        case let (brand?, quantity?): return "\(brand) · \(quantity)"
        case let (brand?, nil): return brand
        case let (nil, quantity?): return quantity
        default: return nil
        }
    }

    /// The portion a product eats by default: its own serving when known,
    /// otherwise a plain 100 g.
    static func defaultPortionGrams(for product: BarcodeProduct) -> Double {
        let grams = product.servingQuantityGrams
            ?? product.servingSizeDescription.flatMap(BarcodeServingParser.grams)
            ?? 100
        return min(max(grams, 5), 1000)
    }

    /// Per-100 g values, derived from the serving block when the per-100
    /// block is incomplete and the serving weight is known.
    static func per100Values(for product: BarcodeProduct) -> BarcodeNutrition {
        if product.per100g.isComplete { return product.per100g }
        if let perServing = product.perServing,
           let servingGrams = product.servingQuantityGrams
            ?? product.servingSizeDescription.flatMap(BarcodeServingParser.grams),
           servingGrams > 0 {
            return perServing.scaled(by: 100 / servingGrams)
        }
        return product.per100g
    }

    /// The entry kept in BarcodeMemory for this product.
    static func memoryMeal(from product: BarcodeProduct) -> BarcodeMemory.Meal {
        let per100 = per100Values(for: product)
        var name = product.name
        if let brand = primaryBrand(product.brand),
           !name.localizedCaseInsensitiveContains(brand) {
            name += " · \(brand)"
        }
        return BarcodeMemory.Meal(
            name: name,
            kcalPer100: per100.kcal ?? 0,
            p: per100.proteinGrams ?? 0,
            c: per100.carbohydrateGrams ?? 0,
            f: per100.fatGrams ?? 0,
            grams: defaultPortionGrams(for: product),
            unit: product.measure.rawValue
        )
    }

    /// Nutrition for a portion in grams, preferring per-serving values
    /// scaled to the actual serving weight. Missing nutrients stay nil.
    static func nutrition(for product: BarcodeProduct, portionGrams: Double) -> BarcodeNutrition {
        if let perServing = product.perServing,
           let servingGrams = product.servingQuantityGrams ?? product.servingSizeDescription.flatMap(BarcodeServingParser.grams),
           servingGrams > 0 {
            let scale = portionGrams / servingGrams
            return perServing.scaled(by: scale)
        }
        return product.per100g.scaled(by: portionGrams / 100)
    }

    /// Builds a FoodItem for the chosen portion. Missing nutrients stay
    /// nil in FoodItem's optional fiber; the required macro fields use 0
    /// only when truly absent from every source, and the review screen
    /// lets the user correct anything before saving.
    static func foodItem(from product: BarcodeProduct, portionGrams: Double) -> FoodItem {
        let nutrition = nutrition(for: product, portionGrams: portionGrams)
        return FoodItem(
            name: product.name,
            portionDescription: portionLabel(for: portionGrams, product.measure),
            calories: nutrition.kcal ?? 0,
            proteinGrams: nutrition.proteinGrams ?? 0,
            carbohydrateGrams: nutrition.carbohydrateGrams ?? 0,
            fatGrams: nutrition.fatGrams ?? 0,
            fiberGrams: nutrition.fiberGrams
        )
    }

    private static func portionLabel(for grams: Double, _ measure: FoodMeasure) -> String {
        let rounded = (grams * 10).rounded() / 10
        let formatted = rounded.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(rounded))
            : String(rounded)
        return "\(formatted) \(measure.rawValue)"
    }
}

private extension String {
    var nonEmpty: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}

extension BarcodeNutrition {
    func scaled(by factor: Double) -> BarcodeNutrition {
        func scale(_ value: Double?) -> Double? { value.map { $0 * factor } }
        return BarcodeNutrition(
            kcal: scale(kcal),
            proteinGrams: scale(proteinGrams),
            carbohydrateGrams: scale(carbohydrateGrams),
            fatGrams: scale(fatGrams),
            fiberGrams: scale(fiberGrams),
            saltGrams: scale(saltGrams),
            sodiumGrams: scale(sodiumGrams)
        )
    }
}

// MARK: - Draft construction (uses the app's existing draft init)

extension BarcodeProduct {

    /// Builds the review draft through the existing
    /// `MealDraft(analysis:source:)` initializer, so barcode entries ride
    /// the exact same confirm-before-save review as every other input.
    /// The code and portion travel with the draft, so confirming the review
    /// teaches BarcodeMemory this product.
    func makeDraft(portionGrams: Double, mealType: MealType) -> MealDraft {
        let item = BarcodeProductMapper.foodItem(from: self, portionGrams: portionGrams)
        let analysis = MealAnalysisResult(
            title: name,
            calories: item.calories,
            proteinGrams: item.proteinGrams,
            carbohydrateGrams: item.carbohydrateGrams,
            fatGrams: item.fatGrams,
            fiberGrams: item.fiberGrams,
            summary: source == .userSaved
                ? "Your own numbers from last time."
                : "Barcode \(gtin) · \(source.badgeTitle). Values come from the product database — please review.",
            status: .notAnalyzed,
            items: [item]
        )
        var draft = MealDraft(analysis: analysis, source: .barcode)
        draft.mealType = mealType
        draft.barcodeCode = gtin
        draft.barcodeGrams = portionGrams
        return draft
    }
}
