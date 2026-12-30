//
//  FoodsInProgress.swift
//  RafeWomen
//
//  An answer is read while it is still being written: each food is handed on
//  as soon as its own line is complete, so she sees her plate being
//  understood instead of a spinner.
//

import Foundation

/// Hears the foods read so far, all of them each time.
typealias FoodsSoFar = @Sendable ([FoodItem]) -> Void

enum FoodsInProgress {
    /// The complete entries of "items" in a JSON text that may stop anywhere.
    static func entries(in text: String) -> [[String: Any]] {
        guard let key = text.range(of: "\"items\""),
              let open = text[key.upperBound...].firstIndex(of: "[") else { return [] }
        var entries: [[String: Any]] = []
        var depth = 0
        var start: String.Index?
        var isInText = false
        var isEscaped = false
        var index = text.index(after: open)
        while index < text.endIndex {
            let character = text[index]
            if isInText {
                if isEscaped {
                    isEscaped = false
                } else if character == "\\" {
                    isEscaped = true
                } else if character == "\"" {
                    isInText = false
                }
            } else {
                switch character {
                case "\"":
                    isInText = true
                case "{":
                    if depth == 0 { start = index }
                    depth += 1
                case "}":
                    depth -= 1
                    if depth == 0, let first = start {
                        let entry = Data(text[first...index].utf8)
                        if let read = (try? JSONSerialization.jsonObject(with: entry)) as? [String: Any] {
                            entries.append(read)
                        }
                        start = nil
                    }
                case "]":
                    if depth == 0 { return entries }
                default:
                    break
                }
            }
            index = text.index(after: index)
        }
        return entries
    }
}

/// A reply that comes in pieces, put together again.
struct StreamedReply {
    private(set) var text = ""
    private var finishReason: String?
    private var blockReason: String?
    private var foodsRead = 0

    /// Takes one piece. The foods so far when it completed at least one more.
    mutating func take(_ piece: Data) -> [FoodItem]? {
        guard let object = (try? JSONSerialization.jsonObject(with: piece)) as? [String: Any] else { return nil }
        if let feedback = object["promptFeedback"] as? [String: Any], let reason = feedback["blockReason"] as? String {
            blockReason = reason
        }
        guard let candidate = (object["candidates"] as? [[String: Any]])?.first else { return nil }
        if let reason = candidate["finishReason"] as? String { finishReason = reason }
        let parts = (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
        let added = parts.filter { ($0["thought"] as? Bool) != true }.compactMap { $0["text"] as? String }.joined()
        guard !added.isEmpty else { return nil }
        text += added
        guard added.contains("}") else { return nil }
        let foods = GeminiAIService.foods(from: FoodsInProgress.entries(in: text))
        guard foods.count > foodsRead else { return nil }
        foodsRead = foods.count
        return foods
    }

    /// The same reply as if it had come in one piece, for the usual reading.
    var whole: Data {
        var reply: [String: Any] = [:]
        if let blockReason { reply["promptFeedback"] = ["blockReason": blockReason] }
        if !text.isEmpty || finishReason != nil {
            var candidate: [String: Any] = ["content": ["parts": [["text": text]]]]
            if let finishReason { candidate["finishReason"] = finishReason }
            reply["candidates"] = [candidate]
        }
        return (try? JSONSerialization.data(withJSONObject: reply)) ?? Data()
    }
}

/// When two are reading the same photo, only the one that spoke first is
/// shown, so foods don't jump between two answers.
final class ReadingFloor: @unchecked Sendable {
    private let lock = NSLock()
    private var speaker: UUID?
    private let onFoods: FoodsSoFar

    init(onFoods: @escaping FoodsSoFar) {
        self.onFoods = onFoods
    }

    var isTaken: Bool { lock.withLock { speaker != nil } }

    func say(_ foods: [FoodItem], as reader: UUID) {
        let isHeard = lock.withLock { () -> Bool in
            if speaker == nil { speaker = reader }
            return speaker == reader
        }
        if isHeard { onFoods(foods) }
    }

    /// Its answer broke off. The next one to speak is heard from its first food.
    func leave(_ reader: UUID) {
        lock.withLock { if speaker == reader { speaker = nil } }
    }
}

/// Rafe looked, and there is nothing to eat in it. That is an answer, not a
/// failure.
struct NoFoodFound: LocalizedError {
    var isPhoto = true

    var errorDescription: String? {
        isPhoto
            ? "Take another a little closer, or describe the meal."
            : "Rafe couldn't find any food in that. Name what you had, like \u{201C}rice and chicken\u{201D}."
    }
}
