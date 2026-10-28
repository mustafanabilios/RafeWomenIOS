//
//  GeminiDiagnostics.swift
//  RafeWomen
//
//  Launch-time self-test for the meal analyzer. Runs one real text
//  analysis and one real image analysis against the live API with the
//  user's stored key, so a broken setup (missing or rejected key,
//  stale model IDs, prompt/parse problems) is caught and reported
//  instead of silently surfacing later as generic analysis failures.
//
//  Debug builds run it automatically shortly after launch; the outcome
//  is printed to the console and persisted in UserDefaults under
//  "GeminiDiagnostics_LastResult" for review.
//

import Foundation
import UIKit

enum GeminiDiagnostics {

    static let resultKey = "GeminiDiagnostics_LastResult"

    static func run() async {
        guard ApiKeyManager.shared.has(key: GeminiAIService.keyName) else {
            store("FAIL — no Gemini API key is configured on this device.")
            return
        }

        var notes: [String] = []
        let service = AIServiceFactory.makeDefault()

        // 1. Key + connection check: which models can this key actually use?
        let apiKey = ApiKeyManager.shared.get(key: GeminiAIService.keyName)
        if let apiKey {
            let pool = await GeminiAIService.discoverModels(apiKey: apiKey)
            notes.append(pool.map { "connection OK (\($0.count) live models)" }
                         ?? "connection FAILED — the API refused the key or was unreachable")
        } else {
            notes.append("key unreadable from Keychain")
        }

        // 2. Real text analysis.
        do {
            let t0 = Date()
            let result = try await service.analyzeMealText("diagnostic plate: moonberry custard with saffron tofu")
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            notes.append("text OK: \"\(result.title)\" \(Int(result.calories)) kcal in \(ms) ms")
        } catch {
            notes.append("text FAILED: \(error.localizedDescription)")
        }

        // 3. Real image analysis using a rendered labeled test photo.
        do {
            let image = testPlateImage
            let t1 = Date()
            let result = try await service.analyzeMealImage(image)
            let ms = Int(Date().timeIntervalSince(t1) * 1000)
            notes.append("image OK: \"\(result.title)\" \(Int(result.calories)) kcal in \(ms) ms")
        } catch {
            notes.append("image FAILED: \(error.localizedDescription)")
        }

        let summary = notes.joined(separator: " | ")
        store(summary)
        print("[GeminiDiagnostics] \(summary)")
    }

    /// Last self-test outcome, for support review.
    static var lastResult: String? {
        UserDefaults.standard.string(forKey: resultKey)
    }

    private static func store(_ value: String) {
        UserDefaults.standard.set(value, forKey: resultKey)
    }

    /// A simple rendered "photo" with large, readable food labels the
    /// vision model can analyze: scrambled eggs, toast and orange juice.
    private static var testPlateImage: Data {
        let size = CGSize(width: 800, height: 600)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            UIColor(white: 0.94, alpha: 1).setFill()
            context.fill(CGRect(x: 80, y: 80, width: 640, height: 440))

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping

            let labels: [(String, CGRect)] = [
                ("Scrambled eggs (2 eggs)", CGRect(x: 110, y: 120, width: 580, height: 70)),
                ("One slice of toast", CGRect(x: 110, y: 280, width: 580, height: 70)),
                ("Orange juice (200 ml)", CGRect(x: 110, y: 430, width: 580, height: 70))
            ]
            for (text, rect) in labels {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 40),
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: paragraph
                ]
                NSAttributedString(string: text, attributes: attrs)
                    .draw(in: rect)
            }
        }
        return image.jpegData(compressionQuality: 0.85) ?? Data()
    }
}