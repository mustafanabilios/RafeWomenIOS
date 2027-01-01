// The app's own label parser on real labels, scored against the library's numbers.
//
//     swiftc -O release/labels_score.swift RafeWomen/Features/Barcode/NutritionLabelParser.swift \
//         RafeWomen/Features/Barcode/NutritionTable.swift RafeWomen/Features/Barcode/NutritionTableText.swift \
//         RafeWomen/Features/Barcode/NutritionLabelOCR.swift -parse-as-library -o labels_score
//     ./labels_score <folder with the photos and truth.json>

import CoreGraphics
import Foundation
import ImageIO

struct Truth: Decodable { let kcal: Double; let protein: Double; let carbs: Double; let fat: Double }

@main
struct Score {
    static func main() async throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        let truth = try JSONDecoder().decode([String: Truth].self, from: Data(contentsOf: folder.appending(path: "truth.json")))
        var counts: [String: Int] = [:]
        var reading = 0.0, parsing = 0.0, document = 0.0
        for (code, real) in truth.sorted(by: { $0.key < $1.key }) where real.kcal > 0 {
            guard let image = photo(folder.appending(path: "\(code).jpg")) else { continue }
            var clock = Date()
            let page = try await NutritionLabelOCR.recognize(image, orientation: .up)
            reading += Date().timeIntervalSince(clock)
            clock = Date()
            let first = NutritionLabelParser.parse(page)
            parsing += Date().timeIntervalSince(clock)
            clock = Date()
            let second = NutritionLabelParser.parse(try await NutritionLabelOCR.recognizeDocument(image, orientation: .up))
            document += Date().timeIntervalSince(clock)
            var evidence = LabelEvidence()
            evidence.add(first)
            evidence.add(second)
            let label = evidence.best ?? first
            counts["lines only: " + judge(first, real), default: 0] += 1
            counts["document only: " + judge(second, real), default: 0] += 1
            let verdict = judge(label, real)
            counts["together: " + verdict, default: 0] += 1
            func say(_ value: Double?) -> String { value.map { String(format: "%g", $0) } ?? "-" }
            print(code, verdict, label.addsUp ? "sum" : "-", label.workedOut ?? "-", label.lowConfidence.sorted().joined(separator: "+"),
                  label.basis == .per100g ? "100" : "serving", label.isBasisGuessed ? "guessed" : "-", say(label.servingGrams),
                  "|", say(label.kcal), say(label.protein), say(label.carbs), say(label.fat),
                  "|", say(real.kcal), say(real.protein), say(real.carbs), say(real.fat), separator: "\t")
        }
        for (name, count) in counts.sorted(by: { $0.key < $1.key }) { print("SCORE", name, count) }
        let all = Double(max(1, counts.values.reduce(0, +) / 3))
        print(String(format: "a label: lines in %.2f s, understood in %.3f s, document in %.2f s", reading / all, parsing / all, document / all))
    }

    static func photo(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ] as CFDictionary)
    }

    /// right: as the library has it. amount: the same numbers for another amount, often the
    /// library's own slip. part: something is missing.
    static func judge(_ label: ParsedNutritionLabel, _ real: Truth) -> String {
        guard !label.isEmpty else { return "none" }
        guard let kcal = label.kcal, let protein = label.protein, let carbs = label.carbs, let fat = label.fat else { return "part" }
        func same(_ factor: Double) -> Bool {
            let slack = max(factor, 1)
            return abs(kcal * factor - real.kcal) <= max(8 * slack, 0.06 * real.kcal)
                && abs(protein * factor - real.protein) <= max(0.6 * slack, 0.08 * real.protein)
                && abs(carbs * factor - real.carbs) <= max(0.6 * slack, 0.08 * real.carbs)
                && abs(fat * factor - real.fat) <= max(0.6 * slack, 0.08 * real.fat)
        }
        if label.basis == .per100g, same(1) { return "right" }
        if label.basis == .perServing, let grams = label.servingGrams, grams > 0, same(100 / grams) { return "right" }
        return same(1) || (kcal > 0 && same(real.kcal / kcal)) ? "amount" : "wrong"
    }
}
