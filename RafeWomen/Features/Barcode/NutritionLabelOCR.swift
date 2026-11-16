//
//  NutritionLabelOCR.swift
//  RafeWomen
//
//  On-device text recognition for a photographed nutrition table. Vision
//  runs off the main actor and nothing leaves the phone: the image is read
//  for lines here and then discarded.
//

import CoreGraphics
import Foundation
import ImageIO
import Vision

/// One recognized line, with Vision's normalized box (origin bottom-left).
struct OCRLine: Sendable {
    let text: String
    let box: CGRect
}

enum NutritionLabelOCR {

    /// Recognizes text in an image. Throws `CancellationError` when the
    /// caller goes away, and never touches the main actor.
    static func recognize(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) async throws -> [OCRLine] {
        try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()

            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            // Numbers matter more than words on a nutrition table.
            request.usesLanguageCorrection = false
            request.automaticallyDetectsLanguage = true
            request.recognitionLanguages = languages(for: request)

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            try handler.perform([request])

            try Task.checkCancellation()

            let observations = request.results ?? []
            let lines: [OCRLine] = observations.compactMap { observation in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                return OCRLine(text: trimmed, box: observation.boundingBox)
            }

            // Vision's y grows upward: reading order is the largest y first.
            return lines.sorted { first, second in
                let firstTop = 1 - first.box.midY
                let secondTop = 1 - second.box.midY
                if abs(firstTop - secondTop) > 0.012 { return firstTop < secondTop }
                return first.box.minX < second.box.minX
            }
        }.value
    }

    /// Arabic first when the device supports it, then English. Never throws
    /// because a language is missing — recognition simply continues.
    private static func languages(for request: VNRecognizeTextRequest) -> [String] {
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        guard !supported.isEmpty else { return ["en-US"] }
        var languages: [String] = []
        for candidate in ["ar-SA", "ar"] where supported.contains(candidate) {
            languages.append(candidate)
            break
        }
        if supported.contains("en-US") {
            languages.append("en-US")
        } else if languages.isEmpty, let fallback = supported.first {
            languages.append(fallback)
        }
        return languages
    }
}
