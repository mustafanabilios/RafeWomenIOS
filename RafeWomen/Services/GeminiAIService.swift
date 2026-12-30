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

import Foundation
import os

struct GeminiAIService: AIService {

    static let keyName = "GEMINI_API_KEY"
    private static let layer3Logger = Logger(subsystem: "com.mustafanabil.rafe", category: "analysis.layer3")

    // The steadiest first. Measured on 29 Dec 2026 while Google was busy: 3.1
    // flash-lite answered in about a second, 3.5 flash-lite in one or in seven to
    // nine, 3.5 flash in sixteen or not at all, and all three gave the same numbers.
    // The first is asked a second time because a slow answer is bad luck, not a
    // slow model. release/meals_check.py measures it again.
    private static let textModels = [
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash"
    ]
    // Chosen on weighed plates (release/photos_check.py, 30 Dec 2026, 16 plates twice):
    // 3.1 flash lite was 12 to 13% off in the middle, in about two seconds. 3.5 flash
    // lite was 13% and then 25%, and slow at times. 3.5 flash took fourteen seconds and
    // left two plates of eight unanswered, so it comes last.
    private static let imageModels = [
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash"
    ]
    private static let excludedModelFragments = [
        "-tts", "-transcribe", "omni", "computer-use", "robotics", "lyria",
        "antigravity", "deep-research", "embedding", "nano-banana"
    ]
    private static let models = textModels

    private static func usableModels(_ candidates: [String], image: Bool) -> [String] {
        candidates.filter { model in
            let name = model.lowercased()
            guard !excludedModelFragments.contains(where: { name.contains($0) }) else { return false }
            return image || !name.contains("-image")
        }
    }

    // MARK: - Forensic attempt log (drained by AnalysisPipeline for the trace)

    struct AttemptRecord: Sendable {
        let model: String
        let httpStatus: Int?
        let ms: Int
        let err: String?
    }
    private static let attemptLock = NSLock()
    private nonisolated(unsafe) static var attemptLog: [AttemptRecord] = []

    static func beginAttemptLog() {
        attemptLock.lock()
        attemptLog = []
        attemptLock.unlock()
    }

    static func recordAttempt(_ model: String, _ httpStatus: Int?, _ ms: Int, _ err: String?) {
        attemptLock.lock()
        attemptLog.append(AttemptRecord(model: model, httpStatus: httpStatus, ms: ms,
                                        err: err.map { String($0.prefix(160)) }))
        if attemptLog.count > 8 { attemptLog.removeFirst(attemptLog.count - 8) }
        attemptLock.unlock()
    }

    static func drainAttemptLog() -> [AttemptRecord] {
        attemptLock.lock()
        defer { attemptLock.unlock() }
        let copy = attemptLog
        attemptLog = []
        return copy
    }

    private enum DiagnosticTrace: String {
        case none
        case text
        case backgroundRefine = "background-refine"
    }

    private static let diagnosticLock = NSLock()
    private nonisolated(unsafe) static var didLogTextResponse = false
    private nonisolated(unsafe) static var didLogRefineResponse = false

    private static func claimDiagnostic(_ trace: DiagnosticTrace) -> Bool {
        guard trace != .none else { return false }
        diagnosticLock.lock()
        defer { diagnosticLock.unlock() }
        switch trace {
        case .none: return false
        case .text:
            guard !didLogTextResponse else { return false }
            didLogTextResponse = true
            return true
        case .backgroundRefine:
            guard !didLogRefineResponse else { return false }
            didLogRefineResponse = true
            return true
        }
    }

    private static func logLayer3Invocation(model: String, status: String, milliseconds: Int) {
        let message = "layer3 invoked: \(model) \(status) \(milliseconds)"
        layer3Logger.info("\(message, privacy: .public)")
        #if DEBUG
        print(message)
        #endif
    }

    var isBusyHour: Bool { Self.isBusyHourActive }

    /// One connection for the whole app, warmed when Add meal opens. A session
    /// for each screen would start cold every time and never be freed.
    private static let sharedSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 40
        return URLSession(configuration: config)
    }()
    private var session: URLSession { Self.sharedSession }

    /// How patient an analysis is. The next model is asked as well when the
    /// ones before it stay silent for `headStart`; the first good answer wins.
    private struct Patience {
        let headStart: TimeInterval
        let deadline: TimeInterval

        static let text = Patience(headStart: 2, deadline: 14)
        static let photo = Patience(headStart: 3, deadline: 28)
        static let background = Patience(headStart: 8, deadline: 30)
    }

    // MARK: - AIService

    func prepareForAnalysis() {
        let session = session
        Task.detached(priority: .utility) {
            var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/")!)
            request.httpMethod = "HEAD"
            request.timeoutInterval = 4
            _ = try? await session.data(for: request)
        }
    }

    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
        let prompt = Self.basePrompt + "\n\nMeal description:\n\"" + text + "\""
        return try await performFast(prompt: prompt, imageData: nil, mimeType: nil,
                                     models: Self.usableModels(Self.textModels, image: false),
                                     patience: .text, trace: .text)
    }

    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        try await analyzeMealImage(imageData, onFoods: { _ in })
    }

    func analyzeMealImage(_ imageData: Data, onFoods: @escaping FoodsSoFar) async throws -> MealAnalysisResult {
        return try await performFast(prompt: Self.basePrompt + "\n\n" + Self.photoPrompt, imageData: imageData,
                                     mimeType: "image/jpeg",
                                     models: Self.usableModels(Self.imageModels, image: true),
                                     patience: .photo,
                                     trace: .text,
                                     onFoods: onFoods)
    }

    func refineMealText(_ text: String) async throws -> MealAnalysisResult {
        let prompt = Self.basePrompt + "\n\nMeal description:\n\"" + text + "\""
        return try await performFast(prompt: prompt, imageData: nil, mimeType: nil,
                                     models: Self.usableModels(Self.textModels, image: false),
                                     patience: .background, trace: .backgroundRefine)
    }

    func refineMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        return try await performFast(prompt: Self.basePrompt + "\n\n" + Self.photoPrompt, imageData: imageData,
                                     mimeType: "image/jpeg",
                                     models: ["gemini-3.5-flash"], patience: .background, trace: .backgroundRefine)
    }

    // MARK: - Asking the models

    private func performFast(
        prompt: String,
        imageData: Data?,
        mimeType: String?,
        models: [String],
        patience: Patience,
        trace: DiagnosticTrace,
        onFoods: FoodsSoFar? = nil
    ) async throws -> MealAnalysisResult {
        Self.beginAttemptLog()
        guard let apiKey = ApiKeyManager.shared.get(key: Self.keyName), !apiKey.isEmpty else {
            throw AnalysisError.missingKey
        }

        var parts: [[String: Any]] = [["text": prompt]]
        if let imageData, let mimeType {
            parts.append(["inlineData": ["mimeType": mimeType, "data": imageData.base64EncodedString()]])
        }
        var generationConfig: [String: Any] = [
            // Room for eight foods with their own numbers. A reply that is cut
            // off can't be read at all.
            "maxOutputTokens": 1600,
            "temperature": 0.2,
            "responseMimeType": "application/json",
            "responseSchema": Self.responseSchema
        ]
        // Thinking tokens count inside maxOutputTokens and cost time. A model
        // that doesn't know the setting is asked again without it.
        if models.first?.hasPrefix("gemini-3") == true {
            generationConfig["thinkingConfig"] = ["thinkingLevel": "minimal"]
        }
        let body: [String: Any] = [
            "contents": [["parts": parts]],
            "generationConfig": generationConfig
        ]
        let hasImage = imageData != nil

        let floor = onFoods.map { ReadingFloor(onFoods: $0) }
        return try await HedgedRace.run(
            models, headStart: patience.headStart, deadline: patience.deadline,
            isUnderway: { floor?.isTaken ?? false },
            isFinal: { $0 is NoFoodFound }
        ) { model in
            let reader = UUID()
            var speak: FoodsSoFar?
            if let floor { speak = { foods in floor.say(foods, as: reader) } }
            do {
                return try await ask(
                    model: model, apiKey: apiKey, body: body, hasImage: hasImage,
                    requestTimeout: patience.deadline, trace: trace,
                    onFoods: speak
                )
            } catch {
                floor?.leave(reader)
                throw error
            }
        }
    }

    /// One model, asked again only to drop a setting it refused.
    private func ask(
        model: String,
        apiKey: String,
        body: [String: Any],
        hasImage: Bool,
        requestTimeout: TimeInterval,
        trace: DiagnosticTrace,
        onFoods: FoodsSoFar?
    ) async throws -> MealAnalysisResult {
        func without(_ keys: [String]) -> [String: Any] {
            var plainer = body
            var config = (body["generationConfig"] as? [String: Any]) ?? [:]
            keys.forEach { config.removeValue(forKey: $0) }
            plainer["generationConfig"] = config
            return plainer
        }
        do {
            return try await sendOnce(model: model, apiKey: apiKey, body: body,
                                      requestTimeout: requestTimeout, trace: trace, onFoods: onFoods)
        } catch is ThinkingNotSupported {
            return try await sendOnce(model: model, apiKey: apiKey, body: without(["thinkingConfig"]),
                                      requestTimeout: requestTimeout, trace: trace, onFoods: onFoods)
        } catch let refused as GeminiHTTPFailure where hasImage && refused.httpStatus == 400 {
            return try await sendOnce(model: model, apiKey: apiKey,
                                      body: without(["responseSchema", "responseMimeType"]),
                                      requestTimeout: requestTimeout, trace: trace)
        }
    }

    static func isTransientNetworkFailure(_ error: Error) -> Bool {
        if let failure = error as? GeminiTransportFailure {
            return isTransientNetworkFailure(failure.underlying)
        }
        if let failure = error as? TransientFailure {
            return failure.statusCode == 408 || (500...599).contains(failure.statusCode)
        }
        guard let urlError = error as? URLError else { return false }
        return [
            .timedOut, .networkConnectionLost, .notConnectedToInternet,
            .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed
        ].contains(urlError.code)
    }

    // MARK: - Legacy busy-hour race path (kept for parity)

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
            parts.append(["inlineData": ["mimeType": mimeType, "data": imageData.base64EncodedString()]])
        }
        let body: [String: Any] = [
            "contents": [["parts": parts]],
            "generationConfig": [
                "temperature": 0.2,
                "maxOutputTokens": 200,
                "responseMimeType": "application/json",
                "responseSchema": Self.responseSchema
            ]
        ]
        var lastTransient: TransientFailure?
        var lastError: Error?
        let busy = Self.isBusyHour()
        let waits = busy ? Self.busyRoundWaits : Self.roundWaits
        let startedAt = Date()
        var activeModels = Set(Self.models)
        for round in 0...waits.count {
            guard !activeModels.isEmpty else { break }
            if round > 0, Date().timeIntervalSince(startedAt) > Self.analysisBudget { break }
            do {
                let result = try await raceOnce(models: Array(activeModels), apiKey: apiKey, body: body)
                Self.recordSuccess()
                return result
            } catch let race as RaceFailure {
                activeModels.subtract(race.unavailableModels)
                activeModels.subtract(race.quotaDeadModels)
                if let permanent = race.failures.first(where: Self.isImmediateFailure) { throw permanent }
                lastTransient = race.failures.compactMap { $0 as? TransientFailure }.first
                lastError = race.failures.first
                let poolIsDegrading = !race.unavailableModels.isEmpty || !race.quotaDeadModels.isEmpty
                if activeModels.isEmpty || (poolIsDegrading && Self.cachedModels == nil) {
                    if let discovered = await Self.discoverModels(apiKey: apiKey), !discovered.isEmpty {
                        activeModels = Set(discovered)
                    }
                }
                if activeModels.isEmpty {
                    throw AnalysisError.requestFailed(
                        race.quotaDeadModels.isEmpty
                            ? "The analyzer couldn't be reached right now. Please try again in a little while."
                            : Self.quotaExhaustedMessage
                    )
                }
                if round < waits.count {
                    Self.recordBusySignal()
                    let remaining = Self.analysisBudget - Date().timeIntervalSince(startedAt)
                    let wait = waits[round]
                    if remaining > wait + 2 { try? await Task.sleep(for: .seconds(wait)) } else { break }
                }
            }
        }
        if let lastTransient { throw AnalysisError.requestFailed(Self.friendlyMessage(for: lastTransient.message)) }
        throw lastError ?? AnalysisError.requestFailed("The analyzer is unavailable right now.")
    }

    private func raceOnce(
        models: [String],
        apiKey: String,
        body: [String: Any]
    ) async throws -> MealAnalysisResult {
        try await withThrowingTaskGroup(of: RaceTaskResult.self) { group in
            for model in models {
                group.addTask {
                    do {
                        let result = try await self.attempt(model: model, apiKey: apiKey, body: body)
                        return .completed(model, result)
                    } catch {
                        return .failed(model, error)
                    }
                }
            }
            var failures: [Error] = []
            var unavailable: Set<String> = []
            var quotaDead: Set<String> = []
            while let outcome = try await group.next() {
                switch outcome {
                case .completed(_, let result):
                    group.cancelAll()
                    return result
                case .failed(let model, let error):
                    failures.append(error)
                    if Self.isModelUnavailableError(error) { unavailable.insert(model) }
                    if Self.isQuotaError(error) { quotaDead.insert(model) }
                }
            }
            throw RaceFailure(failures: failures, unavailableModels: unavailable, quotaDeadModels: quotaDead)
        }
    }

    private static let roundWaits: [TimeInterval] = [1.0, 2.5]
    private static let busyRoundWaits: [TimeInterval] = [2.0, 4.0, 7.0]
    private static let analysisBudget: TimeInterval = 75
    private static let quotaExhaustedMessage =
        "The analyzer's free limit is used up for now. Try again a little later — you can also add the meal manually for now."

    private static let stateLock = NSLock()
    private nonisolated(unsafe) static var lastBusySignal: Date?

    private static func recordBusySignal() {
        stateLock.lock(); lastBusySignal = Date(); stateLock.unlock()
    }
    private static func isBusyHour() -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        guard let last = lastBusySignal else { return false }
        return Date().timeIntervalSince(last) < 600
    }
    static var isBusyHourActive: Bool { isBusyHour() }
    private static func recordSuccess() {
        stateLock.lock(); lastBusySignal = nil; stateLock.unlock()
    }

    private func attempt(model: String, apiKey: String, body: [String: Any]) async throws -> MealAnalysisResult {
        do {
            return try await sendOnce(model: model, apiKey: apiKey, body: body)
        } catch is ThinkingNotSupported {
            var config = (body["generationConfig"] as? [String: Any]) ?? [:]
            config.removeValue(forKey: "thinkingConfig")
            var fallback = body
            fallback["generationConfig"] = config
            return try await sendOnce(model: model, apiKey: apiKey, body: fallback)
        }
    }

    // MARK: - Single request

    private func sendOnce(
        model: String,
        apiKey: String,
        body: [String: Any],
        requestTimeout: TimeInterval = 4,
        trace: DiagnosticTrace = .none,
        onFoods: FoodsSoFar? = nil
    ) async throws -> MealAnalysisResult {
        let way = onFoods == nil ? "generateContent" : "streamGenerateContent?alt=sse"
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):\(way)")
        guard let url else { throw AnalysisError.requestFailed("Could not build the request.") }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = requestTimeout

        let startedAt = Date()
        let data: Data
        let response: URLResponse
        do {
            if let onFoods {
                (data, response) = try await readInPieces(request, onFoods: onFoods)
            } else {
                (data, response) = try await session.data(for: request)
            }
        } catch {
            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            Self.logLayer3Invocation(model: model, status: "none", milliseconds: elapsed)
            Self.recordAttempt(model, nil, elapsed, "\(error)")
            throw GeminiTransportFailure(modelName: model, httpStatus: nil,
                                          latencyMilliseconds: elapsed, underlying: error)
        }

        let rawBody = String(data: data, encoding: .utf8) ?? "<non-UTF8 body>"
        guard let http = response as? HTTPURLResponse else {
            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            Self.logLayer3Invocation(model: model, status: "none", milliseconds: elapsed)
            Self.recordAttempt(model, nil, elapsed, rawBody)
            do {
                var result = try Self.result(from: data)
                result.modelName = model
                result.modelLatencyMilliseconds = elapsed
                return result
            } catch {
                throw GeminiHTTPFailure(message: error.localizedDescription, modelName: model,
                                        httpStatus: nil, latencyMilliseconds: elapsed, rawBody: rawBody)
            }
        }

        let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
        Self.logLayer3Invocation(model: model, status: String(http.statusCode), milliseconds: elapsed)
        let logText = (200...299).contains(http.statusCode) ? Self.summary(of: data, raw: rawBody) : rawBody
        Self.recordAttempt(model, http.statusCode, elapsed, logText)

        if (200...299).contains(http.statusCode) {
            do {
                var result = try Self.result(from: data)
                result.modelName = model
                result.modelHTTPStatus = http.statusCode
                result.modelLatencyMilliseconds = elapsed
                return result
            } catch let nothing as NoFoodFound {
                throw nothing
            } catch {
                throw GeminiHTTPFailure(message: error.localizedDescription, modelName: model,
                                        httpStatus: http.statusCode, latencyMilliseconds: elapsed, rawBody: rawBody)
            }
        }

        let message = Self.serverMessage(in: data)
            ?? "The analyzer is unavailable right now (\(http.statusCode))."
        let loweredBody = rawBody.lowercased()
        let generationConfig = body["generationConfig"] as? [String: Any]
        if http.statusCode == 400,
           generationConfig?["thinkingConfig"] != nil,
           Self.isThinkingConfigRejection(loweredBody) {
            throw ThinkingNotSupported()
        }
        if http.statusCode == 404 || loweredBody.contains("model_not_found")
            || (http.statusCode == 400 && Self.isModelUnavailable(message)) {
            throw ModelNotFound(modelName: model, statusCode: http.statusCode,
                                latencyMilliseconds: elapsed, rawBody: rawBody)
        }
        if [400, 401, 403].contains(http.statusCode) {
            throw GeminiHTTPFailure(message: message, modelName: model, httpStatus: http.statusCode,
                                    latencyMilliseconds: elapsed, rawBody: rawBody)
        }
        let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
            .flatMap(TimeInterval.init)
            .flatMap { (0...10).contains($0) ? $0 : nil }
        throw TransientFailure(message: message, retryAfter: retryAfter, statusCode: http.statusCode,
                               modelName: model, latencyMilliseconds: elapsed)
    }

    /// The same request, read line by line as the server writes it.
    private func readInPieces(_ request: URLRequest, onFoods: FoodsSoFar) async throws -> (Data, URLResponse) {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            var refusal = Data()
            for try await byte in bytes { refusal.append(byte) }
            return (refusal, response)
        }
        var reply = StreamedReply()
        for try await line in bytes.lines where line.hasPrefix("data:") {
            if let foods = reply.take(Data(line.dropFirst(5).utf8)) { onFoods(foods) }
        }
        return (reply.whole, response)
    }

    private struct ThinkingNotSupported: Error {}

    private static func isThinkingConfigRejection(_ body: String) -> Bool {
        let mentionsThinking = body.contains("thinkingconfig") || body.contains("thinking budget")
            || body.contains("thinkinglevel") || body.contains("thinking_level")
        let rejectsField = [
            "not supported", "unsupported", "unknown name", "unknown field",
            "unrecognized", "cannot find field", "not allowed", "invalid argument"
        ].contains(where: { body.contains($0) })
        return mentionsThinking && rejectsField
    }

    private static func isModelUnavailable(_ message: String) -> Bool {
        let lowered = message.lowercased()
        return lowered.contains("no longer available")
            || lowered.contains("not found")
            || lowered.contains("does not exist")
            || lowered.contains("is not supported")
            || lowered.contains("unsupported")
    }

    private static func friendlyMessage(for rawMessage: String) -> String {
        let lowered = rawMessage.lowercased()
        if lowered.contains("high demand") || lowered.contains("overload")
            || lowered.contains("rate limit") || lowered.contains("quota")
            || lowered.contains("exhausted") || lowered.contains("resource") {
            return "The analyzer is busy right now. Give it a few seconds and try again."
        }
        if lowered.contains("couldn't be reached") {
            return "The analyzer couldn't be reached. Check your connection and try again."
        }
        return rawMessage
    }

    private static func isInvalidKeyError(_ error: Error) -> Bool {
        guard case let AnalysisError.requestFailed(message) = error else { return false }
        let lowered = message.lowercased()
        return lowered.contains("api key not valid") || lowered.contains("api_key_invalid")
            || lowered.contains("api key expired") || lowered.contains("api key was revoked")
            || lowered.contains("api key not authorized")
    }

    private static func isImmediateFailure(_ error: Error) -> Bool {
        isPermanentInputIssue(error) || isInvalidKeyError(error)
    }

    // MARK: - Live model discovery

    static func discoverLiveModels(apiKey: String) async -> [String]? {
        var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100")!)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 4

        struct LiveModelList: Decodable {
            struct Entry: Decodable {
                var name: String
                var supportedGenerationMethods: [String]?
            }
            var models: [Entry]?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(LiveModelList.self, from: data)
            return (decoded.models ?? [])
                .filter { ($0.supportedGenerationMethods ?? []).contains("bidiGenerateContent") }
                .map { $0.name.replacingOccurrences(of: "models/", with: "") }
        } catch {
            return nil
        }
    }

    // MARK: - Model discovery

    private static let discoveryLock = NSLock()
    private nonisolated(unsafe) static var cachedModels: [String]?
    private nonisolated(unsafe) static var discoveryFailedThisSession = false

    static var invalidKeyMessage =
        "The analyzer's API key was rejected. Check that the key in the analyzer settings is correct and active."

    static func discoverModels(apiKey: String) async -> [String]? {
        if let cached = cachedModels { return cached }
        guard !discoveryFailedThisSession else { return nil }
        var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100")!)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 10
        struct ModelList: Decodable {
            struct Entry: Decodable {
                var name: String
                var supportedGenerationMethods: [String]?
            }
            var models: [Entry]?
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return nil }
            if [400, 401, 403].contains(http.statusCode) {
                discoveryFailedThisSession = true
                return nil
            }
            guard http.statusCode == 200 else {
                discoveryFailedThisSession = true
                return nil
            }
            let decoded = try JSONDecoder().decode(ModelList.self, from: data)
            let entries: [ModelList.Entry] = decoded.models ?? []
            let blocked = ["tts", "image", "audio", "thinking", "embedding", "live"]
            let usable = entries
                .filter { ($0.supportedGenerationMethods ?? []).contains("generateContent") }
                .map { $0.name.replacingOccurrences(of: "models/", with: "") }
                .filter { name in name.contains("flash") && !blocked.contains { name.lowercased().contains($0) } }
            let preferred = ["gemini-3.5-flash", "gemini-3.5-flash-lite", "gemini-2.5-flash"]
            let ordered = preferred.filter { usable.contains($0) }
                + usable.filter { !preferred.contains($0) }
            guard !ordered.isEmpty else {
                discoveryFailedThisSession = true
                return nil
            }
            discoveryLock.withLock { cachedModels = ordered }
            return ordered
        } catch {
            discoveryFailedThisSession = true
            return nil
        }
    }

    private static func isQuotaError(_ error: Error) -> Bool {
        guard let failure = error as? TransientFailure else { return false }
        let lowered = failure.message.lowercased()
        return lowered.contains("exhausted") || lowered.contains("quota")
            || lowered.contains("exceeded your current quota")
    }

    private enum RaceTaskResult {
        case completed(String, MealAnalysisResult)
        case failed(String, Error)
    }

    private struct RaceFailure: Error {
        var failures: [Error]
        var unavailableModels: Set<String>
        var quotaDeadModels: Set<String> = []
    }

    struct TransientFailure: Error, Layer3FailureDetails {
        var message: String
        var retryAfter: TimeInterval?
        var statusCode: Int
        var modelName: String
        var latencyMilliseconds: Int
        var httpStatus: Int? { statusCode }
    }

    struct ModelNotFound: LocalizedError, Layer3FailureDetails {
        var modelName: String
        var statusCode: Int
        var latencyMilliseconds: Int
        var rawBody: String
        var httpStatus: Int? { statusCode }
        var errorDescription: String? { "Gemini model unavailable (HTTP \(statusCode)): \(rawBody)" }
    }

    struct GeminiHTTPFailure: LocalizedError, Layer3FailureDetails {
        var message: String
        var modelName: String
        var httpStatus: Int?
        var latencyMilliseconds: Int
        var rawBody: String
        var errorDescription: String? { message }
    }

    struct GeminiTransportFailure: LocalizedError, Layer3FailureDetails {
        var modelName: String
        var httpStatus: Int? = nil
        var latencyMilliseconds: Int
        var underlying: Error
        var errorDescription: String? { underlying.localizedDescription }
    }

    private static func isModelUnavailableError(_ error: Error) -> Bool {
        if case let AnalysisError.requestFailed(message) = error {
            return isModelUnavailable(message)
        }
        return false
    }

    private static func isPermanentInputIssue(_ error: Error) -> Bool {
        guard case let AnalysisError.requestFailed(message) = error else { return false }
        return message.lowercased().contains("could not be analyzed")
    }

    // MARK: - Prompt

    // release/meals_check.py reads the prompt and the schema from here and tries
    // them on real meals before every TestFlight build.
    private static let basePrompt = """
    You are Rafe's nutrition estimator. Input: a meal in free text (any language,
    often Arabic dialect or English) or a food photo. Output ONLY JSON per schema.
    items: one line per food she would name herself, at most 8. A cooked dish is one
    line; never list a dish and its ingredients both. Ignore anything she says she
    left out. If there is nothing to eat or drink in it, items is [].
    n: the food, short, in the language she wrote in (English for a photo).
    q: the amount eaten. Always start with digits, also for words like "half" or
    Arabic duals: "150 g", "330 ml", "2 pieces", "0.5 cup". Don't repeat the food's
    name in it. If she gave an amount, use exactly that. If not, a usual home or
    restaurant portion.
    k, p, c, f: kcal and grams of protein, carbohydrate and fat of that amount of that
    food as eaten, from food composition tables. Each food has its own values; k is
    close to 4p + 4c + 9f except for alcohol.
    name: the whole meal in a few words, in her language.
    note: the one guess that moves the total most, so she can check it, in English, at
    most 12 words: "I took the rice as half a cup, cooked." No praise, no advice.
    conf: 0 to 1, how sure you are.
    """

    /// Follows the prompt above when she sends a photo.
    // release/photos_check.py reads it from here and tries it on weighed plates.
    private static let photoPrompt = """
    This is a photo she took of her meal. List only food and drink you can see.
    Estimate each amount in grams from its size next to the plate; count what can be
    counted.
    note: the amount you are least sure of, so she can check it.
    """

    // MARK: - Compact response schema

    private static let schemaJSON = #"""
    {
      "type": "OBJECT",
      "properties": {
        "items": {
          "type": "ARRAY",
          "items": {
            "type": "OBJECT",
            "properties": {
              "n": {"type": "STRING"},
              "q": {"type": "STRING"},
              "k": {"type": "NUMBER"},
              "p": {"type": "NUMBER"},
              "c": {"type": "NUMBER"},
              "f": {"type": "NUMBER"}
            },
            "required": ["n", "q", "k", "p", "c", "f"],
            "propertyOrdering": ["n", "q", "k", "p", "c", "f"]
          }
        },
        "name": {"type": "STRING"},
        "note": {"type": "STRING"},
        "conf": {"type": "NUMBER"}
      },
      "required": ["items", "name", "conf"],
      "propertyOrdering": ["items", "name", "note", "conf"]
    }
    """#

    private static let responseSchema: [String: Any] =
        (try? JSONSerialization.jsonObject(with: Data(schemaJSON.utf8))) as? [String: Any] ?? [:]

    // MARK: - Response parsing

    private struct GeminiResponse: Decodable {
        struct Candidate: Decodable {
            struct Content: Decodable {
                struct Part: Decodable {
                    var text: String?
                    var thought: Bool?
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
        if response?.candidates?.first?.finishReason == "MAX_TOKENS" {
            throw AnalysisError.requestFailed("The analyzer's reply was cut off.")
        }

        let candidateTexts = (response?.candidates?.first?.content?.parts ?? [])
            .filter { $0.thought != true }
            .compactMap { $0.text }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        // Prefer the part that actually carries the JSON payload; thought
        // preludes ("Here is…", "Her…") never begin with "{".
        let text = candidateTexts.first { $0.hasPrefix("{") }
            ?? candidateTexts.first { $0.contains("{") }
            ?? candidateTexts.first
        guard let payloadJSON = text.flatMap({ Self.payloadJSON(from: $0) }),
              let payload = try? JSONSerialization.jsonObject(with: payloadJSON) as? [String: Any],
              let rawItems = payload["items"] as? [[String: Any]] else {
            throw AnalysisError.requestFailed("The analyzer returned something unreadable. Try again.")
        }
        let items = foods(from: rawItems)
        if rawItems.isEmpty { throw NoFoodFound() }
        guard !items.isEmpty else {
            throw AnalysisError.requestFailed("The analyzer returned an unclear estimate. Try rephrasing the meal.")
        }

        return MealAnalysisResult(
            title: (payload["name"] as? String) ?? "A meal",
            calories: items.reduce(0) { $0 + $1.calories },
            proteinGrams: items.reduce(0) { $0 + $1.proteinGrams },
            carbohydrateGrams: items.reduce(0) { $0 + $1.carbohydrateGrams },
            fatGrams: items.reduce(0) { $0 + $1.fatGrams },
            summary: (payload["note"] as? String) ?? "Estimated gently — review and adjust what feels right.",
            status: .analyzed,
            items: items,
            confidence: number(payload["conf"], fallback: 0.6),
            isModelGenerated: true
        )
    }

    /// Each food with its own amount and its own numbers, in whole grams so
    /// what she reads always adds up to the total.
    static func foods(from rawItems: [[String: Any]]) -> [FoodItem] {
        rawItems.prefix(12).compactMap { raw in
            let name = (raw["n"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return nil }
            let amount = (raw["q"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            func grams(_ key: String) -> Double {
                let value = number(raw[key])
                return value.isFinite ? max(0, value).rounded() : 0
            }
            let protein = grams("p"), carbs = grams("c"), fat = grams("f")
            let stated = grams("k")
            return FoodItem(
                name: name,
                portionDescription: amount.isEmpty ? nil : FoodAmount(amount).text,
                calories: stated > 0 ? stated : 4 * protein + 4 * carbs + 9 * fat,
                proteinGrams: protein,
                carbohydrateGrams: carbs,
                fatGrams: fat
            )
        }
    }

    /// Strips code fences, thinking preambles ("Here is…"), and any prose
    /// around the payload: extracts the first complete {...} JSON object.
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
        if let start = trimmed.firstIndex(of: "{"),
           let end = trimmed.lastIndex(of: "}") {
            let jsonStr = String(trimmed[start...end])
            if let data = jsonStr.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data)) != nil {
                return data
            }
        }
        return trimmed.data(using: .utf8)
    }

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

    private static func summary(of data: Data, raw: String) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(raw.suffix(160))
        }
        let candidate = (json["candidates"] as? [[String: Any]])?.first
        let usage = json["usageMetadata"] as? [String: Any]
        let finish = candidate?["finishReason"] as? String ?? "?"
        let out = usage?["candidatesTokenCount"] ?? "?"
        let thoughts = usage?["thoughtsTokenCount"] ?? 0
        return "finish=\(finish) out=\(out) thoughts=\(thoughts)"
    }

    // MARK: - Helpers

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

enum AIServiceFactory {
    static func makePipeline() -> AnalysisPipeline {
        #if DEBUG
        guard ApiKeyManager.shared.has(key: GeminiAIService.keyName) else {
            return AnalysisPipeline(modelService: MockAIService())
        }
        #endif
        return AnalysisPipeline(modelService: GeminiAIService())
    }

    static func makeDefault() -> AIService {
        makePipeline()
    }
}

