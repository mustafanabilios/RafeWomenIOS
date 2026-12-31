//
//  GTIN.swift
//  RafeWomen
//
//  Canonical barcode normalization for the lookup pipeline. Accepts
//  EAN-13, EAN-8, UPC-A, UPC-E and GTIN-14 payloads and reduces every
//  valid code to its GTIN-13 form. Invalid codes are rejected instantly
//  — before any network call — by verifying the GS1 mod-10 check digit.
//

import Foundation

enum GTINNormalizer {

    /// Reduces any supported payload to a canonical GTIN-13, or nil when
    /// the payload is not a valid product code.
    static func canonicalGTIN13(from raw: String) -> String? {
        let digits = raw.filter(\.isNumber)
        guard (8...14).contains(digits.count) else {
            return nil
        }

        switch digits.count {
        case 13:
            return isValidCheckDigit(digits) ? digits : nil
        case 8:
            // EAN-8 and UPC-E both arrive as 8 digits. UPC-E (number
            // system 0/1) expands to a 13-digit GTIN; EAN-8 pads.
            if let upca = Self.expandUPCE(digits), isValidCheckDigit(upca) {
                return "0" + upca
            }
            return isValidCheckDigit(digits) ? "00000" + digits : nil
        case 12:
            // UPC-A -> GTIN-13 with a leading zero.
            return isValidCheckDigit(digits) ? "0" + digits : nil
        case 14:
            // GTIN-14: drop the indicator digit only when the result
            // still validates.
            let withoutIndicator = String(digits.dropFirst())
            if isValidCheckDigit(withoutIndicator) {
                return withoutIndicator
            }
            // A carton's number has its own check digit; the pack inside
            // needs its own as well, or no library knows it.
            guard isValidCheckDigit(digits) else { return nil }
            let body = String(withoutIndicator.dropLast())
            return (0...9).lazy.map { body + String($0) }.first(where: isValidCheckDigit)
        default:
            return nil
        }
    }

    /// GS1 mod-10 check digit.
    static func isValidCheckDigit(_ digits: String) -> Bool {
        guard let last = digits.last, digits.count >= 8 else { return false }
        let body = digits.dropLast()
        var sum = 0
        // Weights alternate 3/1 from the right; iterate from the left
        // with the parity derived from the body length.
        let weight3First = (body.count % 2) == 1
        for (offset, character) in body.enumerated() {
            guard let value = character.wholeNumberValue else { return false }
            sum += ((offset % 2 == 0) == weight3First) ? value * 3 : value
        }
        let check = (10 - (sum % 10)) % 10
        return check == last.wholeNumberValue
    }

    /// Expands 8-digit UPC-E into its 12-digit UPC-A form.
    /// UPC-A = [NS][M1..M5][I1..I5][C]; the suppression rules:
    /// L∈{0,1,2}: M = d1 d2 L "00",  I = "00" d3 d4 d5
    /// L=3:       M = d1 d2 d3 "00",  I = "000" d4 d5
    /// L=4:       M = d1 d2 d3 d4 "0", I = "0000" d5
    /// L≥5:       M = d1..d5,         I = "0000" L
    static func expandUPCE(_ eightDigits: String) -> String? {
        guard eightDigits.count == 8 else { return nil }
        let digits = Array(eightDigits)
        // Number system 0 or 1 only.
        guard digits[0] == "0" || digits[0] == "1" else { return nil }
        let numberSystem = String(digits[0])
        let data = Array(digits[1...6])
        let check = String(digits[7])

        let manufacturer: String
        let item: String
        let last = data[5]
        switch last {
        case "0", "1", "2":
            manufacturer = String(data[0...1]) + String(last) + "00"
            item = "00" + String(data[2...4])
        case "3":
            manufacturer = String(data[0...2]) + "00"
            item = "000" + String(data[3...4])
        case "4":
            manufacturer = String(data[0...3]) + "0"
            item = "0000" + String(data[4])
        default:
            manufacturer = String(data[0...4])
            item = "0000" + String(last)
        }
        return numberSystem + manufacturer + item + check
    }
}