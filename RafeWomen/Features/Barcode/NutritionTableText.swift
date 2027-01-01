//
//  NutritionTableText.swift
//  RafeWomen
//
//  The words and numbers of a nutrition table, whatever it is written in:
//  English, Arabic, French, Turkish and the other languages that share a pack.
//  Everything here was tried on photos of real labels (release/labels_score.swift).
//

import CoreGraphics
import Foundation

/// The rows of a table Rafe cares about. Saturated fat, sugars, salt and the
/// rest are `.other`: they hold a place, so their numbers never count as fat.
enum TableRow: Hashable {
    case energy, protein, carbs, fat, fiber, other
}

/// A number as it is printed.
struct PrintedNumber {
    enum Unit { case none, grams, millilitres, milligrams, percent, kcal, kilojoules }

    let id: Int
    let value: Double
    let unit: Unit
    let written: String
    let range: NSRange
    /// Its middle, across the page.
    let x: Double

    var hasPoint: Bool { written.contains(".") }

    /// What else may have been printed, when the numbers don't add up: a "g"
    /// read as a 9, or a point that was missed.
    var alternatives: [Double] {
        var others: [Double] = []
        if unit == .none, written.count >= 2, written.hasSuffix("9") {
            others.append(Double(written.dropLast().filter { $0 != " " }.trimmingCharacters(in: ["."])) ?? 0)
        }
        if !hasPoint, value >= 10 { others.append(value / 10) }
        return others
    }
}

/// One line of the table, straightened, with its words folded.
struct TableLine {
    struct Name {
        let row: TableRow
        let range: NSRange
    }

    let index: Int
    let text: NSString
    let left: Double
    let right: Double
    let y: Double
    let height: Double
    let isArabic: Bool
    let names: [Name]
    let numbers: [PrintedNumber]
    let namesServing: Bool
    /// Ingredients, advice, the day's 2000 kcal: nothing of the table.
    let isNoise: Bool

    init(index: Int, text folded: String, left: Double, right: Double, y: Double, height: Double) {
        let text = folded as NSString
        let isArabic = TableText.arabicLetter.matches(text)
        self.index = index
        self.text = text
        self.left = left
        self.right = right
        self.y = y
        self.height = height
        self.isArabic = isArabic
        isNoise = TableText.noise.contains { text.range(of: $0).location != NSNotFound }
        names = isNoise ? [] : TableText.names(in: text)
        namesServing = TableText.serving.matches(text)
        numbers = TableText.numbers(in: text, line: index) { range in
            Self.place(of: range, in: text, left: left, right: right, isArabic: isArabic)
        }
    }

    /// Where some letters of the line are, across the page.
    func place(of range: NSRange) -> Double {
        Self.place(of: range, in: text, left: left, right: right, isArabic: isArabic)
    }

    private static func place(of range: NSRange, in text: NSString, left: Double, right: Double, isArabic: Bool) -> Double {
        var share = (Double(range.location) + Double(range.length) / 2) / Double(max(1, text.length))
        if isArabic { share = 1 - share }
        return left + share * (right - left)
    }
}

/// A regular expression that is known to be right when the app is built.
struct TablePattern {
    private let expression: NSRegularExpression

    init(_ pattern: String) {
        expression = try! NSRegularExpression(pattern: pattern)
    }

    func all(in text: NSString) -> [NSTextCheckingResult] {
        expression.matches(in: text as String, range: NSRange(location: 0, length: text.length))
    }

    func first(in text: NSString) -> NSTextCheckingResult? {
        expression.firstMatch(in: text as String, range: NSRange(location: 0, length: text.length))
    }

    func matches(_ text: NSString) -> Bool { first(in: text) != nil }

    /// A match that begins exactly at this place.
    func match(in text: NSString, at location: Int) -> NSTextCheckingResult? {
        guard location <= text.length else { return nil }
        return expression.firstMatch(
            in: text as String,
            options: [.anchored, .withTransparentBounds],
            range: NSRange(location: location, length: text.length - location)
        )
    }

    func replacing(in text: String, with template: String) -> String {
        expression.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template
        )
    }
}

enum TableText {

    // MARK: - Folding

    /// One spelling for every way of writing a word or a number.
    static func folded(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars {
            switch scalar.value {
            case 0x064B...0x0652, 0x0640, 0x200E, 0x200F, 0x202A...0x202E, 0x2066...0x2069, 0x0300...0x036F:
                continue
            case 0x0660...0x0669:
                scalars.append(Unicode.Scalar(0x30 + scalar.value - 0x0660) ?? scalar)
            case 0x06F0...0x06F9:
                scalars.append(Unicode.Scalar(0x30 + scalar.value - 0x06F0) ?? scalar)
            default:
                scalars.append(plainLetters[scalar] ?? scalar)
            }
        }
        var line = String(scalars)
        line = arabicPoint.replacing(in: line, with: ".")
        line = commaPoint.replacing(in: line, with: ".")
        line = letterAfterDigit.replacing(in: line, with: "1")
        line = letterBeforeDigit.replacing(in: line, with: "1")
        line = leaders.replacing(in: line, with: " ")
        return line
    }

    private static let plainLetters: [Unicode.Scalar: Unicode.Scalar] = Dictionary(
        uniqueKeysWithValues: zip(
            "أإآىةéèêëàâîïôûùçğşıöüäíóáñúß".unicodeScalars,
            "ااايهeeeeaaiiouucgsiouaioanus".unicodeScalars
        )
    )
    private static let arabicPoint = TablePattern(#"(?<=\d)\s?[،٫](?=\d)"#)
    private static let commaPoint = TablePattern(#"(?<=\d),(?=\d)"#)
    /// "1lg" is 11 g.
    private static let letterAfterDigit = TablePattern(#"(?<=\d)\s?[li|](?=\s?(?:g|غ)(?![a-z]))"#)
    private static let letterBeforeDigit = TablePattern(#"(?<![a-z\d])[li|](?=\d+(?:\.\d+)?\s?(?:g|غ)(?![a-z]))"#)
    private static let leaders = TablePattern(#"[.·…]{2,}"#)

    // MARK: - Amounts

    static let arabicLetter = TablePattern("[\u{0621}-\u{064A}]")
    static let hundred = TablePattern(
        #"(?<![\d.])1[0o]{2}\s?(?:g(?![a-z]{3})|gram|ml|m1|غ|ج|مل|جم|غم|جرام|غرام)|(?:per|pour|لكل|par|je|por|fur)\s?100(?!\d)"#
    )
    static let hundredMillilitres = TablePattern(#"(?<![\d.])1[0o]{2}\s?(?:ml|m1|مل)"#)
    /// A heading for another amount: "per 30 g", "لكل 250 مل".
    static let perAmount = TablePattern(
        #"(?:per|pour|por|pro|je|le|لكل|par|/)\s?\(?\s?(\d{1,3}(?:\.\d+)?)\s?(?:g(?![a-z]{3})|ml|غ|جم|مل|غرام|جرام)"#
    )
    static let serving = TablePattern(
        #"serving|(?<!pre)serve\b|portion|porsiyon|portie|porzione|racion|حصه|وجبه|للحبه|كوب"#
            + #"|per\s(?:bar|pack|biscuit|piece|cookie|slice|can|bottle|sachet|cup|glass)"#
            + #"|لكل\s(?:علبه|عبوه|قطعه|حبه)|par\s(?:biscuit|barre|tranche)|adet|dilim|bardak|tranche"#
    )
    static let amount = TablePattern(
        #"(?<![\d.])(\d+(?:\.\d+)?)\s?(g(?![a-z]{3})|gr\b|gm\b|gram|ml(?![a-z])|غ|جم|مل(?![\u0621-\u064a])|جرام|غرام)"#
    )

    // MARK: - Numbers

    private static let number = TablePattern(
        #"(?<![a-z\d])(%\s?)?(?:[<~≈≤]\s?)?((?:[1-9] \d{3}(?=\s?k)|\d+)(?:\.\s?\d+)?|o(?=\s?(?:g|mg|%|غ|جم)))"#
    )
    private static let kcalWord =
        #"(?:k\s?ca[l1i]|xcal|cal(?:ories|orie)?s?\b|كيلو\s?كالور[يى]|كالور[يى]|ك\.?\s?كالوري|سعر|كيلوحريره|kkal)"#
    private static let kilojouleWord = #"(?:k\s?j|كيلو\s?جول|كج|ك\.?\s?ج)"#
    private static let kcalAfter = TablePattern(#"\s?\)?\s?"# + kcalWord)
    private static let kilojoulesAfter = TablePattern(#"\s?\)?\s?"# + kilojouleWord)
    static let kcal = TablePattern(kcalWord)
    static let kilojoules = TablePattern(kilojouleWord)
    private static let unit = TablePattern(
        #"\s?(%|٪|mg|mcg|ug|µg|me/|مجم|ملغ|مغ|ملج|ملقم|ميلي|g(?![a-z]{3})|gram|غرا|جرا|غم|غ|جم|ج(?![\u0621-\u064a])"#
            + #"|ml(?![a-z])|مل(?![\u0621-\u064a]))"#
    )
    private static let small: Set<String> = ["mg", "mcg", "ug", "µg", "me/", "مجم", "ملغ", "مغ", "ملج", "ملقم", "ميلي"]

    static func numbers(in text: NSString, line: Int, place: (NSRange) -> Double) -> [PrintedNumber] {
        number.all(in: text).enumerated().compactMap { order, match in
            let range = match.range(at: 2)
            let written = text.substring(with: range)
            guard let value = written == "o" ? 0 : Double(written.filter { $0 != " " }) else { return nil }
            let end = NSMaxRange(range)
            var found = PrintedNumber.Unit.none
            if match.range(at: 1).location != NSNotFound {
                found = .percent
            } else if kcalAfter.match(in: text, at: end) != nil {
                found = .kcal
            } else if kilojoulesAfter.match(in: text, at: end) != nil {
                found = .kilojoules
            } else if let after = unit.match(in: text, at: end) {
                let word = text.substring(with: after.range(at: 1))
                if word == "%" || word == "٪" {
                    found = .percent
                } else if small.contains(word) {
                    found = .milligrams
                } else if word == "ml" || word == "مل" {
                    found = .millilitres
                } else {
                    found = .grams
                }
            }
            return PrintedNumber(id: line * 1000 + order, value: value, unit: found, written: written,
                                 range: range, x: place(range))
        }
    }

    /// Letters left once the numbers and their units are gone: a box of
    /// numbers has hardly any.
    static func lettersBesideNumbers(in text: NSString) -> Int {
        let bare = unit.replacing(in: number.replacing(in: text as String, with: " "), with: " ")
        return bare.unicodeScalars.filter { ("a"..."z").contains($0) || (0x0621...0x064A).contains($0.value) }.count
    }

    // MARK: - Names

    static let noise = [
        "ingredient", "المكونات", "المحتويات", "daily", "اليوميه", "اليومي", "diet", "نظام غذائي",
        "matiere seche", "fat free", "low fat", "may contain", "contains", "calories a day",
    ]
    private static let others = [
        "saturat", "satures", "sature ", "doymus", "gesattigt", "saturi", "saturad", "مشبع", "trans", "متحول",
        "mono", "poly", "cholest", "colest", "kolest", "كولسترول", "كوليسترول", "كولستيرول", "كوليستيرول",
        "sodium", "sodyum", "صوديوم", "salt", "ملح", "الاملاح", "tuz", "sel ", "sugar", "sucre", "seker", "zucker",
        "zuccheri", "azucar", "سكر", "starch", "amidon", "nisasta", "polyol", "alcohol", "vitamin", "فيتامين",
        "calcium", "كالسيوم", "iron", "حديد", "potassium", "بوتاسيوم", "phosph", "magnes", "from fat", "من الدهون",
        "omega", "اوميجا", "اوميغا",
    ]
    private static let words: [(TableRow, [String])] = [
        (.fiber, ["fibre", "fiber", "fber", "lif", "ballaststoffe", "fibra", "الياف", "لياف"]),
        (.protein, ["protein", "eiweis", "بروتين", "برونين", "بروتبن", "proteln", "protel"]),
        (.carbs, [
            "carbohydr", "carbohyd", "carbs", "glucide", "karbonhidrat", "karbonh", "kohlenhydrat", "carboidrat",
            "hidratos", "كربوهيد", "كاربوهيد", "كربوهدر", "هيدرات الكربون", "نشويات",
        ]),
        (.fat, [
            "matieres grasses", "matiere grasse", "mat. grasses", "mat grasses", "grasses", "matieres", "fat", "lipide",
            "graisses", "yag", "fett", "grassi", "grasas", "دهون", "دهن", "الدسم",
        ]),
        (.energy, [
            "energy", "energie", "enerji", "energia", "calorie", "kcal", "kilocal", "brennwert", "طاقه", "سعرات", "سعره",
            "سعر حراري", "كالوري", "حراريه", "kj", "kalori",
        ]),
    ]
    /// Short words that also hide inside longer ones.
    private static let wholeStart: Set<String> = ["lif", "yag", "fat", "fett", "kj", "grasses"]
    private static let wholeEnd: Set<String> = ["lif", "fat", "fett"]
    private static let digitBefore = TablePattern(#"\d\s?$"#)
    private static let breaks = TablePattern(#"[\d,:/|(]"#)

    /// What a line names, in the order it is written.
    static func names(in text: NSString) -> [TableLine.Name] {
        let asides = others.flatMap { places(of: $0, in: text) }
        var hits: [TableLine.Name] = []
        for (row, spellings) in words {
            for word in spellings {
                for range in places(of: word, in: text) {
                    let end = NSMaxRange(range)
                    if wholeStart.contains(word), isLetter(in: text, at: range.location - 1) { continue }
                    if wholeEnd.contains(word), isLetter(in: text, at: end) { continue }
                    // "508 kcal": a unit there, not a name.
                    if row == .energy, digitBefore.matches(text.substring(to: range.location) as NSString) { continue }
                    let isArabic = (0x0621...0x064A).contains(text.character(at: range.location))
                    let isAside = [.fat, .carbs, .fiber].contains(row) && asides.contains { aside in
                        // "saturated fat" before the word, "دهون مشبعة" after it.
                        if isArabic {
                            let gap = aside.location - end
                            return gap >= 0 && gap <= 14
                                && !breaks.matches(text.substring(with: NSRange(location: end, length: gap)) as NSString)
                        }
                        let gap = range.location - NSMaxRange(aside)
                        return gap >= 0 && gap <= 6
                            && !breaks.matches(text.substring(with: NSRange(location: NSMaxRange(aside), length: gap)) as NSString)
                    }
                    hits.append(TableLine.Name(row: isAside ? .other : row, range: range))
                }
            }
        }
        hits += asides.map { TableLine.Name(row: .other, range: $0) }
        hits.sort { first, second in
            if first.range.location != second.range.location { return first.range.location < second.range.location }
            return first.range.length > second.range.length
        }
        var kept: [TableLine.Name] = []
        for hit in hits where hit.range.location >= (kept.last.map { NSMaxRange($0.range) } ?? 0) {
            kept.append(hit)
        }
        return kept
    }

    private static func places(of word: String, in text: NSString) -> [NSRange] {
        var found: [NSRange] = []
        var start = 0
        while start < text.length {
            let range = text.range(of: word, options: .literal, range: NSRange(location: start, length: text.length - start))
            guard range.location != NSNotFound else { break }
            found.append(range)
            start = range.location + 1
        }
        return found
    }

    private static func isLetter(in text: NSString, at index: Int) -> Bool {
        guard index >= 0, index < text.length, let scalar = Unicode.Scalar(text.character(at: index)) else { return false }
        return CharacterSet.letters.contains(scalar)
    }
}
