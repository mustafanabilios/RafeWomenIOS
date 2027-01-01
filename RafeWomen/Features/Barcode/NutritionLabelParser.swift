//
//  NutritionLabelParser.swift
//  RafeWomen
//
//  Turns what the camera read on a nutrition table into numbers. A pack is
//  round and a photo leans, tables have two columns, two scripts and lines
//  the reader missed. So several readings are tried, and the calories decide:
//  protein and carbs are 4 a gram and fat is 9, and only the right reading
//  adds up. Pure and synchronous, so all of it is testable without a camera.
//  It never throws: an empty result is a valid answer.
//

import CoreGraphics
import Foundation

struct ParsedNutritionLabel: Equatable, Sendable {
    enum Basis: Equatable, Sendable {
        case per100g
        case perServing
    }

    var basis: Basis = .per100g
    var servingGrams: Double?
    var kcal: Double?
    var protein: Double?
    var carbs: Double?
    var fat: Double?
    var fiber: Double?
    /// The table counts per 100 ml: a drink.
    var isLiquid = false
    /// No heading says what the numbers are for; 100 g is a guess.
    var isBasisGuessed = false
    /// Field keys the form should highlight: kcal, protein, carbs, fat, fiber.
    var lowConfidence: Set<String> = []
    /// The field that wasn't readable and was worked out from the calories.
    var workedOut: String?
    /// Calories, protein, carbs and fat were all read as printed, and agree.
    var addsUp = false

    var isEmpty: Bool {
        kcal == nil && protein == nil && carbs == nil && fat == nil && fiber == nil
    }

    /// Calories, protein, carbs and fat are all here.
    var isComplete: Bool {
        kcal != nil && protein != nil && carbs != nil && fat != nil
            && (basis == .per100g || (servingGrams ?? 0) > 0)
    }
}

enum NutritionLabelParser {

    // MARK: - Entry points

    /// `aspect` is the picture's width over its height: boxes come as shares
    /// of each side, and distances across and down have to be comparable.
    static func parse(lines: [OCRLine], aspect: Double = 1) -> ParsedNutritionLabel {
        NutritionTable(lines: straightened(lines, aspect: aspect)).best()
    }

    static func parse(_ page: OCRPage) -> ParsedNutritionLabel {
        parse(lines: page.lines, aspect: page.aspect)
    }

    /// Lines without a place, one row under the other.
    static func parse(text: [String]) -> ParsedNutritionLabel {
        parse(lines: text.enumerated().map { index, line in
            OCRLine(text: line, box: CGRect(x: 0, y: -0.06 * Double(index), width: 0.015 * Double(line.count), height: 0.03))
        })
    }

    /// Protein and carbs are 4 kcal a gram and fat is 9. Close enough counts:
    /// packs round every number.
    static func addsUp(_ label: ParsedNutritionLabel) -> Bool {
        guard let kcal = label.kcal, let protein = label.protein, let carbs = label.carbs, let fat = label.fat else { return false }
        return NutritionTable.addsUp(kcal, [.protein: protein, .carbs: carbs, .fat: fat], fiber: label.fiber ?? 0)
    }

    /// The page turned upright by the lean of its longer lines, y growing down.
    private static func straightened(_ lines: [OCRLine], aspect: Double) -> [TableLine] {
        struct Box {
            let text: String
            let corners: [(x: Double, y: Double)]
        }
        let boxes = lines.map { line in
            Box(text: line.text, corners: [line.topLeft, line.topRight, line.bottomLeft, line.bottomRight].map {
                (Double($0.x) * aspect, 1 - Double($0.y))
            })
        }
        var leans: [(angle: Double, weight: Double)] = []
        for box in boxes {
            let (dx, dy) = (box.corners[1].x - box.corners[0].x, box.corners[1].y - box.corners[0].y)
            let width = hypot(dx, dy)
            let height = hypot(box.corners[2].x - box.corners[0].x, box.corners[2].y - box.corners[0].y)
            if height > 0, width > 3 * height { leans.append((atan2(dy, dx), width)) }
        }
        leans.sort { $0.angle < $1.angle }
        let half = leans.reduce(0) { $0 + $1.weight } / 2
        var lean = 0.0
        var passed = 0.0
        for entry in leans {
            passed += entry.weight
            if passed >= half {
                lean = entry.angle
                break
            }
        }
        let (cosine, sine) = (cos(-lean), sin(-lean))
        return boxes.enumerated().map { index, box in
            let corners = box.corners.map { (x: $0.x * cosine - $0.y * sine, y: $0.x * sine + $0.y * cosine) }
            let heights = corners.map(\.y).sorted()
            return TableLine(
                index: index,
                text: TableText.folded(box.text),
                left: corners.map(\.x).min() ?? 0,
                right: corners.map(\.x).max() ?? 0,
                y: heights.reduce(0, +) / 4,
                height: max(0.0005, (heights[2] + heights[3] - heights[0] - heights[1]) / 2)
            )
        }
    }
}
