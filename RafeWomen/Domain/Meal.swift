//
//  Meal.swift
//  RafeWomen
//
//  A logged meal. Every analysis result stays editable — AI output is
//  never treated as authoritative, which is why `userEditedAfterAnalysis`
//  and `analysisStatus` are first-class fields.
//

import Foundation
import SwiftData

/// The slot a meal belongs to.
enum MealType: String, Codable, CaseIterable, Identifiable {
    case breakfast
    case lunch
    case dinner
    case snack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "Breakfast"
        case .lunch: return "Lunch"
        case .dinner: return "Dinner"
        case .snack: return "Snack"
        }
    }

}

/// How the meal entered the app. Input methods converge into one
/// review screen, but the origin is kept for insight and trust.
enum MealSource: String, Codable {
    case manual
    case text
    case camera
    case barcode
    case saved
    /// Logged by speaking to the companion. The raw value is stored in
    /// `sourceRaw`, so this adds no property and no schema change.
    case voice
}

/// Lifecycle of an AI meal analysis. Analysis is optional and always
/// followed by human review before saving.
enum AnalysisStatus: String, Codable {
    case notAnalyzed
    case analyzing
    case analyzed
    case failed

    var title: String {
        switch self {
        case .notAnalyzed: return "Not analyzed"
        case .analyzing: return "Analyzing"
        case .analyzed: return "Analyzed"
        case .failed: return "Analysis failed"
        }
    }
}

@Model
final class Meal {

    // Defaults keep every attribute CloudKit-syncable (SwiftData iCloud
    // sync requires optional or defaulted attributes).
    var id: UUID = UUID()
    var createdAt: Date = Date.now

    private var mealTypeRaw: String = MealType.breakfast.rawValue
    var title: String = ""
    var calories: Double = 0
    var proteinGrams: Double = 0
    var carbohydrateGrams: Double = 0
    var fatGrams: Double = 0
    var fiberGrams: Double?
    var servingMultiplier: Double = 1

    // Internal (not private) so SwiftData predicates in repositories can
    // filter on the stored raw value directly.
    var sourceRaw: String = MealSource.manual.rawValue
    /// Local photo reference only. A photo selected for an estimate may
    /// be sent to Google's Gemini AI service after the user consents.
    var imageLocalIdentifier: String?

    private var analysisStatusRaw: String = AnalysisStatus.notAnalyzed.rawValue
    var userEditedAfterAnalysis: Bool = false
    var notes: String?
    var isPantryTemplate: Bool = false
    var pantrySlotCounted: Bool = false
    var pantrySavedAt: Date?
    /// JSON of a `MealBreakdownSnapshot` — the per-item breakdown the meal was
    /// logged with. Optional and additive: meals saved before it existed, and
    /// meals with no items, keep it nil.
    var breakdownData: Data?

    init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        mealType: MealType = .breakfast,
        title: String,
        calories: Double,
        proteinGrams: Double,
        carbohydrateGrams: Double,
        fatGrams: Double,
        fiberGrams: Double? = nil,
        source: MealSource = .manual,
        imageLocalIdentifier: String? = nil,
        analysisStatus: AnalysisStatus = .notAnalyzed,
        userEditedAfterAnalysis: Bool = false,
        notes: String? = nil,
        isPantryTemplate: Bool = false,
        pantrySlotCounted: Bool = false,
        pantrySavedAt: Date? = nil,
        servingMultiplier: Double = 1,
        breakdownData: Data? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.mealTypeRaw = mealType.rawValue
        self.title = title
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbohydrateGrams = carbohydrateGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
        self.sourceRaw = source.rawValue
        self.imageLocalIdentifier = imageLocalIdentifier
        self.analysisStatusRaw = analysisStatus.rawValue
        self.userEditedAfterAnalysis = userEditedAfterAnalysis
        self.notes = notes
        self.isPantryTemplate = isPantryTemplate
        self.pantrySlotCounted = pantrySlotCounted
        self.pantrySavedAt = pantrySavedAt
        self.servingMultiplier = servingMultiplier
        self.breakdownData = breakdownData
    }

    // MARK: - Typed accessors

    /// The stored per-item breakdown, if this meal kept one.
    var breakdown: MealBreakdownSnapshot? {
        MealBreakdownSnapshot.decoded(from: breakdownData)
    }

    var mealType: MealType {
        get { MealType(rawValue: mealTypeRaw) ?? .breakfast }
        set { mealTypeRaw = newValue.rawValue }
    }

    var source: MealSource {
        get { MealSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var analysisStatus: AnalysisStatus {
        get { AnalysisStatus(rawValue: analysisStatusRaw) ?? .notAnalyzed }
        set { analysisStatusRaw = newValue.rawValue }
    }
}
