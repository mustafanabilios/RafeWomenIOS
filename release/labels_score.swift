// The app's own label parser on real labels, scored against the library's numbers.
//
//     swiftc -O -parse-as-library release/labels_score.swift RafeWomen/Features/Barcode/NutritionLabelParser.swift \
//         RafeWomen/Features/Barcode/NutritionTable.swift RafeWomen/Features/Barcode/NutritionTableText.swift \
//         RafeWomen/Features/Barcode/NutritionLabelOCR.swift RafeWomen/Features/Barcode/LabelEvidence.swift -o labels_score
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
        var looks = 0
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
            evidence.add(second)
            evidence.add(first)
            let label = evidence.best ?? first
            counts["lines only: " + judge(first, real), default: 0] += 1
            counts["document only: " + judge(second, real), default: 0] += 1
            let verdict = judge(label, real)
            counts["together: " + verdict, default: 0] += 1

            // The same label in a moving hand: does the card open by itself, and is it right?
            var live = LabelEvidence()
            var opened: ParsedNutritionLabel?
            for look in 0..<6 where opened == nil {
                guard let view = shaken(image, look) else { continue }
                live.add(NutritionLabelParser.parse(try await NutritionLabelOCR.recognize(view, orientation: .up)))
                opened = live.settled
            }
            counts["by itself: " + (opened.map { judge($0, real) } ?? "stays open"), default: 0] += 1
            if opened != nil { looks += live.looks }
            func say(_ value: Double?) -> String { value.map { String(format: "%g", $0) } ?? "-" }
            print(code, verdict, label.addsUp ? "sum" : "-", label.workedOut ?? "-", label.lowConfidence.sorted().joined(separator: "+"),
                  label.basis == .per100g ? "100" : "serving", label.isBasisGuessed ? "guessed" : "-", say(label.servingGrams),
                  "|", say(label.kcal), say(label.protein), say(label.carbs), say(label.fat),
                  "|", say(real.kcal), say(real.protein), say(real.carbs), say(real.fat), separator: "\t")
        }
        for (name, count) in counts.sorted(by: { $0.key < $1.key }) { print("SCORE", name, count) }
        let all = Double(max(1, counts.values.reduce(0, +) / 4))
        print(String(format: "a label: lines in %.2f s, understood in %.3f s, document in %.2f s", reading / all, parsing / all, document / all))
        let cards = counts.filter { $0.key.hasPrefix("by itself") && !$0.key.hasSuffix("stays open") }.values.reduce(0, +)
        print("looks before a card opens by itself:", Double(looks) / Double(max(1, cards)))
    }

    /// A little nearer, further or to the side each time.
    static func shaken(_ image: CGImage, _ look: Int) -> CGImage? {
        let (zoom, across, down) = [(1.0, 0.0, 0.0), (0.93, 0.03, 0.05), (0.96, 0.01, 0.0), (0.9, 0.06, 0.02), (0.97, 0.0, 0.03), (0.94, 0.04, 0.06)][look]
        let (width, height) = (Double(image.width), Double(image.height))
        let part = CGRect(x: across * width, y: down * height, width: zoom * width, height: zoom * height)
            .intersection(CGRect(x: 0, y: 0, width: width, height: height)).integral
        guard let cut = image.cropping(to: part) else { return nil }
        let scale = [1.0, 0.85, 1.1, 0.92, 1.05, 0.8][look]
        let size = (width: Int(part.width * scale), height: Int(part.height * scale))
        guard let canvas = CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        canvas.interpolationQuality = .medium
        canvas.draw(cut, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return canvas.makeImage()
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
