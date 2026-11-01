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
//  reporting a failure to the user. Requests run with thinking
//  disabled and bounded output so answers arrive in a few seconds —
//  matching the raw latency the same models show elsewhere.
//

import Foundation
import os

struct GeminiAIService: AIService {

    static let keyName = "GEMINI_API_KEY"
    private static let layer3Logger = Logger(subsystem: "com.mustafanabil.rafe", category: "analysis.layer3")

    private static let textModels = [
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash"
    ]
    private static let imageModels = [
        "gemini-3.5-flash",
        "gemini-3.5-flash-lite",
        "gemini-2.5-flash"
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

    /// The analyzer's honest busy-hour flag for waiting UI.
    var isBusyHour: Bool { Self.isBusyHourActive }

    private let session: URLSession
    private let refinementSession: URLSession
    private let imageSession: URLSession

    init(timeout: TimeInterval = 4) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        self.session = URLSession(configuration: config)

        let refinementConfig = URLSessionConfiguration.default
        refinementConfig.timeoutIntervalForRequest = 12
        refinementConfig.timeoutIntervalForResource = 12
        self.refinementSession = URLSession(configuration: refinementConfig)

        let imageConfig = URLSessionConfiguration.default
        imageConfig.timeoutIntervalForRequest = 15
        imageConfig.timeoutIntervalForResource = 15
        self.imageSession = URLSession(configuration: imageConfig)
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
                                     models: Self.usableModels(Self.textModels, image: false), timeout: 4, trace: .text)
    }

    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        return try await performFast(prompt: Self.basePrompt, imageData: imageData,
                                     mimeType: "image/jpeg",
                                     models: Self.usableModels(Self.imageModels, image: true),
                                     timeout: 10,
                                     trace: .text)
    }

    func refineMealText(_ text: String) async throws -> MealAnalysisResult {
        let prompt = Self.basePrompt + "\n\nMeal description:\n\"" + text + "\""
        return try await performFast(prompt: prompt, imageData: nil, mimeType: nil,
                                     models: Self.usableModels(Self.textModels, image: false), timeout: 10, trace: .backgroundRefine)
    }

    func refineMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        return try await performFast(prompt: Self.basePrompt, imageData: imageData,
                                     mimeType: "image/jpeg",
                                     models: ["gemini-3.5-flash"], timeout: 15, trace: .backgroundRefine)
    }

    private func performFast(
        prompt: String,
        imageData: Data?,
        mimeType: String?,
        models: [String],
        timeout: TimeInterval,
        trace: DiagnosticTrace
    ) async throws -> MealAnalysisResult {
        guard let apiKey = ApiKeyManager.shared.get(key: Self.keyName), !apiKey.isEmpty else {
            if Self.claimDiagnostic(trace) {
                #if DEBUG
                print("[Gemini diagnostic][\(trace.rawValue)] HTTP_STATUS=<none> ERROR_BODY=AI service key unavailable")
                #endif
            }
            throw AnalysisError.missingKey
        }

        var parts: [[String: Any]] = [["text": prompt]]
        if let imageData, let mimeType {
            parts.append(["inlineData": ["mimeType": mimeType, "data": imageData.base64EncodedString()]])
        }
        var generationConfig: [String: Any] = [
            "maxOutputTokens": imageData == nil ? 200 : 120,
            "temperature": 0.2,
            "responseMimeType": "application/json",
            "responseSchema": Self.responseSchema
        ]
        let body: [String: Any] = [
            "contents": [["parts": parts]],
            "generationConfig": generationConfig
        ]

        if imageData != nil {
            return try await performImageFast(apiKey: apiKey, body: body, models: models,
                                              timeout: timeout, trace: trace)
        }

        var lastModelNotFound: ModelNotFound?
        var lastImageParsingFailure: Error?
        var transientRetryUsed = false
        var failedModels: [String] = []

        for model in models {
            do {
                #if DEBUG
                if imageData != nil {
                    print("[Gemini image] Trying model: \(model), imgBytes: \(imageData!.count)")
                }
                #endif
                return try await sendFastOnce(model: model, apiKey: apiKey, body: body,
                                              requestTimeout: timeout, trace: trace)
            } catch let missing as ModelNotFound {
                failedModels.append("\(model): 404")
                lastModelNotFound = missing
                continue
            } catch let thinking as ThinkingNotSupported {
                #if DEBUG
                if imageData != nil {
                    print("[Gemini image] Model \(model) rejected thinkingConfig, retrying without it")
                }
                #endif
                do {
                    var fallbackBody = body
                    var config = (body["generationConfig"] as? [String: Any]) ?? [:]
                    config.removeValue(forKey: "thinkingConfig")
                    fallbackBody["generationConfig"] = config
                    return try await sendOnce(model: model, apiKey: apiKey, body: fallbackBody,
                                              requestTimeout: timeout, trace: trace)
                } catch {
                    if imageData != nil, Self.isImageParsingFailure(error) {
                        lastImageParsingFailure = error
                    }
                    failedModels.append("\(model): thinkingConfig retry failed")
                    continue
                }
            } catch let httpFailure as GeminiHTTPFailure {
                if imageData != nil, Self.isImageParsingFailure(httpFailure) {
                    lastImageParsingFailure = httpFailure
                    failedModels.append("\(model): image parsing failed")
                    #if DEBUG
                    print("[Gemini image] Parse failed for \(model); continuing to the next model")
                    #endif
                } else {
                    failedModels.append("\(model): \(httpFailure.httpStatus ?? 0)")
                }
                #if DEBUG
                if imageData != nil {
                    print("[Gemini image] Model \(model) failed with HTTP \(httpFailure.httpStatus ?? 0): \(httpFailure.message)")
                }
                #endif
                continue
            } catch let transport as GeminiTransportFailure {
                failedModels.append("\(model): transport(\(transport.underlying.localizedDescription))")
                #if DEBUG
                if imageData != nil {
                    print("[Gemini image] Model \(model) transport failure: \(transport.underlying.localizedDescription)")
                }
                #endif
                continue
            } catch {
                if imageData != nil, Self.isImageParsingFailure(error) {
                    lastImageParsingFailure = error
                    failedModels.append("\(model): image parsing failed")
                    continue
                }
                guard !transientRetryUsed, Self.isTransientNetworkFailure(error) else {
                    failedModels.append("\(model): \(error)")
                    continue
                }
                transientRetryUsed = true
                try await Task.sleep(for: .milliseconds(800))
                do {
                    return try await sendFastOnce(model: model, apiKey: apiKey, body: body,
                                                  requestTimeout: timeout, trace: trace)
                } catch let missing as ModelNotFound {
                    failedModels.append("\(model): 404 (retry)")
                    lastModelNotFound = missing
                    continue
                } catch {
                    if imageData != nil, Self.isImageParsingFailure(error) {
                        lastImageParsingFailure = error
                    }
                    failedModels.append("\(model): retry failed")
                    continue
                }
            }
        }

        #if DEBUG
        if imageData != nil {
            print("[Gemini image] All models failed: \(failedModels.joined(separator: ", "))")
        }
        #endif

        if let lastImageParsingFailure { throw lastImageParsingFailure }
        if let lastModelNotFound { throw lastModelNotFound }
        throw AnalysisError.requestFailed("No configured Gemini model was available. Tried: \(failedModels.joined(separator: ", "))")
    }

    private enum ImageAttemptOutcome {
        case success(MealAnalysisResult, Layer3Attempt)
        case failure(Error, Layer3Attempt)
    }

    private struct ImageAttemptsFailure: LocalizedError, Layer3FailureDetails {
        let modelName: String
        let httpStatus: Int?
        let latencyMilliseconds: Int
        let layer3Attempts: [Layer3Attempt]?
        let message: String

        var errorDescription: String? { message }
    }

    private func performImageFast(
        apiKey: String,
        body: [String: Any],
        models: [String],
        timeout: TimeInterval,
        trace: DiagnosticTrace
    ) async throws -> MealAnalysisResult {
        var attempts: [Layer3Attempt] = []
        var lastFailure: Error?
        var lastParsingFailure: Error?
        var transientRetryUsed = false

        imageModelLoop: for model in models {
            var requestBody = body
            var usedSchemaFallback = false

            while true {
                switch await sendImageAttempt(model: model, apiKey: apiKey, body: requestBody,
                                              requestTimeout: timeout, trace: trace) {
                case .success(var result, let attempt):
                    attempts.append(attempt)
                    result.layer3Attempts = attempts
                    return result
                case .failure(let error, let attempt):
                    attempts.append(attempt)
                    lastFailure = error
                    if Self.isImageParsingFailure(error) { lastParsingFailure = error }

                    if error is ModelNotFound {
                        continue imageModelLoop
                    }
                    if let failure = error as? GeminiHTTPFailure, failure.httpStatus == 400 {
                        guard !usedSchemaFallback else { continue imageModelLoop }
                        var config = (requestBody["generationConfig"] as? [String: Any]) ?? [:]
                        config.removeValue(forKey: "responseSchema")
                        config.removeValue(forKey: "responseMimeType")
                        requestBody["generationConfig"] = config
                        usedSchemaFallback = true
                        continue
                    }
                    if Self.isTransientNetworkFailure(error), !transientRetryUsed {
                        transientRetryUsed = true
                        try await Task.sleep(for: .milliseconds(800))
                        continue
                    }
                    continue imageModelLoop
                }
            }
        }

        let failure = lastParsingFailure ?? lastFailure
            ?? AnalysisError.requestFailed("No configured Gemini model was available.")
        let details = failure as? Layer3FailureDetails
        let lastAttempt = attempts.last
        throw ImageAttemptsFailure(
            modelName: details?.modelName ?? lastAttempt?.model ?? models.last ?? "unknown",
            httpStatus: details?.httpStatus ?? lastAttempt?.httpStatus,
            latencyMilliseconds: details?.latencyMilliseconds ?? lastAttempt?.ms ?? 0,
            layer3Attempts: attempts,
            message: failure.localizedDescription
        )
    }

    private func sendImageAttempt(
        model: String,
        apiKey: String,
        body: [String: Any],
        requestTimeout: TimeInterval,
        trace: DiagnosticTrace
    ) async -> ImageAttemptOutcome {
        let startedAt = Date()
        do {
            let result = try await sendOnce(model: model, apiKey: apiKey, body: body,
                                            requestTimeout: requestTimeout, trace: trace)
            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            return .success(result, Layer3Attempt(
                model: result.modelName ?? model,
                httpStatus: result.modelHTTPStatus,
                ms: result.modelLatencyMilliseconds ?? elapsed,
                err: nil
            ))
        } catch {
            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            let details = error as? Layer3FailureDetails
            let errorText: String
            if let failure = error as? GeminiHTTPFailure {
                errorText = failure.rawBody
            } else if let failure = error as? ModelNotFound {
                errorText = failure.rawBody
            } else if let failure = error as? TransientFailure {
                errorText = failure.message
            } else if let failure = error as? GeminiTransportFailure {
                errorText = failure.underlying.localizedDescription
            } else {
                errorText = error.localizedDescription
            }
            return .failure(error, Layer3Attempt(
                model: details?.modelName ?? model,
                httpStatus: details?.httpStatus,
                ms: details?.latencyMilliseconds ?? elapsed,
                err: String(errorText.prefix(160))
            ))
        }
    }

    private func sendFastOnce(
        model: String,
        apiKey: String,
        body: [String: Any],
        requestTimeout: TimeInterval,
        trace: DiagnosticTrace
    ) async throws -> MealAnalysisResult {
        return try await sendOnce(model: model, apiKey: apiKey, body: body,
                                  requestTimeout: requestTimeout, trace: trace)
    }

    private static func isImageParsingFailure(_ error: Error) -> Bool {
        let message: String
        if let failure = error as? GeminiHTTPFailure {
            message = failure.message
        } else if let failure = error as? AnalysisError,
                  case .requestFailed(let requestMessage) = failure {
            message = requestMessage
        } else {
            return false
        }
        let lowered = message.lowercased()
        return lowered.contains("unreadable") || lowered.contains("unclear")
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
                // Bound the answer size: the JSON payload is small, and a
                // hard cap stops a rambling tail from stretching latency.
                "maxOutputTokens": 200,
                "responseMimeType": "application/json",
                "responseSchema": Self.responseSchema
            ]
        ]

        var lastTransient: TransientFailure?
        var lastError: Error?

        // Busy-hour strategy: when the pool recently reported overload,
        // the models are raced more patiently — more rounds, longer
        // waits between them, so a peak-time overload window can pass.
        let busy = Self.isBusyHour()
        let waits = busy ? Self.busyRoundWaits : Self.roundWaits
        let startedAt = Date()

        var activeModels = Set(Self.models)

        for round in 0...waits.count {
            guard !activeModels.isEmpty else { break }
            // Hard budget: the user never waits beyond ~75 s. When the
            // budget is gone, we stop racing and report honestly.
            if round > 0, Date().timeIntervalSince(startedAt) > Self.analysisBudget {
                break
            }
            do {
                // Race every active model concurrently: the first
                // successful estimate wins, the losers are cancelled.
                // Their load pools drift apart during busy hours, so
                // this picks the fastest free model instead of letting
                // every attempt queue behind one overloaded endpoint.
                let result = try await raceOnce(
                    models: Array(activeModels),
                    apiKey: apiKey,
                    body: body
                )
                // A clean answer means the busy window is over — decay
                // the signal so normal pacing resumes instead of the
                // whole session staying in busy mode for ten minutes.
                Self.recordSuccess()
                return result
            } catch let race as RaceFailure {
                // Models the API no longer knows are dropped from the pool.
                activeModels.subtract(race.unavailableModels)
                // Models whose free quota is exhausted (429 "quota
                // exhausted") just 429 again instantly: racing them
                // again wastes the whole budget for nothing.
                activeModels.subtract(race.quotaDeadModels)
                // A blocked or invalid input is nobody's overload — fail now.
                if let permanent = race.failures.first(where: Self.isImmediateFailure) {
                    throw permanent
                }
                lastTransient = race.failures.compactMap { $0 as? TransientFailure }.first
                lastError = race.failures.first
                // A stale hard-coded pool (models retired since release)
                // can degrade or empty the race. Ask the API which models
                // exist right now and race those instead of giving up.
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
                    // This round hit a busy pool: mark it so the next
                    // request (even minutes later) races patiently too.
                    Self.recordBusySignal()
                    let remaining = Self.analysisBudget - Date().timeIntervalSince(startedAt)
                    let wait = waits[round]
                    if remaining > wait + 2 {
                        try? await Task.sleep(for: .seconds(wait))
                    } else {
                        break // no time left for a meaningful next race
                    }
                }
            }
        }

        if let lastTransient {
            throw AnalysisError.requestFailed(Self.friendlyMessage(for: lastTransient.message))
        }
        throw lastError ?? AnalysisError.requestFailed("The analyzer is unavailable right now.")
    }

    /// Races every active model concurrently and returns the first
    /// successful estimate. A model that hangs cannot stall the race:
    /// its per-request timeout simply ends its own branch.
    private func raceOnce(
        models: [String],
        apiKey: String,
        body: [String: Any]
    ) async throws -> MealAnalysisResult {
        try await withThrowingTaskGroup(of: RaceTaskResult.self) { group in
            for model in models {
                group.addTask {
                    do {
                        let result = try await self.attempt(
                            model: model,
                            apiKey: apiKey,
                            body: body
                        )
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
                    if Self.isModelUnavailableError(error) {
                        unavailable.insert(model)
                    }
                    if Self.isQuotaError(error) {
                        quotaDead.insert(model)
                    }
                }
            }

            throw RaceFailure(
                failures: failures,
                unavailableModels: unavailable,
                quotaDeadModels: quotaDead
            )
        }
    }

    /// Waits between racing rounds. In normal conditions the race is
    /// quick; during a busy hour the rounds wait longer so the overload
    /// window can pass before the next race starts.
    private static let roundWaits: [TimeInterval] = [1.0, 2.5]
    private static let busyRoundWaits: [TimeInterval] = [2.0, 4.0, 7.0]

    /// Hard ceiling on one analysis in seconds. Races, retries and
    /// waits all stop when the budget is gone — the user gets an
    /// honest failure instead of an endless spinner.
    private static let analysisBudget: TimeInterval = 75

    private static let quotaExhaustedMessage =
        "The analyzer's free limit is used up for now. Try again a little later — you can also add the meal manually for now."

    private static let stateLock = NSLock()
    private nonisolated(unsafe) static var lastBusySignal: Date?

    private static func recordBusySignal() {
        stateLock.lock()
        lastBusySignal = Date()
        stateLock.unlock()
    }

    /// Busy hour = the pool reported overload within the last 10 minutes.
    private static func isBusyHour() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard let last = lastBusySignal else { return false }
        return Date().timeIntervalSince(last) < 600
    }

    /// Public read for honest waiting copy (spinner captions, stage lines).
    static var isBusyHourActive: Bool { isBusyHour() }

    private static func recordSuccess() {
        stateLock.lock()
        lastBusySignal = nil
        stateLock.unlock()
    }

    private func attempt(
        model: String,
        apiKey: String,
        body: [String: Any]
    ) async throws -> MealAnalysisResult {
        do {
            return try await sendOnce(model: model, apiKey: apiKey, body: body)
        } catch is ThinkingNotSupported {
            // A model version that predates thinkingConfig would reject
            // the field instead of answering — retry the exact same
            // request without it rather than dropping the model.
            var config = (body["generationConfig"] as? [String: Any]) ?? [:]
            config.removeValue(forKey: "thinkingConfig")
            var fallback = body
            fallback["generationConfig"] = config
            return try await sendOnce(model: model, apiKey: apiKey, body: fallback)
        }
    }

    private static func hasInlineImage(in body: [String: Any]) -> Bool {
        guard let contents = body["contents"] as? [[String: Any]] else { return false }
        return contents.contains { content in
            guard let parts = content["parts"] as? [[String: Any]] else { return false }
            return parts.contains { $0["inlineData"] != nil }
        }
    }

    private func sendOnce(
        model: String,
        apiKey: String,
        body: [String: Any],
        requestTimeout: TimeInterval = 4,
        trace: DiagnosticTrace = .none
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
        request.timeoutInterval = requestTimeout

        let startedAt = Date()
        let data: Data
        let response: URLResponse
        let activeSession = Self.hasInlineImage(in: body)
            ? imageSession
            : (requestTimeout > 4 ? refinementSession : session)
        do {
            (data, response) = try await activeSession.data(for: request)
        } catch {
            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            Self.logLayer3Invocation(model: model, status: "none", milliseconds: elapsed)
            if Self.claimDiagnostic(trace) {
                #if DEBUG
                print("[Gemini diagnostic][\(trace.rawValue)] model=\(model) HTTP_STATUS=<none> ERROR_BODY=<no HTTP response>; transport=\(error)")
                #endif
            }
            throw GeminiTransportFailure(modelName: model, httpStatus: nil,
                                          latencyMilliseconds: elapsed, underlying: error)
        }

        let rawBody = String(data: data, encoding: .utf8) ?? "<non-UTF8 body: \(data.base64EncodedString())>"
        guard let http = response as? HTTPURLResponse else {
            let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
            Self.logLayer3Invocation(model: model, status: "none", milliseconds: elapsed)
            if Self.claimDiagnostic(trace) {
                #if DEBUG
                print("[Gemini diagnostic][\(trace.rawValue)] model=\(model) HTTP_STATUS=<non-HTTP response> ERROR_BODY=\(rawBody)")
                #endif
            }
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
        if Self.claimDiagnostic(trace) {
            #if DEBUG
            let bodyLabel = (200...299).contains(http.statusCode) ? "responseBody" : "errorBody"
            print("[Gemini diagnostic][\(trace.rawValue)] model=\(model) HTTP_STATUS=\(http.statusCode) \(bodyLabel)=\(rawBody)")
            #endif
        }
        if (200...299).contains(http.statusCode) {
            do {
                var result = try Self.result(from: data)
                result.modelName = model
                result.modelHTTPStatus = http.statusCode
                result.modelLatencyMilliseconds = elapsed
                return result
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
        let responseFormatRejected = loweredBody.contains("responseschema")
            || loweredBody.contains("responsemimetype")
        if http.statusCode == 404 || loweredBody.contains("model_not_found")
            || (http.statusCode == 400 && Self.isModelUnavailable(message) && !responseFormatRejected) {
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

    /// Raised when a model version does not accept thinkingConfig; the
    /// caller retries the same request without the field.
    private struct ThinkingNotSupported: Error {}

    private static func isThinkingConfigRejection(_ body: String) -> Bool {
        let mentionsThinking = body.contains("thinkingconfig") || body.contains("thinking budget")
        let rejectsField = [
            "not supported", "unsupported", "unknown name", "unknown field",
            "unrecognized", "cannot find field", "not allowed", "invalid argument"
        ].contains(where: { body.contains($0) })
        return mentionsThinking && rejectsField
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

    /// True when the key itself was rejected (HTTP 400/403 "API key not
    /// valid" / API_KEY_INVALID). No amount of racing helps: report it
    /// honestly and immediately instead of burning the budget and
    /// mislabeling it as "busy".
    private static func isInvalidKeyError(_ error: Error) -> Bool {
        guard case let AnalysisError.requestFailed(message) = error else { return false }
        let lowered = message.lowercased()
        return lowered.contains("api key not valid")
            || lowered.contains("api_key_invalid")
            || lowered.contains("api key expired")
            || lowered.contains("api key was revoked")
            || lowered.contains("api key not authorized")
    }

    private static func isImmediateFailure(_ error: Error) -> Bool {
        isPermanentInputIssue(error) || isInvalidKeyError(error)
    }

    // MARK: - Model discovery

    private static let discoveryLock = NSLock()
    private nonisolated(unsafe) static var cachedModels: [String]?
    private nonisolated(unsafe) static var discoveryFailedThisSession = false

    static var invalidKeyMessage =
        "The analyzer's API key was rejected. Check that the key in the analyzer settings is correct and active."

    /// Asks the live API which models exist right now. This both proves
    /// the key works and replaces any stale hard-coded model IDs with
    /// models the account can actually use (fast flash models that take
    /// text and images). Cached for the session.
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
                print("[GeminiAI] Discovery rejected (\(http.statusCode)): key or request refused by the API.")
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
                .filter { name in
                    name.contains("flash")
                        && !blocked.contains { name.lowercased().contains($0) }
                }
            // Deterministic order: the known-good fast models first.
            let preferred = ["gemini-2.5-flash", "gemini-2.5-flash-lite", "gemini-flash-latest"]
            let ordered = preferred.filter { usable.contains($0) }
                + usable.filter { !preferred.contains($0) }
            guard !ordered.isEmpty else {
                print("[GeminiAI] Discovery found no usable flash models.")
                discoveryFailedThisSession = true
                return nil
            }
            discoveryLock.withLock {
                cachedModels = ordered
            }
            print("[GeminiAI] Live model pool: \(ordered.joined(separator: ", "))")
            return ordered
        } catch {
            print("[GeminiAI] Discovery failed: \(error.localizedDescription)")
            discoveryFailedThisSession = true
            return nil
        }
    }

    /// True when the model reported its free quota as exhausted (HTTP
    /// 429 "quota exceeded" / "resource exhausted"). Retrying it within
    /// the analysis budget cannot succeed, so such models are skipped.
    private static func isQuotaError(_ error: Error) -> Bool {
        guard let failure = error as? TransientFailure else { return false }
        let lowered = failure.message.lowercased()
        return lowered.contains("exhausted")
            || lowered.contains("quota")
            || lowered.contains("exceeded your current quota")
    }

    /// One branch of a model race, reported back to the group.
    private enum RaceTaskResult {
        case completed(String, MealAnalysisResult)
        case failed(String, Error)
    }

    /// Every model in a race round failed (or the round's models were
    /// all retired): the caller decides whether to race again.
    private struct RaceFailure: Error {
        var failures: [Error]
        var unavailableModels: Set<String>
        var quotaDeadModels: Set<String> = []
    }

    /// A failure worth one retry when its status is a timeout or server error.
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

    /// A safety block on the user's input is never an overload issue:
    /// racing again would not help, so it fails immediately.
    private static func isPermanentInputIssue(_ error: Error) -> Bool {
        guard case let AnalysisError.requestFailed(message) = error else { return false }
        return message.lowercased().contains("could not be analyzed")
    }

    // MARK: - Prompt

    private static let basePrompt = """
    You are Rafe's nutrition estimator. Input: free-text meal (Arabic/English) or a
    food photo. Output ONLY JSON per schema. Estimate home/restaurant portions as
    implied by the words. items: components with n=name, s=integer share of total
    kcal, summing to 100. note: <=12 words, warm, never judgmental. conf: 0..1.
    """

    // MARK: - Compact response schema

    private static let responseSchema: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "name": ["type": "STRING"],
            "kcal": ["type": "NUMBER"],
            "p": ["type": "NUMBER"],
            "c": ["type": "NUMBER"],
            "f": ["type": "NUMBER"],
            "conf": ["type": "NUMBER"],
            "note": ["type": "STRING"],
            "items": [
                "type": "ARRAY",
                "items": [
                    "type": "OBJECT",
                    "properties": [
                        "n": ["type": "STRING"],
                        "s": ["type": "INTEGER"]
                    ],
                    "required": ["n", "s"]
                ]
            ]
        ],
        "required": ["name", "kcal", "p", "c", "f", "conf", "items"]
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
        guard let payloadJSON = text.flatMap({ Self.payloadJSON(from: $0) }),
              let payload = try? JSONSerialization.jsonObject(with: payloadJSON) as? [String: Any],
              let rawItems = payload["items"] as? [[String: Any]] else {
            throw AnalysisError.requestFailed("The analyzer returned something unreadable. Try again.")
        }
        let shares: [(n: String, s: Int)] = rawItems.compactMap { raw in
            guard let name = raw["n"] as? String, !name.isEmpty else { return nil }
            return (n: name, s: Int(number(raw["s"]).rounded()))
        }
        guard !shares.isEmpty else {
            throw AnalysisError.requestFailed("The analyzer returned an unclear estimate. Try rephrasing the meal.")
        }

        let expanded = AnalysisPipeline.expand(
            items: shares,
            totals: (kcal: number(payload["kcal"]), p: number(payload["p"]),
                     c: number(payload["c"]), f: number(payload["f"]))
        )
        return MealAnalysisResult(
            title: (payload["name"] as? String) ?? "A meal",
            calories: expanded.reduce(0) { $0 + $1.calories },
            proteinGrams: expanded.reduce(0) { $0 + $1.proteinGrams },
            carbohydrateGrams: expanded.reduce(0) { $0 + $1.carbohydrateGrams },
            fatGrams: expanded.reduce(0) { $0 + $1.fatGrams },
            summary: (payload["note"] as? String) ?? "Estimated gently — review and adjust what feels right.",
            status: .analyzed,
            items: expanded,
            confidence: number(payload["conf"], fallback: 0.6),
            isModelGenerated: true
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
            return AnalysisPipeline(modelService: GeminiAIService())
        }
        return AnalysisPipeline(modelService: MockAIService())
    }
}
