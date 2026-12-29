//
//  MealBreakdownSnapshot.swift
//  RafeWomen
//
//  What grew in a meal: the per-item breakdown an analysis produced,
//  kept with the saved meal so it can be read again later on Home.
//  Stored as one optional JSON blob on `Meal` (`breakdownData`), so adding
//  it is a lightweight, additive schema change. Pure value types, no UI.
//

import Foundation

/// The persisted breakdown. Items are kept at the *base* serving (multiplier 1);
/// the meal's own `servingMultiplier` scales them when they are shown.
struct MealBreakdownSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int = MealBreakdownSnapshot.currentVersion
    var items: [FoodItem]
    var summary: String?
    var confidence: Double?
    var isModelGenerated: Bool = false

    /// JSON for storage. Nil when there is nothing to keep, so a meal
    /// without items never carries an empty blob.
    static func encoded(_ snapshot: MealBreakdownSnapshot?) -> Data? {
        guard let snapshot, !snapshot.items.isEmpty else { return nil }
        return try? JSONEncoder().encode(snapshot)
    }

    /// Reads a stored blob. Corrupt, empty or itemless data reads as nil —
    /// the meal then simply shows as a meal logged without a breakdown.
    static func decoded(from data: Data?) -> MealBreakdownSnapshot? {
        guard let data, !data.isEmpty,
              let snapshot = try? JSONDecoder().decode(MealBreakdownSnapshot.self, from: data),
              !snapshot.items.isEmpty
        else { return nil }
        return snapshot
    }
}

// MARK: - Leaves

/// One leaf on a meal's stem: an item, or the gap the user's own edit left.
struct MealBreakdownLeaf: Equatable, Identifiable, Sendable {
    /// Stable id of the synthetic "your adjustment" leaf.
    static let adjustmentID = UUID(uuidString: "00000000-0000-0000-0000-00000000AD11")!

    var id: UUID
    var name: String
    var portion: String?
    /// Calories at the meal's logged serving.
    var calories: Int
    var isAdjustment: Bool
}

enum MealBreakdownMath {

    /// Differences up to this share of the total are rounding noise and are
    /// folded into the largest item; anything bigger is shown as the user's own
    /// adjustment, so the leaves always add up to the stored total exactly.
    static let adjustmentTolerance = 0.02

    static func leaves(
        items: [FoodItem],
        multiplier: Double,
        totalCalories: Double
    ) -> [MealBreakdownLeaf] {
        let scale = multiplier.isFinite && multiplier > 0 ? multiplier : 1
        var rows: [MealBreakdownLeaf] = items.map { item in
            let portion = item.portionDescription?.trimmingCharacters(in: .whitespacesAndNewlines)
            return MealBreakdownLeaf(
                id: item.id,
                name: item.name.trimmingCharacters(in: .whitespacesAndNewlines),
                portion: portion.flatMap { $0.isEmpty ? nil : scale == 1 ? $0 : FoodAmount($0).times(scale).text },
                calories: max(0, Int((item.calories * scale).rounded())),
                isAdjustment: false
            )
        }
        guard !rows.isEmpty, totalCalories.isFinite else { return rows }

        let total = Int(totalCalories.rounded())
        let difference = total - rows.reduce(0) { $0 + $1.calories }
        if difference == 0 { return rows }

        let tolerance = max(1.0, Double(total) * adjustmentTolerance)
        if abs(Double(difference)) <= tolerance,
           let largest = rows.indices.max(by: { rows[$0].calories < rows[$1].calories }),
           rows[largest].calories + difference >= 0 {
            rows[largest].calories += difference
            return rows
        }

        rows.append(MealBreakdownLeaf(
            id: MealBreakdownLeaf.adjustmentID,
            name: "",
            portion: nil,
            calories: difference,
            isAdjustment: true
        ))
        return rows
    }
}

// MARK: - Source note

/// The honest one-line note under a grown stem: where the numbers came from.
enum StemSourceNote: Equatable, Sendable {
    case estimatedFromText
    case estimatedFromPhoto
    case estimatedEdited
    case addedByYou
    case spoken
    case barcode
    case pantry
    case noBreakdown

    static func make(
        source: MealSource,
        status: AnalysisStatus,
        editedByUser: Bool,
        hasBreakdown: Bool
    ) -> StemSourceNote {
        guard hasBreakdown else { return .noBreakdown }
        switch source {
        case .voice: return .spoken
        case .barcode: return .barcode
        case .saved: return .pantry
        case .manual: return .addedByYou
        case .text, .camera:
            if status != .analyzed { return .addedByYou }
            if editedByUser { return .estimatedEdited }
            return source == .camera ? .estimatedFromPhoto : .estimatedFromText
        }
    }

    /// Shown in the app's own voice, lower case like the rest of the garden copy.
    var line: String {
        switch self {
        case .estimatedFromText:
            return String(localized: "counted from what you wrote — your edit wins")
        case .estimatedFromPhoto:
            return String(localized: "counted from your photo — your edit wins")
        case .estimatedEdited:
            return String(localized: "counted from your meal, then edited by you")
        case .addedByYou:
            return String(localized: "added by you")
        case .spoken:
            return String(localized: "counted from what you said")
        case .barcode:
            return String(localized: "from the barcode")
        case .pantry:
            return String(localized: "from your pantry")
        case .noBreakdown:
            return String(localized: "logged before we kept breakdowns — new meals remember every item")
        }
    }
}
