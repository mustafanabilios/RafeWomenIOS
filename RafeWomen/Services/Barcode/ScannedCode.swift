//
//  ScannedCode.swift
//  RafeWomen
//
//  A pack carries more codes than one: a QR for the website, a batch number,
//  sometimes a carton code. Rafe takes the one that is a food's, and the
//  nearest to the middle when there are several. The others are no mistake of
//  hers, so they never stop the scanner.
//

import Foundation

enum ScannedCode {

    /// One code the camera sees, and how far it is from the middle.
    struct Seen: Equatable {
        var text: String
        var distance: Double
    }

    /// The food code nearest to the middle. Nil when none of them is one.
    static func food(among seen: [Seen]) -> String? {
        seen
            .compactMap { one in food(in: one.text).map { (code: $0, distance: one.distance) } }
            .min { $0.distance < $1.distance }?
            .code
    }

    /// The product number in a code, as printed where it can be typed again.
    static func food(in text: String) -> String? {
        let written = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The new QR codes on packs are web addresses with the number inside:
        // https://id.gs1.org/01/09506000134352
        if let mark = written.range(of: "/01/") {
            return number(at: written[mark.upperBound...])
        }
        // Cartons say which number it is: (01) and then fourteen digits.
        if written.hasPrefix("(01)") { return number(at: written.dropFirst(4)) }
        if written.hasPrefix("01"), written.count >= 16 { return number(at: written.dropFirst(2)) }
        guard isDigits(written[...]) else { return nil }
        return GTINNormalizer.canonicalGTIN13(from: written) == nil ? nil : written
    }

    /// Fourteen digits and then something else, or nothing.
    private static func number(at text: Substring) -> String? {
        let digits = text.prefix { $0.isASCII && $0.isNumber }
        guard digits.count >= 14 else { return nil }
        return GTINNormalizer.canonicalGTIN13(from: String(digits.prefix(14)))
    }

    private static func isDigits(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
