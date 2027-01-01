//
//  LabelLooks.swift
//  RafeWomen
//
//  Reading a nutrition table while she aims at it: no shutter, no waiting.
//  Each look is read on the phone and forgotten.
//

import AVFoundation
import CoreImage
import SwiftUI

/// What one look at the label gave.
struct LabelLook {
    let reading: ParsedNutritionLabel
    /// The picture it was read from, only when all the numbers were in it.
    let still: CGImage?
}

/// Reads the camera's moving picture, one frame at a time.
final class LabelLooker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    var onLook: (LabelLook) -> Void = { _ in }
    /// How far the camera's picture is turned from the way she holds the phone.
    var angle: () -> CGFloat = { 90 }

    private let context = CIContext(options: [.cacheIntermediates: false])
    /// The screen shows the middle of the picture; words outside it aren't
    /// what she is aiming at.
    private static let middle = CGRect(x: 0.12, y: 0.12, width: 0.76, height: 0.76)

    /// Runs on the camera's own frame queue. The frames that come while one is
    /// read are dropped, so a slow phone looks less often and never lags.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard connection.isEnabled, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let orientation: CGImagePropertyOrientation = switch angle() {
        case 0: .up
        case 180: .down
        case 270: .left
        default: .right
        }
        autoreleasepool {
            guard let page = try? NutritionLabelOCR.recognize(buffer, orientation: orientation, region: Self.middle) else { return }
            let reading = NutritionLabelParser.parse(page)
            let isWhole = LabelEvidence.Field.allCases.allSatisfy { $0.value(in: reading) != nil }
            onLook(LabelLook(reading: reading, still: isWhole ? still(of: buffer, orientation: orientation) : nil))
        }
    }

    private func still(of buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> CGImage? {
        let picture = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        let middle = CGRect(
            x: picture.extent.width * Self.middle.minX, y: picture.extent.height * Self.middle.minY,
            width: picture.extent.width * Self.middle.width, height: picture.extent.height * Self.middle.height
        )
        let scale = min(1, 1600 / max(1, max(middle.width, middle.height)))
        let small = picture.cropped(to: middle).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(small, from: small.extent.integral)
    }
}

extension LabelEvidence.Field {
    /// Inside a sentence: "looking for the fat".
    var title: String {
        switch self {
        case .kcal: "calories"
        case .protein: "protein"
        case .carbs: "carbs"
        case .fat: "fat"
        }
    }
}

/// The four numbers under the frame. Each one fills in the moment it is read.
struct LabelTicks: View {
    let evidence: LabelEvidence
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 4)
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(LabelEvidence.Field.allCases) { field in tick(field) }
        }
        .frame(maxWidth: 360)
        .padding(.horizontal, 16)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: evidence.missing)
    }

    private func tick(_ field: LabelEvidence.Field) -> some View {
        let value = evidence.seen(field)
        let isRead = value != nil
        return VStack(spacing: 1) {
            Text(value.map(Self.words) ?? "…")
                .font(.themeSans(size: 17, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(field.title)
                .font(.themeSans(size: 12, weight: .semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(isRead ? Color.black.opacity(0.85) : Color.white)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isRead ? Color(red: 0.561, green: 0.839, blue: 0.729) : Color.black.opacity(0.55))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(field.title)
        .accessibilityValue(value.map(Self.words) ?? "not read yet")
    }

    private static func words(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}
