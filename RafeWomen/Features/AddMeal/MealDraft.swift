//
//  MealDraft.swift
//  RafeWomen
//
//  The in-review meal. Every input method (describe, camera, scan,
//  saved meal, manual entry) produces one of these, and only the review
//  screen turns it into a stored Meal. Values shown from an analysis are
//  always editable suggestions, never authoritative numbers.
//

import Foundation

struct MealDraft: Hashable {
    var title: String = ""
    var mealType: MealType = MealDraft.guessedMealType()
    var calories: Double = 0
    var proteinGrams: Double = 0
    var carbohydrateGrams: Double = 0
    var fatGrams: Double = 0
    var fiberGrams: Double?
    var servingMultiplier: Double = 1
    var notes: String = ""
    /// Per-item breakdown from an analysis, shown animated on review.
    var items: [FoodItem] = []
    var source: MealSource = .manual
    var analysisStatus: AnalysisStatus = .notAnalyzed
    var analysisSummary: String?
    var userEditedAfterAnalysis = false
    var imageLocalIdentifier: String?
    /// The day this entry belongs to when the review confirms it.
    /// nil means "now" (today); Home passes its selected day so entries
    /// opened from a past day land on that day.
    var entryDate: Date? = nil
    /// Barcode origin is carried through review so a described product can
    /// be learned locally after the user confirms its final values.
    var barcodeCode: String? = nil
    var barcodeGrams: Double? = nil
    /// Optional analysis metadata used for cache refinements; review consumers
    /// keep their existing fields and value shape.
    var analysisConfidence: Double? = nil
    var analysisRefinementID: UUID? = nil
    var analysisIsModelGenerated: Bool = false
    var analysisRefreshToken: UUID? = nil
    /// Nobody could be asked: the numbers come from Rafe's own short food list.
    var isRoughGuess = false
    /// Her words, kept only with a rough guess so she can ask again from here.
    var wordsToAskAgain: String? = nil

    /// Sensible slot guess so the picker rarely needs adjusting.
    static func guessedMealType(for date: Date = .now) -> MealType {
        switch Calendar.current.component(.hour, from: date) {
        case 0..<11: return .breakfast
        case 11..<15: return .lunch
        case 15..<21: return .dinner
        default: return .snack
        }
    }

    /// The per-item breakdown to keep with the saved meal, or nil when this
    /// draft has no items (manual entry, a barcode with no parts, an old meal).
    var breakdownSnapshot: MealBreakdownSnapshot? {
        guard !items.isEmpty else { return nil }
        return MealBreakdownSnapshot(
            items: items,
            summary: analysisSummary,
            confidence: analysisConfidence,
            isModelGenerated: analysisIsModelGenerated
        )
    }

    /// What to remember under the pack's code: the amount as she confirmed it,
    /// and its numbers per 100. The draft has to be the one that is saved,
    /// with its totals at `servingMultiplier`.
    var barcodeMeal: BarcodeMemory.Meal {
        let written = items.compactMap { $0.portionDescription }.compactMap { RootNorm.grams(in: $0) }
        // The foods first: they follow her thumb on the review page. A size in
        // the name ("Bar 45 g") is the pack's, not hers, so it comes last.
        let foods = written.count == items.count ? written.reduce(0, +) : 0
        let once = foods > 0 ? foods
            : barcodeGrams ?? RootNorm.grams(in: notes) ?? RootNorm.grams(in: title) ?? 100
        let times = servingMultiplier.isFinite && servingMultiplier > 0 ? servingMultiplier : 1
        let amount = once.isFinite && once > 0 ? once * times : 100
        let measures = items.compactMap { FoodMeasure(written: $0.portionDescription) }
        return BarcodeMemory.Meal(
            name: title,
            kcalPer100: calories * 100 / amount,
            p: proteinGrams * 100 / amount,
            c: carbohydrateGrams * 100 / amount,
            f: fatGrams * 100 / amount,
            grams: amount,
            unit: measures.first?.rawValue
        )
    }

    /// Builds the stored meal once the user confirms the review.
    func makeMeal() -> Meal {
        Meal(
            createdAt: entryDate ?? .now,
            mealType: mealType,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            calories: calories,
            proteinGrams: proteinGrams,
            carbohydrateGrams: carbohydrateGrams,
            fatGrams: fatGrams,
            fiberGrams: fiberGrams,
            source: source,
            imageLocalIdentifier: imageLocalIdentifier,
            analysisStatus: analysisStatus,
            userEditedAfterAnalysis: userEditedAfterAnalysis,
            notes: notes.isEmpty ? nil : notes,
            servingMultiplier: servingMultiplier,
            breakdownData: MealBreakdownSnapshot.encoded(breakdownSnapshot)
        )
    }

    /// An empty draft for an input method that builds it item by item, such
    /// as Talk to log, where no single analysis produced the whole meal.
    init(source: MealSource) {
        self.init()
        self.source = source
    }

    /// Pre-fills the review from an analysis result.
    init(analysis: MealAnalysisResult, source: MealSource, imageLocalIdentifier: String? = nil) {
        self.init()
        title = analysis.title
        calories = analysis.calories
        proteinGrams = analysis.proteinGrams
        carbohydrateGrams = analysis.carbohydrateGrams
        fatGrams = analysis.fatGrams
        fiberGrams = analysis.fiberGrams
        items = analysis.items
        self.source = source
        analysisStatus = analysis.status
        analysisSummary = analysis.summary
        analysisConfidence = analysis.confidence
        analysisRefinementID = analysis.refinementID
        analysisIsModelGenerated = analysis.isModelGenerated ?? false
        isRoughGuess = analysis.isRoughGuess ?? false
        self.imageLocalIdentifier = imageLocalIdentifier
    }

    /// Pre-fills the review from a saved meal template.
    init(from meal: Meal) {
        self.init()
        title = meal.title
        mealType = meal.mealType
        calories = meal.calories
        proteinGrams = meal.proteinGrams
        carbohydrateGrams = meal.carbohydrateGrams
        fatGrams = meal.fatGrams
        fiberGrams = meal.fiberGrams
        servingMultiplier = meal.servingMultiplier
        notes = meal.notes ?? ""
        source = .saved
        analysisStatus = .notAnalyzed
        // Carry the breakdown through reuse (pantry, log again) so it is not lost.
        if let snapshot = meal.breakdown {
            items = snapshot.items
            analysisConfidence = snapshot.confidence
            analysisIsModelGenerated = snapshot.isModelGenerated
        }
    }

    private init() {}
}
