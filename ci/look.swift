// Reads the pictures the cloud check took, so a mistake shows in the log
// without opening them: is the picture empty, what does it say and where,
// and does anything written run across the fold of an open iPhone Duo.
//
//   swiftc -O ci/look.swift -o look
//   look picture.png ...      what each picture says, in points
//   look --plain picture.png  succeeds when the picture is empty

import CoreGraphics
import Foundation
import ImageIO
import Vision

func load(_ path: String) -> CGImage? {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let source = CGImageSourceCreateWithURL(url, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

/// Average brightness and how much it varies, 0 to 255.
func light(_ image: CGImage) -> (mean: Double, spread: Double) {
    let side = 96
    var pixels = [UInt8](repeating: 0, count: side * side)
    pixels.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(
            data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    }
    let count = Double(pixels.count)
    let mean = pixels.reduce(0.0) { $0 + Double($1) } / count
    let variance = pixels.reduce(0.0) { $0 + pow(Double($1) - mean, 2) } / count
    return (mean, variance.squareRoot())
}

struct Line {
    let text: String
    let box: CGRect
}

/// Why the last picture could not be read, if it couldn't.
var trouble: String?

func lines(in image: CGImage, scale: CGFloat) -> [Line] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    request.recognitionLanguages = ["en-US"]
    trouble = nil
    do { try VNImageRequestHandler(cgImage: image, options: [:]).perform([request]) } catch { trouble = "\(error)" }
    let width = CGFloat(image.width) / scale
    let height = CGFloat(image.height) / scale
    return (request.results ?? []).compactMap { found in
        guard let best = found.topCandidates(1).first else { return nil }
        let box = found.boundingBox
        return Line(text: best.string, box: CGRect(
            x: box.minX * width, y: (1 - box.maxY) * height,
            width: box.width * width, height: box.height * height
        ))
    }
    .sorted { ($0.box.minY, $0.box.minX) < ($1.box.minY, $1.box.minX) }
}

/// The same picture on its side, for a screenshot that came out sideways.
func turned(_ image: CGImage, clockwise: Bool) -> CGImage? {
    guard let context = CGContext(
        data: nil, width: image.height, height: image.width, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    if clockwise {
        context.translateBy(x: 0, y: CGFloat(image.width))
        context.rotate(by: -.pi / 2)
    } else {
        context.translateBy(x: CGFloat(image.height), y: 0)
        context.rotate(by: .pi / 2)
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return context.makeImage()
}

var arguments = Array(CommandLine.arguments.dropFirst())

if arguments.first == "--plain" {
    guard arguments.count > 1, let image = load(arguments[1]) else { exit(0) }
    exit(light(image).spread < 4 ? 0 : 1)
}

for path in arguments {
    let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    guard var image = load(path) else { print("## \(name): cannot be read"); continue }
    let scale: CGFloat = name.hasPrefix("ipad") ? 2 : 3
    let seen = light(image)
    var found = lines(in: image, scale: scale)
    var turn = ""
    // Real words, not specks: a sideways picture reads as almost nothing.
    func words(_ lines: [Line]) -> Int { lines.filter { $0.text.count > 3 && $0.box.width > $0.box.height }.count }
    if seen.spread >= 4, words(found) < 3 {
        for clockwise in [true, false] {
            guard let other = turned(image, clockwise: clockwise) else { continue }
            let again = lines(in: other, scale: scale)
            if words(again) > words(found) {
                image = other; found = again
                turn = clockwise ? "  WAS SIDEWAYS, turned right" : "  WAS SIDEWAYS, turned left"
            }
        }
    }
    let width = Int(CGFloat(image.width) / scale), height = Int(CGFloat(image.height) / scale)
    print("## \(name) \(width)x\(height) light \(Int(seen.mean)) spread \(Int(seen.spread)) lines \(found.count)"
          + (seen.spread < 4 ? "  EMPTY PICTURE" : found.isEmpty ? "  NOTHING COULD BE READ" : "") + turn
          + (trouble.map { "  reading failed: \($0)" } ?? ""))
    // The fold is the middle of the open Duo, held like a book.
    let fold: CGFloat? = name.hasPrefix("duo-") && width > 900 ? CGFloat(width) / 2 : nil
    for line in found {
        let box = line.box
        var note = ""
        if let fold, box.minX < fold - 3, box.maxX > fold + 3 { note += "  ON THE FOLD" }
        if box.minX < 4 || box.maxX > CGFloat(width) - 4 { note += "  AT THE EDGE" }
        print("  \(Int(box.minX)),\(Int(box.minY)) \(Int(box.width))x\(Int(box.height)) \(line.text)\(note)")
    }
}
