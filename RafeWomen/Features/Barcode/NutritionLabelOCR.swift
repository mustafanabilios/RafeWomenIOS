//
//  NutritionLabelOCR.swift
//  RafeWomen
//
//  On-device text recognition for a photographed nutrition table. Vision
//  runs off the main actor and nothing leaves the phone: the image is read
//  for lines here and then discarded.
//

import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Vision

/// One recognized line and its corners, as shares of the picture (origin
/// bottom-left). The corners say how a line leans; its box alone doesn't.
struct OCRLine: Sendable {
    let text: String
    let topLeft: CGPoint
    let topRight: CGPoint
    let bottomLeft: CGPoint
    let bottomRight: CGPoint

    init(text: String, topLeft: CGPoint, topRight: CGPoint, bottomLeft: CGPoint, bottomRight: CGPoint) {
        self.text = text
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
    }

    init(text: String, box: CGRect) {
        self.init(
            text: text,
            topLeft: CGPoint(x: box.minX, y: box.maxY),
            topRight: CGPoint(x: box.maxX, y: box.maxY),
            bottomLeft: CGPoint(x: box.minX, y: box.minY),
            bottomRight: CGPoint(x: box.maxX, y: box.minY)
        )
    }
}

/// Everything read on one picture, and how wide it is for its height.
struct OCRPage: Sendable {
    let lines: [OCRLine]
    let aspect: Double
}

enum NutritionLabelOCR {

    /// Recognizes text in an image. Throws `CancellationError` when the
    /// caller goes away, and never touches the main actor.
    static func recognize(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) async throws -> OCRPage {
        try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let page = try read(
                VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:]),
                aspect: aspect(of: cgImage, orientation: orientation)
            )
            try Task.checkCancellation()
            return page
        }.value
    }

    /// A photo of a label, read both ways at once.
    static func labels(in cgImage: CGImage, orientation: CGImagePropertyOrientation) async throws -> [ParsedNutritionLabel] {
        async let document = try? await recognizeDocument(cgImage, orientation: orientation)
        let lines = NutritionLabelParser.parse(try await recognize(cgImage, orientation: orientation))
        // The line reader is right a little more often, so it comes last:
        // between two readings that both add up, the last one counts.
        guard let second = await document else { return [lines] }
        return [NutritionLabelParser.parse(second), lines]
    }

    /// The same picture through Apple's document reader: slower, and it finds
    /// lines the other one misses.
    static func recognizeDocument(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) async throws -> OCRPage {
        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.automaticallyDetectLanguage = true
        request.textRecognitionOptions.useLanguageCorrection = false
        let documents = try await request.perform(on: cgImage, orientation: orientation)
        let lines = documents.flatMap(\.document.text.lines).compactMap { seen -> OCRLine? in
            let text = seen.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return OCRLine(text: text, topLeft: seen.topLeft.cgPoint, topRight: seen.topRight.cgPoint,
                           bottomLeft: seen.bottomLeft.cgPoint, bottomRight: seen.bottomRight.cgPoint)
        }
        return OCRPage(lines: lines, aspect: aspect(of: cgImage, orientation: orientation))
    }

    private static func aspect(of image: CGImage, orientation: CGImagePropertyOrientation) -> Double {
        aspect(width: Double(image.width), height: Double(image.height), orientation: orientation)
    }

    private static func aspect(width: Double, height: Double, orientation: CGImagePropertyOrientation) -> Double {
        let isOnItsSide = [.left, .right, .leftMirrored, .rightMirrored].contains(orientation)
        return isOnItsSide ? height / max(1, width) : width / max(1, height)
    }

    /// One look through the camera. `region` is the part of the upright
    /// picture that she sees.
    static func recognize(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, region: CGRect) throws -> OCRPage {
        try read(
            VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:]),
            aspect: aspect(width: Double(CVPixelBufferGetWidth(buffer)), height: Double(CVPixelBufferGetHeight(buffer)),
                           orientation: orientation),
            region: region
        )
    }

    private static func read(_ handler: VNImageRequestHandler, aspect: Double,
                             region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) throws -> OCRPage {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Numbers matter more than words on a nutrition table.
        request.usesLanguageCorrection = false
        // A pack speaks two or three languages at once. Left to itself the
        // reader picks the right one line by line.
        request.automaticallyDetectsLanguage = true
        request.regionOfInterest = region
        try handler.perform([request])

        let lines: [OCRLine] = (request.results ?? []).compactMap { seen in
            guard let text = seen.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            return OCRLine(text: text, topLeft: seen.topLeft, topRight: seen.topRight,
                           bottomLeft: seen.bottomLeft, bottomRight: seen.bottomRight)
        }
        return OCRPage(lines: lines, aspect: aspect * region.width / max(0.01, region.height))
    }
}
