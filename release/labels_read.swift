// Reads label photos the way the app does (NutritionLabelOCR.swift) and prints what Vision
// saw, one JSON object per photo: text and corners of every line, origin bottom-left.
//
//     swiftc -O release/labels_read.swift -o labels_read && ./labels_read <folder>

import CoreGraphics
import Foundation
import ImageIO
import Vision

/// The same size the app reads at (ScannerScreen.prepareLabelPhoto).
func photo(_ url: URL, longest: CGFloat) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(source, 0, [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: longest,
    ] as CFDictionary)
}

func read(_ image: CGImage, languages: [String]?, level: VNRequestTextRecognitionLevel) -> ([[Any]], Double) {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = level
    request.usesLanguageCorrection = false
    request.automaticallyDetectsLanguage = true
    if let languages { request.recognitionLanguages = languages }
    let start = Date()
    try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
    let lines: [[Any]] = (request.results ?? []).compactMap { seen in
        guard let best = seen.topCandidates(1).first else { return nil }
        func r(_ value: CGFloat) -> Double { (Double(value) * 10000).rounded() / 10000 }
        return [best.string, r(seen.topLeft.x), r(seen.topLeft.y), r(seen.topRight.x), r(seen.topRight.y),
                r(seen.bottomLeft.x), r(seen.bottomLeft.y), r(seen.bottomRight.x), r(seen.bottomRight.y)]
    }
    return (lines, Date().timeIntervalSince(start))
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let probe = VNRecognizeTextRequest()
probe.recognitionLevel = .accurate
let can = (try? probe.supportedRecognitionLanguages()) ?? []
probe.recognitionLevel = .fast
let canFast = (try? probe.supportedRecognitionLanguages()) ?? []
FileHandle.standardError.write(Data("accurate: \(can)\nfast: \(canFast)\n".utf8))

let today = ["ar-SA", "en-US"].filter(can.contains)
let wide = ["en-US", "ar-SA", "fr-FR", "tr-TR", "de-DE", "es-ES", "it-IT"].filter(can.contains)
for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter({ $0.pathExtension == "jpg" }).sorted(by: { $0.path < $1.path }) {
    guard let image = photo(file, longest: 2000) else { continue }
    var said: [String: Any] = ["code": file.deletingPathExtension().lastPathComponent, "w": image.width, "h": image.height]
    let (now, seconds) = read(image, languages: today, level: .accurate)
    said["today"] = now
    said["s"] = (seconds * 100).rounded() / 100
    said["wide"] = read(image, languages: wide, level: .accurate).0
    if let small = photo(file, longest: 1280) {
        let (lines, quick) = read(small, languages: wide, level: .accurate)
        said["small"] = lines
        said["smallS"] = (quick * 100).rounded() / 100
    }
    let data = try JSONSerialization.data(withJSONObject: said, options: [.withoutEscapingSlashes])
    print(String(decoding: data, as: UTF8.self))
}
