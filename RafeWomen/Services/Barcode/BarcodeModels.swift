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

    /// Badge copy shown on the result card.
    var badgeTitle: String {
        switch self {
        case .openFoodFacts: return "Open Food Facts · community data"
        case .usdaBranded: return "USDA Branded · verified"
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
        let unit = String(match.2 ?? "g").lowercased()
        guard let amount, amount > 0 else { return nil }
        return (amount, unit)
    }

    /// Grams for a serving string, when the unit is mass/volume we can
    /// normalize (g, ml ≈ g for beverages; anything else stays symbolic).
    static func grams(from text: String) -> Double? {
        guard let parsed = parse(text) else { return nil }
        switch parsed.unit {
        case "g", "gr", "gram", "grams", "غ", "غرام":
            return parsed.amount
        case "ml", "مل", "مللي":
            return parsed.amount
        case "kg":
            return parsed.amount * 1000
        case "l":
            return parsed.amount * 1000
        default:
            return nil
        }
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
}

// MARK: - Mapping into the app's existing model

enum BarcodeProductMapper {

    /// Best display name: app-language name first, then the generic
    /// product name, then brand + quantity. Arabic-first per app locale.
    static func displayName(name: String?, nameArabic: String?, brand: String?, quantity: String?) -> String {
        let preferred: String?
        if Locale.current.language.languageCode?.identifier == "ar" {
            preferred = nameArabic?.nonEmpty ?? name?.nonEmpty
        } else {
            preferred = name?.nonEmpty
        }
        if let preferred { return preferred }
        if let brand, let quantity {
            return "\(brand) \(quantity)".trimmingCharacters(in: .whitespaces)
        }
        return brand ?? quantity ?? "Unknown product"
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
            portionDescription: portionLabel(for: portionGrams),
            calories: nutrition.kcal ?? 0,
            proteinGrams: nutrition.proteinGrams ?? 0,
            carbohydrateGrams: nutrition.carbohydrateGrams ?? 0,
            fatGrams: nutrition.fatGrams ?? 0,
            fiberGrams: nutrition.fiberGrams
        )
    }

    private static func portionLabel(for grams: Double) -> String {
        let rounded = (grams * 10).rounded() / 10
        let formatted = rounded.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(rounded))
            : String(rounded)
        return "\(formatted) g"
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
    /// The source stays `.manual` because MealSource is part of the
    /// stored meal model and must not gain a case.
    func makeDraft(portionGrams: Double, mealType: MealType) -> MealDraft {
        let item = BarcodeProductMapper.foodItem(from: self, portionGrams: portionGrams)
        let analysis = MealAnalysisResult(
            title: name,
            calories: item.calories,
            proteinGrams: item.proteinGrams,
            carbohydrateGrams: item.carbohydrateGrams,
            fatGrams: item.fatGrams,
            fiberGrams: item.fiberGrams,
            summary: "Barcode \(gtin) · \(source.badgeTitle). Values come from the product database — please review.",
            status: .notAnalyzed,
            items: [item]
        )
        var draft = MealDraft(analysis: analysis, source: .manual)
        draft.mealType = mealType
        return draft
    }
}
