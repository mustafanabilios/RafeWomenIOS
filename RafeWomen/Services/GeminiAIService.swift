//
//  GeminiAIService.swift
//  RafeWomen
//
//  Real meal analysis backed by Google's Gemini API (free tier). The
//  key lives in the Keychain via ApiKeyManager and is never embedded in
//  code. The prompt is multilingual by design: users may describe meals
//  in their own language, slang or mixed phrasing, and the model breaks
//  the meal into per-item estimates that the user still reviews and
//  edits before saving.
//
//  The free-tier flash models return HTTP 503 ("high demand" /
//  "overloaded") very often at peak times. Instead of surfacing that
//  instantly, the service retries each model with jittered backoff,
//  honors Retry-After, and walks across the whole model list before
//  reporting a failure to the user.
//

import Foundation

struct GeminiAIService: AIService {

    static let keyName = "GEMINI_API_KEY"

    /// Fast models that understand text and images, tried in order.
    /// Google retires models over time, so the service walks this list
    /// and skips any model the API reports as unavailable. An overload
    /// on one model is also a reason to try the next one: their load
    /// pools are separate.
    private static let models = [
        "gemini-3.8-flash",   // current recommendation from the API
        "gemini-2.5-flash",   // previous fast generation
        "gemini-flash-latest" // rolling alias that always maps to the newest flash model
    ]

    /// Attempts per model before moving on to the next one. Each retry
    /// waits with jittered backoff, so a busy-model window of a few
    /// seconds is usually absorbed without the user seeing a banner.
    private static let attemptsPerModel = 2

    /// Base backoff delays per attempt index, with ±0.4 s jitter added.
    private static let backoffDelays: [TimeInterval] = [0.8, 2.0]

    private let session: URLSession

    init(timeout: TimeInterval = 45) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        self.session = URLSession(configuration: config)
    }

    // MARK: - AIService

    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
        let prompt = Self.basePrompt + "\n\nMeal description:\n\"" + text + "\""
        return try await perform(prompt: prompt, imageData: nil, mimeType: nil)
    }

    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        try await perform(
            prompt: Self.basePrompt,
            imageData: imageData,
            mimeType: Self.sniffedMimeType(for: imageData)
        )
    }

    // MARK: - Request

    private func perform(
        prompt: String,
        imageData: Data?,
        mimeType: String?
    ) async throws -> MealAnalysisResult {
        guard let apiKey = ApiKeyManager.shared.get(key: Self.keyName), !apiKey.isEmpty else {
            throw AnalysisError.missingKey
        }

        var parts: [[String: Any]] = [["text": prompt]]
        if let imageData, let mimeType {
            parts.append([
                "inlineData": [
                    "mimeType": mimeType,
                    "data": imageData.base64EncodedString()
                ]
            ])
        }

        let body: [String: Any] = [
            "contents": [["parts": parts]],
            "generationConfig": [
                "temperature": 0.2,
                "responseMimeType": "application/json",
                "responseSchema": Self.responseSchema
            ]
        ]

        var lastTransient: TransientFailure?
        var lastError: Error?

        for model in Self.models {
            for tryIndex in 0..<Self.attemptsPerModel {
                do {
                    return try await attempt(model: model, apiKey: apiKey, body: body)
                } catch let failure as TransientFailure {
                    // Busy, rate-limited or unreachable — worth waiting
                    // and trying again, then trying the next model.
                    lastTransient = failure
                    if tryIndex < Self.attemptsPerModel - 1 {
                        let base = Self.backoffDelays[min(tryIndex, Self.backoffDelays.count - 1)]
                        let jitter = Double.random(in: -0.4...0.4)
                        let delay = failure.retryAfter ?? max(0.3, base + jitter)
                        try? await Task.sleep(for: .seconds(delay))
                    }
                } catch let error as AnalysisError {
                    if case .requestFailed(let message) = error,
                       Self.isModelUnavailable(message) {
                        lastError = error
                        break // retired or unknown model — try the next one
                    }
                    throw error // user's key, blocked input etc. — not retryable
                } catch {
                    // URLSession transport failure (offline, timeout).
                    lastTransient = TransientFailure(
                        message: "The analyzer couldn't be reached.",
                        retryAfter: nil
                    )
                    if tryIndex < Self.attemptsPerModel - 1 {
                        try? await Task.sleep(for: .seconds(1.0))
                    }
                }
            }
        }

        if let lastTransient {
            throw AnalysisError.requestFailed(Self.friendlyMessage(for: lastTransient.message))
        }
        throw lastError ?? AnalysisError.requestFailed("The analyzer is unavailable right now.")
    }

    private func attempt(
        model: String,
        apiKey: String,
        body: [String: Any]
    ) async throws -> MealAnalysisResult {
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")
        guard let url else {
            throw AnalysisError.requestFailed("Could not build the request.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The header form is accepted by every key format, including the
        // newer Google key styles that the query-parameter form rejects.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse {
            if (200...299).contains(http.statusCode) {
                return try Self.result(from: data)
            }
            let message = Self.serverMessage(in: data)
                ?? "The analyzer is unavailable right now (\(http.statusCode))."
            if [400, 401, 403, 404].contains(http.statusCode) {
                // Key, request or model-identity problems: permanent for
                // this model. Model identity problems are detected by
                // the caller and walked to the next model.
                throw AnalysisError.requestFailed(message)
            }
            // 429 / 500 / 503 / 504 and anything else: transient.
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
                .flatMap(TimeInterval.init)
                .flatMap { (0...10).contains($0) ? $0 : nil }
            throw TransientFailure(message: message, retryAfter: retryAfter)
        }

        return try Self.result(from: data)
    }

    /// True when the API's error indicates the requested model itself is
    /// gone or unknown — worth retrying with a different model — rather
    /// than a problem with the user's input.
    private static func isModelUnavailable(_ message: String) -> Bool {
        let lowered = message.lowercased()
        return lowered.contains("no longer available")
            || lowered.contains("not found")
            || lowered.contains("does not exist")
            || lowered.contains("is not supported")
            || lowered.contains("unsupported")
    }

    /// Replaces Google's raw overload copy with calm, app-voiced text.
    private static func friendlyMessage(for rawMessage: String) -> String {
        let lowered = rawMessage.lowercased()
        if lowered.contains("high demand")
            || lowered.contains("overload")
            || lowered.contains("rate limit")
            || lowered.contains("quota")
            || lowered.contains("exhausted")
            || lowered.contains("resource") {
            return "The analyzer is busy right now. Give it a few seconds and try again."
        }
        if lowered.contains("couldn't be reached") {
            return "The analyzer couldn't be reached. Check your connection and try again."
        }
        return rawMessage
    }

    /// A failure that is worth waiting for and retrying: server
    /// overload, rate limiting, or a transport error.
    private struct TransientFailure: Error {
        var message: String
        var retryAfter: TimeInterval?
    }

    // MARK: - Prompt

    private static let basePrompt = """
    You are the meal-estimation engine inside Rafe, a nutrition companion app for women. \
    Estimate the nutrition of the meal described below (a free-text description, a photo, or both).

    The user may write in ANY language, including slang, casual phrasing, mixed languages or \
    misspellings — interpret it naturally and figure out the foods and quantities.

    Rules:
    - Split the meal into its distinct foods or drinks. For example, "one plate of chicken breast \
    with 1 pita bread and 1 soda drink" becomes three items: chicken breast, pita bread, soda drink.
    - For each item, estimate the most likely portion and its calories, protein, carbohydrate and \
    fat in grams. Be realistic, not optimistic, and consistent between items and totals.
    - item names: use the user's own language if the description is in one; otherwise use the meal's \
    most likely language. Keep names short.
    - portion: a short human phrase, e.g. "300 g", "1 cup cooked", "1 can (330 ml)".
    - totalCalories, totalProteinGrams, totalCarbohydrateGrams and totalFatGrams must equal the sum \
    of the items, rounded to whole numbers.
    - title: a short name for the whole meal, in the user's language.
    - summary: ONE short, warm sentence in the user's language saying this is an estimate to review \
    and edit. Never give medical advice.
    - Respond ONLY with JSON matching the given schema.
    """

    // MARK: - Response schema

    private static let responseSchema: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "title": ["type": "STRING"],
            "summary": ["type": "STRING"],
            "items": [
                "type": "ARRAY",
                "items": [
                    "type": "OBJECT",
                    "properties": [
                        "name": ["type": "STRING"],
                        "portion": ["type": "STRING"],
                        "calories": ["type": "NUMBER"],
                        "proteinGrams": ["type": "NUMBER"],
                        "carbohydrateGrams": ["type": "NUMBER"],
                        "fatGrams": ["type": "NUMBER"]
                    ],
                    "required": ["name", "calories", "proteinGrams", "carbohydrateGrams", "fatGrams"]
                ]
            ],
            "totalCalories": ["type": "NUMBER"],
            "totalProteinGrams": ["type": "NUMBER"],
            "totalCarbohydrateGrams": ["type": "NUMBER"],
            "totalFatGrams": ["type": "NUMBER"]
        ],
        "required": [
            "title", "summary", "items",
            "totalCalories", "totalProteinGrams", "totalCarbohydrateGrams", "totalFatGrams"
        ]
    ]

    // MARK: - Response parsing

    private struct GeminiResponse: Decodable {
        struct Candidate: Decodable {
            struct Content: Decodable {
                struct Part: Decodable {
                    var text: String?
                }
                var parts: [Part]?
            }
            var content: Content?
            var finishReason: String?
        }
        struct PromptFeedback: Decodable {
            var blockReason: String?
        }
        var candidates: [Candidate]?
        var promptFeedback: PromptFeedback?
        var error: ApiErrorBody?
    }

    private struct ApiErrorBody: Decodable {
        var code: Int?
        var message: String?
        var status: String?
    }

    private static func result(from data: Data) throws -> MealAnalysisResult {
        let response = try? JSONDecoder().decode(GeminiResponse.self, from: data)

        if let apiError = response?.error {
            throw AnalysisError.requestFailed(apiError.message ?? "The analyzer is unavailable right now.")
        }
        if let blocked = response?.promptFeedback?.blockReason {
            throw AnalysisError.requestFailed("That input could not be analyzed (\(blocked)). Try describing it in words instead.")
        }

        let text = response?.candidates?.first?.content?.parts?
            .compactMap { $0.text }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        guard let payloadJSON = text.flatMap({ Self.payloadJSON(from: $0) }) else {
            throw AnalysisError.requestFailed("The analyzer returned something unreadable. Try again.")
        }

        guard
            let payload = try? JSONSerialization.jsonObject(with: payloadJSON) as? [String: Any],
            let itemsRaw = payload["items"] as? [[String: Any]],
            !itemsRaw.isEmpty
        else {
            throw AnalysisError.requestFailed("The analyzer returned an unclear estimate. Try rephrasing the meal.")
        }

        let items = itemsRaw.map { raw in
            FoodItem(
                name: (raw["name"] as? String) ?? "Food item",
                portionDescription: raw["portion"] as? String,
                calories: number(raw["calories"]),
                proteinGrams: number(raw["proteinGrams"]),
                carbohydrateGrams: number(raw["carbohydrateGrams"]),
                fatGrams: number(raw["fatGrams"])
            )
        }

        let sumCalories = items.reduce(0) { $0 + $1.calories }
        let sumProtein = items.reduce(0) { $0 + $1.proteinGrams }
        let sumCarbs = items.reduce(0) { $0 + $1.carbohydrateGrams }
        let sumFat = items.reduce(0) { $0 + $1.fatGrams }

        return MealAnalysisResult(
            title: (payload["title"] as? String) ?? "Logged meal",
            calories: number(payload["totalCalories"], fallback: sumCalories),
            proteinGrams: number(payload["totalProteinGrams"], fallback: sumProtein),
            carbohydrateGrams: number(payload["totalCarbohydrateGrams"], fallback: sumCarbs),
            fatGrams: number(payload["totalFatGrams"], fallback: sumFat),
            fiberGrams: nil,
            summary: (payload["summary"] as? String)
                ?? "Estimated from your input. Review the values and edit anything that looks off — you know your meal best.",
            status: .analyzed,
            items: items
        )
    }

    /// Strips optional code fences some models wrap around JSON.
    private static func payloadJSON(from text: String) -> Data? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            trimmed = trimmed
                .trimmingCharacters(in: CharacterSet(charactersIn: "`"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("json") {
                trimmed = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed.data(using: .utf8)
    }

    /// Lenient number read: models occasionally emit "300" as a string.
    private static func number(_ value: Any?, fallback: Double = 0) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return (string as NSString).doubleValue }
        return fallback
    }

    private static func serverMessage(in data: Data) -> String? {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let error = json["error"] as? [String: Any],
            let message = error["message"] as? String
        else { return nil }
        return message
    }

    // MARK: - Helpers

    private static func sniffedMimeType(for data: Data) -> String {
        if data.starts(with: [0xFF, 0xD8]) { return "image/jpeg" }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if data.count > 12, let range = data.range(of: Data("ftyp".utf8), in: 4..<12),
           data.count > range.upperBound + 3 {
            let brand = String(decoding: data[(range.upperBound)..<(range.upperBound + 4)], as: UTF8.self)
            if brand.lowercased().hasPrefix("heic") || brand.lowercased().hasPrefix("heix") {
                return "image/heic"
            }
        }
        return "image/jpeg"
    }

    enum AnalysisError: LocalizedError {
        case missingKey
        case requestFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingKey:
                return "The AI analyzer is not connected yet. You can still add the meal by entering the numbers yourself."
            case .requestFailed(let message):
                return message
            }
        }
    }
}

// MARK: - Factory

/// Picks the analysis service available in this install: the real
/// Gemini analyzer when the user has connected a key, otherwise the
/// deterministic mock so the flow always works.
enum AIServiceFactory {
    static func makeDefault() -> AIService {
        if ApiKeyManager.shared.has(key: GeminiAIService.keyName) {
            return GeminiAIService()
        }
        return MockAIService()
    }
}