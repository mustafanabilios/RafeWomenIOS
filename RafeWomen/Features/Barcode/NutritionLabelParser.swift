//
//  NutritionLabelParser.swift
//  RafeWomen
//
//  Reads a nutrition table's OCR lines into editable numbers. Pure and
//  synchronous, so the whole thing is testable without a camera. The
//  parser never throws: an empty result is a valid answer and the form
//  simply starts empty.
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
    /// Field keys the form should highlight: kcal, protein, carbs, fat, fiber.
    var lowConfidence: Set<String> = []

    var isEmpty: Bool {
        kcal == nil && protein == nil && carbs == nil && fat == nil && fiber == nil
    }
}

enum NutritionLabelParser {

    // MARK: - Entry points

    static func parse(lines: [OCRLine]) -> ParsedNutritionLabel {
        let entries = lines
            .map { (text: normalize($0.text), top: 1 - $0.box.midY, x: $0.box.minX) }
            .filter { !$0.text.isEmpty }
            .sorted { first, second in
                if abs(first.top - second.top) > rowTolerance { return first.top < second.top }
                return first.x < second.x
            }
        guard !entries.isEmpty else { return ParsedNutritionLabel() }

        // Merge lines whose vertical centres are within a fraction of the page
        // height: labels often split "Energy" and its numbers into two boxes.
        var rows: [(text: String, top: CGFloat)] = []
        for entry in entries {
            if let last = rows.last, abs(last.top - entry.top) <= rowTolerance {
                rows[rows.count - 1].text += " " + entry.text
            } else {
                rows.append((entry.text, entry.top))
            }
        }

        return parse(rowTexts: rows.map(\.text))
    }

    /// Convenience for tests and for typed values, reading top to bottom.
    static func parse(text: [String]) -> ParsedNutritionLabel {
        parse(rowTexts: text.map(normalize))
    }

    // MARK: - Row parsing

    private static let rowTolerance: CGFloat = 0.012

    private static func parse(rowTexts: [String]) -> ParsedNutritionLabel {
        var label = ParsedNutritionLabel()
        guard !rowTexts.isEmpty else { return label }

        let has100gHeader = rowTexts.contains { isPer100gHeader($0) }
        var hasServingHeader = false
        var servingGrams: Double?

        for row in rowTexts where hasServingMarker(row) {
            hasServingHeader = true
            if servingGrams == nil, let grams = gramValue(in: row) {
                servingGrams = grams
            }
        }

        if has100gHeader {
            label.basis = .per100g
        } else if hasServingHeader || servingGrams != nil {
            label.basis = .perServing
        }
        label.servingGrams = servingGrams
        label.isLiquid = rowTexts.contains { contains($0, anyOf: ["100 ml", "100ml", "100 مل"]) }
            && !rowTexts.contains { contains($0, anyOf: ["100 g", "100g", "100 غ", "100 جم"]) }

        for row in rowTexts {
            // Basis headers and their numbers never become nutrients.
            if isPer100gHeader(row) { continue }

            if label.kcal == nil, contains(row, anyOf: energyWords) {
                if let kcal = energyValue(in: row) {
                    label.kcal = kcal
                    if isAmbiguous(row, has100gHeader: has100gHeader) { label.lowConfidence.insert("kcal") }
                }
                continue
            }

            if isIgnorable(row, for: carbWords, ignorable: carbIgnoreWords) { continue }
            if isIgnorable(row, for: fatWords, ignorable: fatIgnoreWords) { continue }

            let ambiguous = isAmbiguous(row, has100gHeader: has100gHeader)

            if label.protein == nil, contains(row, anyOf: proteinWords) {
                let parsed = firstNumber(in: row)
                label.protein = parsed
                if parsed != nil, ambiguous { label.lowConfidence.insert("protein") }
                continue
            }
            if label.carbs == nil, contains(row, anyOf: carbWords) {
                let parsed = firstNumber(in: row)
                label.carbs = parsed
                if parsed != nil, ambiguous { label.lowConfidence.insert("carbs") }
                continue
            }
            if label.fat == nil, contains(row, anyOf: fatWords) {
                let parsed = firstNumber(in: row)
                label.fat = parsed
                if parsed != nil, ambiguous { label.lowConfidence.insert("fat") }
                continue
            }
            if label.fiber == nil, contains(row, anyOf: fiberWords) {
                let parsed = firstNumber(in: row)
                label.fiber = parsed
                if parsed != nil, ambiguous { label.lowConfidence.insert("fiber") }
            }
        }

        // A label with macros but no energy line still deserves an estimate,
        // flagged so the form asks the user to check it.
        if label.kcal == nil,
           label.protein != nil || label.carbs != nil || label.fat != nil {
            let estimate = (label.protein ?? 0) * 4 + (label.carbs ?? 0) * 4 + (label.fat ?? 0) * 9
            if estimate > 0 {
                label.kcal = estimate
                label.lowConfidence.insert("kcal")
            }
        }

        applySanity(to: &label)
        return label
    }

    // MARK: - Sanity

    /// The same bounds the pipeline uses, so a photographed label can never
    /// show a number the databases would reject.
    private static func applySanity(to label: inout ParsedNutritionLabel) {
        let block = BarcodeNutrition(
            kcal: label.kcal,
            proteinGrams: label.protein,
            carbohydrateGrams: label.carbs,
            fatGrams: label.fat,
            fiberGrams: label.fiber
        )
        let clean = label.basis == .perServing
            ? BarcodeQuality.sanitized(block, servingGrams: label.servingGrams)
            : BarcodeQuality.sanitized(block)

        if block.kcal != nil, clean.kcal == nil {
            label.kcal = nil
            label.lowConfidence.insert("kcal")
        }
        if block.proteinGrams != nil, clean.proteinGrams == nil {
            label.protein = nil
            label.lowConfidence.insert("protein")
        }
        if block.carbohydrateGrams != nil, clean.carbohydrateGrams == nil {
            label.carbs = nil
            label.lowConfidence.insert("carbs")
        }
        if block.fatGrams != nil, clean.fatGrams == nil {
            label.fat = nil
            label.lowConfidence.insert("fat")
        }
        if block.fiberGrams != nil, clean.fiberGrams == nil {
            label.fiber = nil
            label.lowConfidence.insert("fiber")
        }
    }

    // MARK: - Numbers

    private static func firstNumber(in row: String) -> Double? {
        numbers(in: row).first
    }

    /// Energy in kcal. A specific kcal word wins over a generic "energy"
    /// row that also carries kilojoules ("Energy 2125 kJ / 508 kcal"); when
    /// only kJ is printed, it converts (÷ 4.184).
    private static func energyValue(in row: String) -> Double? {
        let plain = numbers(in: row).first
        if let kcal = numberAdjacent(to: kcalStrongWords, in: row) {
            return kcal
        }
        if numberAdjacent(to: kcalStrongWords, in: row) == nil,
           contains(row, anyOf: kcalStrongWords) {
            return plain
        }
        if let kilojoules = numberAdjacent(to: kjWords, in: row), kilojoules > 0 {
            return kilojoules / 4.184
        }
        return plain
    }

    /// Every number in a row, skipping percentages.
    static func numbers(in row: String) -> [Double] {
        var values: [Double] = []
        let characters = Array(row)
        var index = 0
        while index < characters.count {
            guard characters[index].isNumber else {
                index += 1
                continue
            }
            var token = ""
            var dotSeen = false
            while index < characters.count {
                let character = characters[index]
                if character.isNumber {
                    token.append(character)
                    index += 1
                } else if character == ".", !dotSeen {
                    dotSeen = true
                    token.append(character)
                    index += 1
                } else {
                    break
                }
            }
            var lookahead = index
            while lookahead < characters.count, characters[lookahead] == " " { lookahead += 1 }
            if lookahead < characters.count, characters[lookahead] == "%" { continue }
            if let value = Double(token) { values.append(value) }
        }
        return values
    }

    /// The number sitting next to a keyword ("508 kcal"), scanning left
    /// first because the value always precedes its unit.
    private static func numberAdjacent(to keywords: [String], in row: String) -> Double? {
        let words = row.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return nil }
        for (index, word) in words.enumerated() where keywords.contains(where: { word.contains($0) }) {
            var back = index - 1
            while back >= 0 {
                if let value = Double(words[back].trimmingCharacters(in: CharacterSet(charactersIn: ".,:"))) {
                    return value
                }
                back -= 1
            }
            var forward = index + 1
            while forward < words.count {
                if let value = Double(words[forward].trimmingCharacters(in: CharacterSet(charactersIn: ".,:"))) {
                    return value
                }
                forward += 1
            }
        }
        return nil
    }

    /// A grams value in a serving row ("Serving size 30 g").
    private static func gramValue(in row: String) -> Double? {
        let words = row.split(separator: " ").map(String.init)
        for (index, word) in words.enumerated() {
            guard let value = Double(word), value > 0, value < 5000 else { continue }
            guard index + 1 < words.count else { continue }
            let unit = words[index + 1]
            if unit.hasPrefix("g") || unit.hasPrefix("غ") || unit.hasPrefix("جم") {
                return value
            }
        }
        return nil
    }

    private static func isAmbiguous(_ row: String, has100gHeader: Bool) -> Bool {
        numbers(in: row).count >= 2 && !has100gHeader
    }

    // MARK: - Text normalization

    private static let arabicIndicDigits: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
        "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
        "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9",
    ]

    static func normalize(_ text: String) -> String {
        var characters = text.lowercased().map { arabicIndicDigits[$0] ?? $0 }
        for index in characters.indices {
            switch characters[index] {
            case "٫", ",":
                let before = index > 0 && characters[index - 1].isNumber
                let after = index + 1 < characters.count && characters[index + 1].isNumber
                if characters[index] == "٫" || (before && after) {
                    characters[index] = "."
                }
            case "<", "~", "≈":
                characters[index] = " "
            default:
                break
            }
        }
        return String(characters)
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .joined(separator: " ")
    }

    // MARK: - Vocabulary

    private static let kcalWords = [
        "kcal", "calories", "calorie", "energy",
        "سعرات", "السعرات الحرارية", "كيلو كالوري", "ك.كالوري", "كالوري", "الطاقة",
    ]
    /// Words that name kcal itself, used when a row also prints kilojoules.
    private static let kcalStrongWords = [
        "kcal", "calories", "calorie",
        "سعرات", "السعرات الحرارية", "كيلو كالوري", "ك.كالوري", "كالوري",
    ]
    private static let kjWords = ["kj", "كيلوجول", "كج"]
    private static let energyWords = kcalWords + kjWords
    private static let proteinWords = ["protein", "بروتين", "البروتين"]
    private static let carbWords = [
        "carbohydrate", "carbohydrates", "total carbohydrate", "carbs",
        "كربوهيدرات", "الكربوهيدرات", "النشويات",
    ]
    private static let carbIgnoreWords = ["of which", "sugars", "منها", "سكريات"]
    private static let fatWords = ["total fat", "fat", "دهون", "الدهون"]
    private static let fatIgnoreWords = [
        "saturated", "trans", "مشبعة", "المشبعة", "متحولة", "المتحولة",
    ]
    private static let fiberWords = ["fibre", "fiber", "dietary fiber", "ألياف", "الألياف"]

    private static let per100gPatterns = [
        "100 g", "100g", "100 ml", "100ml", "100 مل", "per 100", "لكل 100", "100 غ", "100 جم", "100 غرام",
    ]
    private static let servingMarkers = ["per serving", "serving size", "لكل حصة", "حجم الحصة", "الحصة"]

    private static func contains(_ row: String, anyOf words: [String]) -> Bool {
        words.contains { row.contains($0) }
    }

    private static func hasKcalWord(_ row: String) -> Bool {
        contains(row, anyOf: kcalWords)
    }

    private static func hasKjWord(_ row: String) -> Bool {
        contains(row, anyOf: kjWords)
    }
    private static func isPer100gHeader(_ row: String) -> Bool {
        contains(row, anyOf: per100gPatterns)
    }

    private static func hasServingMarker(_ row: String) -> Bool {
        contains(row, anyOf: servingMarkers)
    }

    /// Rows that mention a nutrient only as a sub-line ("of which sugars")
    /// belong to the line above, never to the field.
    private static func isIgnorable(_ row: String, for words: [String], ignorable: [String]) -> Bool {
        contains(row, anyOf: words) && contains(row, anyOf: ignorable)
    }
}
