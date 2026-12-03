//
//  FoodUnitNormalizer.swift
//  RafeWomen
//
//  One meaning, one spelling. People write the same amount in many ways:
//  "200 جرام", "200 جم", "200 غم", "200g", "200 grams", "२०० ग्राम". The
//  analysis (local pantry match, cache key and the text sent to the model)
//  must not depend on which spelling they happened to pick, so every amount
//  is rewritten to one canonical form before analysis:
//
//      weight   → "200 g" / "1.5 kg"   (oz, lb, jin and liang are converted to g)
//      volume   → "250 ml"             (l, dl, cl and fl oz are converted to ml)
//      kitchen  → "2 cup" / "2 tbsp" / "1 tsp"
//      energy   → "500 kcal"
//
//  Covered: English, Mandarin Chinese, Hindi, Spanish, Arabic, French, Bengali,
//  Portuguese, Russian and Urdu, plus the digits of those scripts. To add a
//  spelling or a language, add tokens to `spellings` below; nothing else changes.
//
//  In a token, " " means "optional space" and "." means "optional dot", so
//  "ст.л" also matches "ст. л." and "ст л". Matching is case-insensitive and only
//  fires on an amount (a number directly before the unit), except for the long
//  spoon and cup phrases, which are unambiguous on their own.
//

import Foundation

enum FoodUnitNormalizer {

    /// The text with every amount spelled the canonical way. Text without an
    /// amount comes back unchanged; normalizing twice gives the same result.
    static func normalize(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var value = text.precomposedStringWithCanonicalMapping
        value = asciiDigits(in: stripArabicMarks(in: value))

        value = rewrite(compiled.amount, in: value) { match, source in
            let unitRange = match.range(at: 2).location != NSNotFound ? match.range(at: 2) : match.range(at: 3)
            guard unitRange.location != NSNotFound,
                  let unit = compiled.lookup[key(source.substring(with: unitRange))],
                  let number = parse(source.substring(with: match.range(at: 1)),
                                     groupsAreThousands: unit.groupsAreThousands)
            else { return nil }
            return unit.render(number)
        }
        value = rewrite(compiled.phrase, in: value) { match, source in
            compiled.lookup[key(source.substring(with: match.range(at: 1)))]?.householdWord
        }
        return value
    }

    // MARK: - Units

    private enum Unit {
        case grams(Double)          // factor to grams
        case kilograms
        case milliliters(Double)    // factor to millilitres
        case cup
        case tablespoon
        case teaspoon
        case kilocalories

        /// "1,500 g" is fifteen hundred grams; "1,500 kg" is one and a half.
        var groupsAreThousands: Bool {
            switch self {
            case .grams(let factor): return factor == 1
            case .milliliters(let factor): return factor == 1
            case .kilocalories: return true
            default: return false
            }
        }

        /// The word a long cup or spoon phrase becomes when no number is given.
        var householdWord: String? {
            switch self {
            case .cup: return "cup"
            case .tablespoon: return "tbsp"
            case .teaspoon: return "tsp"
            default: return nil
            }
        }

        func render(_ number: Double) -> String {
            switch self {
            case .grams(let factor):
                return FoodUnitNormalizer.format(number * factor, rounded: factor != 1) + " g"
            case .kilograms:
                return FoodUnitNormalizer.format(number, rounded: false) + " kg"
            case .milliliters(let factor):
                return FoodUnitNormalizer.format(number * factor, rounded: factor != 1) + " ml"
            case .cup:
                return FoodUnitNormalizer.format(number, rounded: false) + " cup"
            case .tablespoon:
                return FoodUnitNormalizer.format(number, rounded: false) + " tbsp"
            case .teaspoon:
                return FoodUnitNormalizer.format(number, rounded: false) + " tsp"
            case .kilocalories:
                return FoodUnitNormalizer.format(number, rounded: false) + " kcal"
            }
        }
    }

    private struct Spelling {
        let unit: Unit
        let tokens: [String]
    }

    // MARK: - Spellings

    private static let spellings: [Spelling] = [
        Spelling(unit: .grams(1), tokens: ["g", "gm", "gms", "gr", "grs", "gram", "grams", "gramme", "grammes"]),
        Spelling(unit: .grams(1), tokens: ["gramo", "gramos", "grama", "gramas"]),
        Spelling(unit: .grams(1), tokens: ["г", "гр", "грамм", "грамма", "граммов", "граммы"]),
        Spelling(unit: .grams(1), tokens: ["جرام", "جرامات", "جراما", "غرام", "غرامات", "غراما", "جم", "غم", "جر", "غر", "ج", "غ"]),
        Spelling(unit: .grams(1), tokens: ["ग्राम", "ग्रा", "ग्राम्", "ग्रम"]),
        Spelling(unit: .grams(1), tokens: ["গ্রাম", "গ্রা"]),
        Spelling(unit: .grams(1), tokens: ["گرام", "گرامز"]),
        Spelling(unit: .grams(1), tokens: ["克", "公克"]),
        Spelling(unit: .grams(500), tokens: ["斤"]),
        Spelling(unit: .grams(50), tokens: ["两"]),
        Spelling(unit: .kilograms, tokens: ["kg", "kgs", "kilo", "kilos", "kilogram", "kilograms", "kilogramme", "kilogrammes"]),
        Spelling(unit: .kilograms, tokens: ["kilogramo", "kilogramos", "quilo", "quilos", "quilograma", "quilogramas"]),
        Spelling(unit: .kilograms, tokens: ["кг", "кило", "килограмм", "килограмма", "килограммов", "килограммы"]),
        Spelling(unit: .kilograms, tokens: ["كيلو", "كيلو جرام", "كيلو غرام", "كيلوجرام", "كيلوغرام", "كيلوجرامات", "كيلوغرامات", "كجم", "كغم", "كغ", "كج", "كلغ", "كلج"]),
        Spelling(unit: .kilograms, tokens: ["किलो", "किलो ग्राम", "किलोग्राम", "किग्रा", "कि.ग्रा"]),
        Spelling(unit: .kilograms, tokens: ["কেজি", "কিলো", "কিলোগ্রাম"]),
        Spelling(unit: .kilograms, tokens: ["کلو", "کلو گرام", "کلوگرام", "کے جی"]),
        Spelling(unit: .kilograms, tokens: ["千克", "公斤"]),
        Spelling(unit: .milliliters(1), tokens: ["ml", "mls", "milliliter", "milliliters", "millilitre", "millilitres", "cc", "cm3", "cm³"]),
        Spelling(unit: .milliliters(1), tokens: ["mililitro", "mililitros"]),
        Spelling(unit: .milliliters(1), tokens: ["мл", "миллилитр", "миллилитра", "миллилитров"]),
        Spelling(unit: .milliliters(1), tokens: ["مل", "ملل", "ملي", "ميلي", "ملي لتر", "ملليلتر", "مليلتر", "ميليلتر", "سم3", "سم³"]),
        Spelling(unit: .milliliters(1), tokens: ["मिली", "मि.ली", "मिली लीटर", "मिलीलीटर", "एमएल"]),
        Spelling(unit: .milliliters(1), tokens: ["মিলি", "মি.লি", "মিলিলিটার", "এমএল"]),
        Spelling(unit: .milliliters(1), tokens: ["ملی لیٹر", "ملی", "ملیلیٹر", "ایم ایل"]),
        Spelling(unit: .milliliters(1), tokens: ["毫升"]),
        Spelling(unit: .milliliters(1000), tokens: ["l", "lt", "ltr", "liter", "liters", "litre", "litres"]),
        Spelling(unit: .milliliters(1000), tokens: ["litro", "litros"]),
        Spelling(unit: .milliliters(1000), tokens: ["л", "литр", "литра", "литров", "литры"]),
        Spelling(unit: .milliliters(1000), tokens: ["لتر", "لترات", "ليتر", "ليترات"]),
        Spelling(unit: .milliliters(1000), tokens: ["लीटर", "ली"]),
        Spelling(unit: .milliliters(1000), tokens: ["লিটার", "লি"]),
        Spelling(unit: .milliliters(1000), tokens: ["لیٹر"]),
        Spelling(unit: .milliliters(1000), tokens: ["升", "公升"]),
        Spelling(unit: .milliliters(10), tokens: ["cl", "centiliter", "centiliters", "centilitre", "centilitres"]),
        Spelling(unit: .milliliters(100), tokens: ["dl", "deciliter", "deciliters", "decilitre", "decilitres"]),
        Spelling(unit: .grams(28.3495), tokens: ["oz", "ozs", "ounce", "ounces", "onza", "onzas", "once", "onces", "onça", "onças"]),
        Spelling(unit: .grams(28.3495), tokens: ["унция", "унции", "унций"]),
        Spelling(unit: .grams(28.3495), tokens: ["اونس", "أونس", "اونصة", "أونصة"]),
        Spelling(unit: .grams(28.3495), tokens: ["औंस"]),
        Spelling(unit: .grams(28.3495), tokens: ["আউন্স"]),
        Spelling(unit: .grams(28.3495), tokens: ["盎司"]),
        Spelling(unit: .milliliters(29.5735), tokens: ["fl oz", "fl.oz", "floz", "fluid ounce", "fluid ounces"]),
        Spelling(unit: .grams(453.592), tokens: ["lb", "lbs", "pound", "pounds", "libra", "libras"]),
        Spelling(unit: .grams(453.592), tokens: ["фунт", "фунта", "фунтов"]),
        Spelling(unit: .grams(453.592), tokens: ["باوند"]),
        Spelling(unit: .grams(453.592), tokens: ["पाउंड"]),
        Spelling(unit: .grams(453.592), tokens: ["পাউন্ড"]),
        Spelling(unit: .grams(453.592), tokens: ["پاؤنڈ"]),
        Spelling(unit: .grams(453.592), tokens: ["磅"]),
        Spelling(unit: .cup, tokens: ["cup", "cups", "taza", "tazas", "tasse", "tasses", "xícara", "xicara", "xícaras", "xicaras"]),
        Spelling(unit: .cup, tokens: ["чашка", "чашки", "чашек", "стакан", "стакана", "стаканов"]),
        Spelling(unit: .cup, tokens: ["كوب", "اكواب", "أكواب", "كاس", "كاسة", "كاسات", "كأس", "كباية", "كبايات", "كوباية", "كوبايات"]),
        Spelling(unit: .cup, tokens: ["कप", "गिलास"]),
        Spelling(unit: .cup, tokens: ["কাপ", "গ্লাস"]),
        Spelling(unit: .cup, tokens: ["کپ", "گلاس"]),
        Spelling(unit: .cup, tokens: ["杯"]),
        Spelling(unit: .tablespoon, tokens: ["tbsp", "tbsps", "tbs", "tbl", "tablespoon", "tablespoons", "table spoon", "table spoons"]),
        Spelling(unit: .tablespoon, tokens: ["cucharada", "cucharadas", "cda", "cdas"]),
        Spelling(unit: .tablespoon, tokens: ["cuillère à soupe", "cuillères à soupe", "cuillere a soupe", "cuilleres a soupe", "c.à.s", "càs"]),
        Spelling(unit: .tablespoon, tokens: ["colher de sopa", "colheres de sopa"]),
        Spelling(unit: .tablespoon, tokens: ["ст.л", "ст.ложка", "столовая ложка", "столовые ложки", "столовых ложек", "столовая ложка"]),
        Spelling(unit: .tablespoon, tokens: ["ملعقة كبيرة", "ملاعق كبيرة", "معلقة كبيرة", "معالق كبيرة", "ملعقة طعام", "ملاعق طعام", "ملعقة اكل", "ملعقة أكل", "ملاعق اكل", "ملاعق أكل", "معلقة اكل", "معلقة أكل"]),
        Spelling(unit: .tablespoon, tokens: ["बड़ा चम्मच", "बड़े चम्मच", "टेबल स्पून", "टेबलस्पून"]),
        Spelling(unit: .tablespoon, tokens: ["টেবিল চামচ"]),
        Spelling(unit: .tablespoon, tokens: ["کھانے کا چمچ", "کھانے کے چمچ"]),
        Spelling(unit: .tablespoon, tokens: ["汤匙", "大匙"]),
        Spelling(unit: .teaspoon, tokens: ["tsp", "tsps", "teaspoon", "teaspoons", "tea spoon", "tea spoons"]),
        Spelling(unit: .teaspoon, tokens: ["cucharadita", "cucharaditas", "cdta", "cdtas", "cdita", "cditas"]),
        Spelling(unit: .teaspoon, tokens: ["cuillère à café", "cuillères à café", "cuillere a cafe", "cuilleres a cafe", "c.à.c", "càc"]),
        Spelling(unit: .teaspoon, tokens: ["colher de chá", "colheres de chá", "colher de cha", "colheres de cha", "colher de café", "colher de cafe"]),
        Spelling(unit: .teaspoon, tokens: ["ч.л", "чайная ложка", "чайные ложки", "чайных ложек"]),
        Spelling(unit: .teaspoon, tokens: ["ملعقة صغيرة", "ملاعق صغيرة", "معلقة صغيرة", "معالق صغيرة", "ملعقة شاي", "ملاعق شاي", "معلقة شاي"]),
        Spelling(unit: .teaspoon, tokens: ["छोटा चम्मच", "छोटे चम्मच", "टी स्पून", "टीस्पून"]),
        Spelling(unit: .teaspoon, tokens: ["চা চামচ"]),
        Spelling(unit: .teaspoon, tokens: ["چائے کا چمچ", "چائے کے چمچ"]),
        Spelling(unit: .teaspoon, tokens: ["茶匙", "小匙"]),
        Spelling(unit: .kilocalories, tokens: ["kcal", "kcals", "cal", "cals", "calorie", "calories", "kilocalorie", "kilocalories", "kilo calorie", "kilo calories"]),
        Spelling(unit: .kilocalories, tokens: ["caloría", "calorías", "caloria", "calorias", "quilocaloria", "quilocalorias"]),
        Spelling(unit: .kilocalories, tokens: ["ккал", "калория", "калории", "калорий"]),
        Spelling(unit: .kilocalories, tokens: ["سعرة", "سعرات", "سعرة حرارية", "سعرات حرارية", "سعر حراري", "كالوري", "كالوريز", "كالوريس", "كالورى", "كيلو كالوري", "كيلوكالوري", "كيلو سعرة", "كال"]),
        Spelling(unit: .kilocalories, tokens: ["कैलोरी", "किलो कैलोरी", "किलोकैलोरी"]),
        Spelling(unit: .kilocalories, tokens: ["ক্যালরি", "কিলোক্যালরি", "কিলো ক্যালরি"]),
        Spelling(unit: .kilocalories, tokens: ["کیلوری", "کیلوریز", "کلو کیلوری"]),
        Spelling(unit: .kilocalories, tokens: ["卡路里", "大卡", "千卡", "卡"]),
    ]

    // MARK: - Matching

    private struct Compiled {
        let amount: NSRegularExpression
        let phrase: NSRegularExpression
        let lookup: [String: Unit]
    }

    private static let compiled: Compiled = {
        var lookup: [String: Unit] = [:]
        var words: [String] = []
        var han: [String] = []
        var phrases: [String] = []
        for spelling in spellings {
            for raw in spelling.tokens {
                let token = raw.precomposedStringWithCanonicalMapping
                let tokenKey = key(token)
                if lookup[tokenKey] == nil { lookup[tokenKey] = spelling.unit }
                let isHan = containsHan(token)
                if isHan { han.append(token) } else { words.append(token) }
                // Long cup and spoon words are unambiguous without a number.
                if spelling.unit.householdWord != nil, !isHan, tokenKey.count >= 4 { phrases.append(token) }
            }
        }
        // A hyphen also blocks a match, so IDs like "4CC-1F" are never read as amounts.
        let before = #"(?<![\p{L}\p{M}\p{N}-])"#
        let after = #"(?![\p{L}\p{M}\p{N}-])"#
        var amount = before
        amount += #"(\d+(?:[.,]\d+)*)\s*(?:("#
        amount += alternation(words)
        amount += ")" + after + "|("
        amount += alternation(han)
        amount += "))"
        let phrase = before + "(" + alternation(phrases) + ")" + after
        return Compiled(
            amount: try! NSRegularExpression(pattern: amount, options: [.caseInsensitive]),
            phrase: try! NSRegularExpression(pattern: phrase, options: [.caseInsensitive]),
            lookup: lookup
        )
    }()

    /// Longest spelling first, so "kilogram" is never read as "kilo" + "gram".
    private static func alternation(_ tokens: [String]) -> String {
        tokens.sorted { $0.count > $1.count }.map(pattern(for:)).joined(separator: "|")
    }

    private static func pattern(for token: String) -> String {
        var out = ""
        for character in token {
            switch character {
            case " ": out += #"\s*"#
            case ".": out += #"\.?\s*"#
            default: out += NSRegularExpression.escapedPattern(for: String(character))
            }
        }
        return out
    }

    /// Spelling identity: lower case, without spaces or dots.
    private static func key(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace && $0 != "." }
    }

    private static func containsHan(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }

    private static func rewrite(
        _ regex: NSRegularExpression,
        in text: String,
        _ replacement: (NSTextCheckingResult, NSString) -> String?
    ) -> String {
        let source = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        var output = ""
        var cursor = 0
        for match in matches {
            output += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += replacement(match, source) ?? source.substring(with: match.range)
            cursor = match.range.location + match.range.length
        }
        return output + source.substring(from: cursor)
    }

    // MARK: - Digits and marks

    /// Arabic-Indic, Persian/Urdu, Devanagari, Bengali and full-width digits become
    /// 0–9; the Arabic decimal and thousands separators become "." and ",".
    private static func asciiDigits(in text: String) -> String {
        var output = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let value = scalar.value
            let base: UInt32?
            switch value {
            case 0x0660...0x0669: base = 0x0660
            case 0x06F0...0x06F9: base = 0x06F0
            case 0x0966...0x096F: base = 0x0966
            case 0x09E6...0x09EF: base = 0x09E6
            case 0xFF10...0xFF19: base = 0xFF10
            default: base = nil
            }
            if let base, let digit = Unicode.Scalar(0x30 + (value - base)) {
                output.append(digit)
            } else if value == 0x066B {
                output.append(".")
            } else if value == 0x066C {
                output.append(",")
            } else {
                output.append(scalar)
            }
        }
        return String(output)
    }

    /// Arabic vowel marks and the elongation stroke vary from one writer to the
    /// next ("جرامًا", "جـرام") and carry no meaning for an amount.
    private static func stripArabicMarks(in text: String) -> String {
        let kept = text.unicodeScalars.filter {
            !(0x064B...0x065F).contains($0.value) && $0.value != 0x0670 && $0.value != 0x0640
        }
        return String(String.UnicodeScalarView(kept))
    }

    // MARK: - Numbers

    /// Reads "1,5", "1.5", "1,500", "1.234,5" and "12,345,678". Returns nil when the
    /// separators make no sense, which leaves the original text untouched.
    private static func parse(_ raw: String, groupsAreThousands: Bool) -> Double? {
        let hasComma = raw.contains(",")
        let hasDot = raw.contains(".")
        if hasComma && hasDot {
            guard let lastComma = raw.lastIndex(of: ","), let lastDot = raw.lastIndex(of: ".") else { return nil }
            let decimalIsComma = lastComma > lastDot
            let group = decimalIsComma ? "." : ","
            var cleaned = raw.replacingOccurrences(of: group, with: "")
            if decimalIsComma { cleaned = cleaned.replacingOccurrences(of: ",", with: ".") }
            return cleaned.filter { $0 == "." }.count <= 1 ? Double(cleaned) : nil
        }
        let separator: Character
        if hasComma { separator = "," } else if hasDot { separator = "." } else { return Double(raw) }
        let parts = raw.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        if parts.count > 2 {
            let grouped = parts.dropFirst().allSatisfy { $0.count == 3 }
                && (1...3).contains(parts[0].count) && parts[0] != "0"
            return grouped ? Double(parts.joined()) : nil
        }
        guard parts.count == 2 else { return nil }
        let whole = parts[0]
        let fraction = parts[1]
        if groupsAreThousands, fraction.count == 3, (1...3).contains(whole.count), whole != "0" {
            return Double(whole + fraction)
        }
        return Double(whole + "." + fraction)
    }

    /// Whole numbers print without a decimal point. Converted amounts are rounded
    /// (to a whole number from 10 up), so 8 oz is "227 g", not "226.796 g".
    fileprivate static func format(_ value: Double, rounded: Bool) -> String {
        guard value.isFinite, abs(value) < 1_000_000_000 else { return String(value) }
        let shown: Double
        if rounded {
            shown = value >= 10 ? value.rounded() : (value * 10).rounded() / 10
        } else {
            shown = (value * 100).rounded() / 100
        }
        if shown == shown.rounded() { return String(Int(shown)) }
        var text = String(format: "%.2f", shown)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}
