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
                width: Double(cgImage.width), height: Double(cgImage.height), orientation: orientation
            )
            try Task.checkCancellation()
            return page
        }.value
    }

    /// One look through the camera, already upright. `region` is the part of
    /// it she sees in the frame.
    static func recognize(_ buffer: CVPixelBuffer, region: CGRect) throws -> OCRPage {
        try read(
            VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]),
            width: Double(CVPixelBufferGetWidth(buffer)), height: Double(CVPixelBufferGetHeight(buffer)),
            orientation: .up, region: region
        )
    }

    private static func read(_ handler: VNImageRequestHandler, width: Double, height: Double,
                             orientation: CGImagePropertyOrientation,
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
        let isOnItsSide = [.left, .right, .leftMirrored, .rightMirrored].contains(orientation)
        let (across, down) = isOnItsSide ? (height, width) : (width, height)
        return OCRPage(lines: lines, aspect: across * region.width / max(1, down * region.height))
    }
}
