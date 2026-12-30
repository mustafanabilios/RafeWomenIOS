import Foundation
import CryptoKit
import ImageIO
import UIKit
import SwiftUI
import os

struct AnalysisRefinement: Sendable {
    let id: UUID
    let analysis: MealAnalysisResult
}

struct AnalysisOptions: Sendable, Equatable {
    /// False means this call never reserves or spends a free weekly analysis.
    var countsTowardWeeklyLimit: Bool = true
    /// False makes model failures throw instead of returning an offline estimate.
    var returnsOfflineFallback: Bool = true
    /// True skips the stored-answer cache and the pantry shortcut and asks the model
    /// again (Talk to log "Re-analyze"). The new answer still refreshes the cache.
    var skipsCacheAndPantry: Bool = false

    static let standard = AnalysisOptions()
    /// "Try again" under a rough guess: a real answer or none.
    static let askAgain = AnalysisOptions(returnsOfflineFallback: false)
    /// Talk has its own gate and spends it once on save.
    static let talkToLog = AnalysisOptions(countsTowardWeeklyLimit: false, returnsOfflineFallback: false)
    /// Re-analyze: never answer from the cache or the pantry, always ask the model.
    static let talkToLogFresh = AnalysisOptions(
        countsTowardWeeklyLimit: false,
        returnsOfflineFallback: false,
        skipsCacheAndPantry: true
    )
}

final class AnalysisRefinementStore: @unchecked Sendable {
    static let shared = AnalysisRefinementStore()

    private struct Pending {
        let update: AnalysisRefinement
        let createdAt: Date
    }

    private let lock = NSLock()
    private var pending: [UUID: Pending] = [:]
    private var inFlight: Set<UUID> = []

    func begin(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !inFlight.contains(id) else { return false }
        inFlight.insert(id)
        return true
    }

    func finish(_ id: UUID) {
        lock.lock()
        inFlight.remove(id)
        lock.unlock()
    }

    func publish(_ update: AnalysisRefinement) {
        lock.lock()
        inFlight.remove(update.id)
        pending[update.id] = Pending(update: update, createdAt: .now)
        if pending.count > 32 {
            let oldest = pending.sorted { $0.value.createdAt < $1.value.createdAt }
                .prefix(pending.count - 32).map { $0.key }
            oldest.forEach { pending.removeValue(forKey: $0) }
        }
        lock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .rafeAnalysisRefined, object: update)
        }
    }

    func take(_ id: UUID) -> AnalysisRefinement? {
        lock.lock()
        defer { lock.unlock() }
        return pending.removeValue(forKey: id)?.update
    }
}

extension Notification.Name {
    static let rafeAnalysisRefined = Notification.Name("rafeAnalysisRefined")
}

enum MealImageNormalizer {
    /// Enough to read a plate (the weighed plates were 640 wide), and a third of
    /// the upload of 1024: on a slow line that is the wait she feels.
    static let maximumDimension: CGFloat = 768
    private static let stageOneMaximumBytes = 300_000
    private static let stageTwoMaximumBytes = 250_000
    private static let stageThreeMaximumBytes = 200_000

    /// A photo at the size it is needed, upright, without unpacking all twelve
    /// megapixels first.
    static func reduced(_ data: Data, longestSide: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(
            data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary
        ) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    static func normalize(_ data: Data) -> Data? {
        guard let image = reduced(data, longestSide: maximumDimension) ?? UIImage(data: data) else { return nil }
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let longestSide = max(pixelWidth, pixelHeight)
        guard longestSide.isFinite, longestSide > 0 else { return nil }

        let scale = min(1, maximumDimension / longestSide)
        let targetSize = CGSize(
            width: max(1, floor(pixelWidth * scale)),
            height: max(1, floor(pixelHeight * scale))
        )
        let normalized = render(image, size: targetSize)

        if let jpeg = normalized.jpegData(compressionQuality: 0.80),
           jpeg.count <= stageOneMaximumBytes {
            return jpeg
        }
        if let jpeg = normalized.jpegData(compressionQuality: 0.55),
           jpeg.count <= stageTwoMaximumBytes {
            return jpeg
        }

        var compactImage = normalized
        while true {
            guard let jpeg = compactImage.jpegData(compressionQuality: 0.35) else { return nil }
            if jpeg.count <= stageThreeMaximumBytes { return jpeg }

            let smallerSize = CGSize(
                width: max(1, floor(compactImage.size.width * 0.85)),
                height: max(1, floor(compactImage.size.height * 0.85))
            )
            if smallerSize == compactImage.size {
                return compactImage.jpegData(compressionQuality: 0.01)
            }
            compactImage = render(compactImage, size: smallerSize)
        }
    }

    private static func render(_ image: UIImage, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// No estimate this time. Says so in her words and keeps the reason for us.
struct AnalysisUnavailable: LocalizedError {
    enum Reason: String, Sendable {
        /// No connection at all.
        case offline
        /// Asked, but no answer in time.
        case slow
        /// Google is overloaded or our share is used up.
        case busy
        /// The key or the request was turned down: asking again won't help.
        case refused
        /// An answer came that could not be read.
        case unreadable
    }

    let reason: Reason
    var httpStatus: Int?

    var errorDescription: String? {
        switch reason {
        case .offline:
            "You're offline right now. Nothing is lost: try again when you're connected, or enter it yourself."
        case .slow, .busy, .refused, .unreadable:
            "Rafe couldn't get an estimate just now. Nothing is lost: try again, or enter it yourself."
        }
    }

    /// The most telling reason among everything that went wrong.
    init(_ error: any Error) {
        if let already = error as? AnalysisUnavailable {
            self = already
            return
        }
        let race = error as? HedgedRaceFailure
        let errors = race?.errors ?? [error]
        let statuses = errors.compactMap { ($0 as? Layer3FailureDetails)?.httpStatus }
        let network = errors.compactMap { failure -> URLError? in
            (failure as? GeminiAIService.GeminiTransportFailure)?.underlying as? URLError ?? failure as? URLError
        }
        let unplugged: Set<URLError.Code> = [
            .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .cannotFindHost, .dnsLookupFailed
        ]
        httpStatus = statuses.first
        if network.contains(where: { unplugged.contains($0.code) }) {
            reason = .offline
        } else if statuses.contains(where: { $0 == 429 || $0 >= 500 }) {
            reason = .busy
        } else if statuses.contains(where: { [400, 401, 403, 404].contains($0) }) {
            reason = .refused
        } else if statuses.contains(200) {
            reason = .unreadable
        } else {
            reason = error is GeminiAIService.AnalysisError ? .refused : .slow
        }
    }
}

private struct MealImageNormalizationFailure: LocalizedError {
    var errorDescription: String? { "That photo couldn't be prepared. Try another image." }
}

enum MealCache {
    static let defaultsKey = "rafe.analysis.cache-v2"
    static let capacity = 400
    private static let legacyDefaultsKey = "rafe.analysis.cache"
    private static let purgeLegacyEntries: Void = {
        UserDefaults.standard.removeObject(forKey: legacyDefaultsKey)
    }()

    private struct Entry: Codable {
        var analysis: MealAnalysisResult
        var lastAccess: Date
    }

    private static let lock = NSLock()
    private static var entries: [String: Entry] = {
        _ = purgeLegacyEntries
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else {
            return [:]
        }
        var valid: [String: Entry] = [:]
        for (key, entry) in decoded where entry.analysis.isModelGenerated == true
            && (entry.analysis.confidence ?? 0) >= 0.5 {
            valid[key] = entry
        }
        if valid.count != decoded.count,
           let cleanData = try? JSONEncoder().encode(valid) {
            UserDefaults.standard.set(cleanData, forKey: defaultsKey)
        }
        return valid
    }()

    static func value(for key: String) -> MealAnalysisResult? {
        lock.lock()
        defer { lock.unlock() }
        guard var entry = entries[key] else { return nil }
        entry.lastAccess = .now
        entries[key] = entry
        persistLocked()
        return entry.analysis
    }

    static func store(_ analysis: MealAnalysisResult, for key: String) {
        guard !key.isEmpty,
              analysis.isModelGenerated == true,
              (analysis.confidence ?? 0) >= 0.5 else { return }
        lock.lock()
        defer { lock.unlock() }
        entries[key] = Entry(analysis: analysis, lastAccess: .now)
        if entries.count > capacity {
            let removeCount = entries.count - capacity
            for keyToRemove in entries.sorted(by: { $0.value.lastAccess < $1.value.lastAccess })
                .prefix(removeCount).map(\.key) {
                entries.removeValue(forKey: keyToRemove)
            }
        }
        persistLocked()
    }

    private static func persistLocked() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}

final class AnalysisPipeline: AIService, @unchecked Sendable {
    private final class ServiceBox: @unchecked Sendable {
        let service: AIService
        init(_ service: AIService) { self.service = service }
    }

    private struct Layer3Route: Encodable {
        let model: String
        let httpStatus: Int?
        let ms: Int
    }

    private struct LocalMatchRoute: Encodable {
        let name: String
        let score: Double
    }

    private struct RoutingTrace: Encodable {
        let cacheKeyPrefix8: String
        var cacheHit = false
        var localMatch: LocalMatchRoute?
        var layer3: Layer3Route?
        var layer3Attempts: [Layer3Attempt]?
        var finalSource = "pending"
        var imgBytes: Int?
        var imgModel: String?
        var thinkingOff: Bool?
        var escalated: Bool?
        #if DEBUG
        var weeklyCounted: Bool?
        #endif
        let timestamp: Date

        var prettyJSON: String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            guard let data = try? encoder.encode(self), let string = String(data: data, encoding: .utf8) else {
                return "{}"
            }
            return string
        }
    }

    private static let routingTraceDefaultsKey = "rafe.debug.lastTrace"

    static func lastRoutingTraceJSON() -> String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: routingTraceDefaultsKey)
        #else
        return nil
        #endif
    }

    fileprivate enum Input: Sendable {
        case text(String)
        case image(Data)

        var textValue: String? {
            if case .text(let value) = self { return value }
            return nil
        }
    }

    private let model: ServiceBox
    private static let logger = Logger(subsystem: "com.mustafanabil.rafe", category: "analysis")
    private static let roughNote = "Counted from Rafe's own short food list, so check it before you save."

    init(modelService: AIService) {
        model = ServiceBox(modelService)
    }

    var isBusyHour: Bool { model.service.isBusyHour }

    func prepareForAnalysis() {
        model.service.prepareForAnalysis()
    }

    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
        try await analyzeMealText(text, options: .standard)
    }

    func analyzeMealText(_ text: String, options: AnalysisOptions) async throws -> MealAnalysisResult {
        // "200 جم", "200 غرام" and "200 g" are the same meal: spell every amount one
        // way first, so the cache, the pantry match and the model all see one text.
        let canonical = FoodUnitNormalizer.normalize(text)
        let normalized = RootNorm.key(canonical)
        let key = normalized.count >= 3 ? Self.textCacheKey(normalized) : nil
        return try await analyze(.text(canonical), key: key, options: options)
    }

    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        try await analyzeMealImage(imageData, onFoods: { _ in })
    }

    func analyzeMealImage(_ imageData: Data, onFoods: @escaping FoodsSoFar) async throws -> MealAnalysisResult {
        guard let normalized = MealImageNormalizer.normalize(imageData) else {
            throw MealImageNormalizationFailure()
        }
        let digest = SHA256.hash(data: normalized).map { String(format: "%02x", $0) }.joined()
        return try await analyze(.image(normalized), key: "img:" + digest, options: .standard, onFoods: onFoods)
    }

    private static func textCacheKey(_ normalizedText: String) -> String {
        SHA256.hash(data: Data(normalizedText.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func analyze(
        _ input: Input, key: String?, options: AnalysisOptions, onFoods: @escaping FoodsSoFar = { _ in }
    ) async throws -> MealAnalysisResult {
        let totalStart = Date()
        var route = RoutingTrace(
            cacheKeyPrefix8: key.map { String($0.prefix(8)) } ?? "skipped-short",
            timestamp: .now
        )
        #if DEBUG
        route.weeklyCounted = options.countsTowardWeeklyLimit
        #endif
        if case .image(let imageData) = input {
            route.imgBytes = imageData.count
            route.thinkingOff = true
            route.escalated = false
        }
        defer { Self.logRouting(route) }

        if !AIConsent.granted {
            let localStart = Date()
            if case .text(let text) = input,
               let local = LocalPantryDB.match(text, minimumCoverage: 1.0, confidence: 0.8,
                                               note: "Estimated from familiar pantry foods — review portions and adjust what feels right.",
                                               allowsFuzzy: false) {
                route.localMatch = LocalMatchRoute(name: local.name, score: local.score)
                route.finalSource = "local"
                let result = Self.reconcile(local.analysis)
                Self.log(cache: 0, local: Date().timeIntervalSince(localStart), net: 0,
                         total: Date().timeIntervalSince(totalStart))
                return result
            }
            let fallback = Self.localOnlyFallback(for: input)
            route.finalSource = "fallback"
            Self.log(cache: 0, local: Date().timeIntervalSince(localStart), net: 0,
                     total: Date().timeIntervalSince(totalStart))
            return fallback
        }

        let cacheStart = Date()
        if !options.skipsCacheAndPantry, let key, let cached = MealCache.value(for: key) {
            route.cacheHit = true
            route.finalSource = "cache"
            route.imgModel = cached.modelName
            var answer = cached
            // Kept from before each food had its own amount: she gets it at once,
            // and the better answer follows on the review page.
            if answer.refinementID == nil, options == .standard, input.textValue != nil,
               answer.items.allSatisfy({ $0.portionDescription == nil }) {
                answer.refinementID = UUID()
            }
            if let requestID = answer.refinementID {
                scheduleRefinement(input, key: key, id: requestID)
            }
            Self.log(cache: Date().timeIntervalSince(cacheStart), local: 0, net: 0,
                     total: Date().timeIntervalSince(totalStart))
            Self.report(input, route: "cache", since: totalStart, items: answer.items.count)
            return answer
        }
        let cacheTime = Date().timeIntervalSince(cacheStart)

        let localStart = Date()
        if !options.skipsCacheAndPantry, case .text(let text) = input,
           let local = LocalPantryDB.match(text, minimumCoverage: 1.0, confidence: 0.8,
                                           note: "Estimated from familiar pantry foods — review portions and adjust what feels right.",
                                           allowsFuzzy: false) {
            route.localMatch = LocalMatchRoute(name: local.name, score: local.score)
            route.finalSource = "local"
            let result = Self.reconcile(local.analysis)
            Self.log(cache: cacheTime, local: Date().timeIntervalSince(localStart), net: 0,
                     total: Date().timeIntervalSince(totalStart))
            Self.report(input, route: "local", since: totalStart, items: result.items.count)
            return result
        }
        let localTime = Date().timeIntervalSince(localStart)

        let netStart = Date()
        let fallbackModel = Self.firstModel(service: model.service)
        await Gatekeeper.shared.refresh()
        let isPro = await MainActor.run { Gatekeeper.shared.premium || PatronStore.shared.isPro }
        guard AIConsent.granted else {
            let fallback = Self.localOnlyFallback(for: input)
            route.finalSource = "fallback"
            Self.log(cache: cacheTime, local: localTime, net: 0,
                     total: Date().timeIntervalSince(totalStart))
            return fallback
        }
        let modelReservation = options.countsTowardWeeklyLimit
            ? try WeeklyModelAnalysisLimit.shared.reserve(isPro: isPro)
            : nil
        do {
            let raw = try await Self.request(input, using: model.service, onFoods: onFoods)
            var result = Self.reconcile(raw)
            let modelRoute = Layer3Route(
                model: result.modelName ?? fallbackModel,
                httpStatus: result.modelHTTPStatus,
                ms: result.modelLatencyMilliseconds ?? Int(Date().timeIntervalSince(netStart) * 1000)
            )
            route.layer3 = modelRoute
            route.layer3Attempts = GeminiAIService.drainAttemptLog().map {
                Layer3Attempt(model: $0.model, httpStatus: $0.httpStatus, ms: $0.ms, err: $0.err)
            }
            route.finalSource = "model"
            if let modelReservation {
                WeeklyModelAnalysisLimit.shared.finish(modelReservation, succeeded: true)
            }
            if case .image(let imageData) = input {
                route.imgBytes = imageData.count
                route.imgModel = result.modelName ?? fallbackModel
                route.thinkingOff = true
                if model.service is GeminiAIService, let confidence = result.confidence, confidence < 0.5 {
                    let requestID = UUID()
                    result.refinementID = requestID
                    route.escalated = true
                    if let key { scheduleRefinement(input, key: key, id: requestID) }
                }
            }
            Self.logLayer3Invocation(modelRoute)
            if let key { MealCache.store(result, for: key) }
            Self.log(cache: cacheTime, local: localTime, net: Date().timeIntervalSince(netStart),
                     total: Date().timeIntervalSince(totalStart))
            Self.report(input, route: "model", since: totalStart, items: result.items.count,
                        model: result.modelName)
            return result
        } catch {
            if let modelReservation {
                WeeklyModelAnalysisLimit.shared.finish(modelReservation, succeeded: false)
            }
            let elapsed = Int(Date().timeIntervalSince(netStart) * 1000)
            if let details = error as? Layer3FailureDetails {
                let modelRoute = Layer3Route(
                    model: details.modelName,
                    httpStatus: details.httpStatus,
                    ms: details.latencyMilliseconds
                )
                route.layer3 = modelRoute
                route.layer3Attempts = GeminiAIService.drainAttemptLog().map {
                    Layer3Attempt(model: $0.model, httpStatus: $0.httpStatus, ms: $0.ms, err: $0.err)
                }
                Self.logLayer3Invocation(modelRoute)
            } else {
                let modelRoute = Layer3Route(model: fallbackModel, httpStatus: nil, ms: elapsed)
                route.layer3 = modelRoute
                route.layer3Attempts = GeminiAIService.drainAttemptLog().map {
                    Layer3Attempt(model: $0.model, httpStatus: $0.httpStatus, ms: $0.ms, err: $0.err)
                }
                Self.logLayer3Invocation(modelRoute)
            }

            // She closed the page or stopped it. That is not a failure.
            if error is CancellationError || Task.isCancelled { throw error }
            if error is NoFoodFound {
                route.finalSource = "no_food"
                Self.report(input, route: "no_food", since: totalStart, items: 0)
                throw NoFoodFound(isPhoto: input.textValue == nil)
            }
            let unavailable = AnalysisUnavailable(error)

            if case .image(let imageData) = input {
                route.imgBytes = imageData.count
                route.imgModel = (error as? Layer3FailureDetails)?.modelName ?? fallbackModel
                route.thinkingOff = true
                route.escalated = model.service is GeminiAIService
            }
            // Rafe's own food list can still give a rough guess, but only when it knows
            // at least half of her words. Never a number out of thin air, and never for
            // a photo: she is told, and can try again.
            guard options.returnsOfflineFallback,
                  let text = input.textValue,
                  let match = LocalPantryDB.match(text, minimumCoverage: 0.5, confidence: 0.4,
                                                  note: Self.roughNote) else {
                route.finalSource = "error"
                Self.log(cache: cacheTime, local: localTime, net: Date().timeIntervalSince(netStart),
                         total: Date().timeIntervalSince(totalStart))
                Self.report(input, route: "failed", since: totalStart, items: 0, failure: unavailable)
                throw unavailable
            }
            let requestID = UUID()
            var rough = Self.reconcile(match.analysis)
            rough.confidence = 0.4
            rough.summary = Self.roughNote
            rough.isModelGenerated = false
            rough.isRoughGuess = true
            rough.refinementID = requestID
            route.finalSource = "fallback"
            if unavailable.reason != .refused, let key {
                scheduleRefinement(input, key: key, id: requestID, waits: [2, 8, 20])
            }
            Self.log(cache: cacheTime, local: localTime, net: Date().timeIntervalSince(netStart),
                     total: Date().timeIntervalSince(totalStart))
            Self.report(input, route: "rough", since: totalStart, items: rough.items.count, failure: unavailable)
            return rough
        }
    }

    /// How an estimate came about, so a dead key or a slow line shows the same
    /// day. Never a word of what she ate.
    private static func report(
        _ input: Input, route: String, since start: Date, items: Int,
        model: String? = nil, failure: AnalysisUnavailable? = nil
    ) {
        var properties: [String: Any] = [
            "input": input.textValue == nil ? "photo" : "text",
            "route": route,
            "ms": Int(Date().timeIntervalSince(start) * 1000),
            "foods": items,
        ]
        if let model { properties["model"] = model }
        if let failure {
            properties["reason"] = failure.reason.rawValue
            if let status = failure.httpStatus { properties["http_status"] = status }
        }
        RafeAnalytics.capture("meal_analyzed", properties)
    }

    private static func firstModel(service: AIService) -> String {
        guard service is GeminiAIService else { return "MockAIService" }
        return "gemini"
    }

    private static func localOnlyFallback(for input: Input) -> MealAnalysisResult {
        let localFallback = input.textValue.flatMap {
            LocalPantryDB.match($0, minimumCoverage: 0, confidence: 0.4, note: Self.roughNote)?.analysis
        }
        var fallback = Self.reconcile(localFallback ?? Self.heuristic(for: input))
        fallback.confidence = 0.4
        fallback.summary = Self.roughNote
        fallback.isRoughGuess = true
        fallback.isModelGenerated = false
        return fallback
    }

    private static func logLayer3Invocation(_ layer: Layer3Route) {
        let status = layer.httpStatus.map(String.init) ?? "none"
        let message = "layer3 invoked: \(layer.model) \(status) \(layer.ms)"
        logger.info("\(message, privacy: .private)")
    }

    private static func logRouting(_ trace: RoutingTrace) {
        let message = trace.prettyJSON
        #if DEBUG
        UserDefaults.standard.set(message, forKey: routingTraceDefaultsKey)
        #endif
        logger.info("\(message, privacy: .private)")
        if !trace.cacheHit, trace.localMatch == nil, trace.layer3 == nil {
            let warning = "WARNING analysis completed without cache/local hit or layer3 invocation; \(message)"
            logger.warning("\(warning, privacy: .private)")
        }
    }

    private static func request(
        _ input: Input,
        using service: AIService,
        backgroundRefine: Bool = false,
        onFoods: @escaping FoodsSoFar = { _ in }
    ) async throws -> MealAnalysisResult {
        if backgroundRefine, let gemini = service as? GeminiAIService {
            switch input {
            case .text(let text): return try await gemini.refineMealText(text)
            case .image(let data): return try await gemini.refineMealImage(data)
            }
        }
        switch input {
        case .text(let text): return try await service.analyzeMealText(text)
        case .image(let data): return try await service.analyzeMealImage(data, onFoods: onFoods)
        }
    }

    /// Asks again behind her back, once or after each of `waits`, and lets the
    /// open review page know when a better answer is there.
    private func scheduleRefinement(_ input: Input, key: String?, id: UUID, waits: [TimeInterval] = [0]) {
        guard AIConsent.granted,
              model.service is GeminiAIService,
              AnalysisRefinementStore.shared.begin(id) else { return }
        let serviceBox = model
        Task.detached(priority: .utility) {
            guard AIConsent.granted else {
                AnalysisRefinementStore.shared.finish(id)
                return
            }
            for wait in waits {
                do {
                    if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
                    let refined = Self.reconcile(try await Self.request(input, using: serviceBox.service, backgroundRefine: true))
                    if let key { MealCache.store(refined, for: key) }
                    AnalysisRefinementStore.shared.publish(AnalysisRefinement(id: id, analysis: refined))
                    return
                } catch {
                    Self.logger.debug("analysis refinement failed")
                }
            }
            AnalysisRefinementStore.shared.finish(id)
        }
    }

    private static func heuristic(for input: Input) -> MealAnalysisResult {
        let rawText = input.textValue
        let title: String
        let grams: Double
        switch input {
        case .text(let text):
            title = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "A meal" : String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
            grams = LocalPantryDB.portionGrams(in: text, pieceGrams: nil)
        case .image:
            title = "Meal from photo"
            grams = 100
        }
        let factor = grams / 100
        let drink = (rawText ?? "").localizedLowercase.range(of: "tea|coffee|juice|drink|شاي|قهوة|عصير|مشروب", options: .regularExpression) != nil
        let baseKcal = drink ? 45.0 : 220.0
        let baseP = drink ? 1.0 : 10.0
        let baseC = drink ? 10.0 : 28.0
        let baseF = drink ? 0.0 : 8.0
        let item = FoodItem(name: title, portionDescription: "\(Int(grams.rounded())) g",
                            calories: baseKcal * factor, proteinGrams: baseP * factor,
                            carbohydrateGrams: baseC * factor, fatGrams: baseF * factor)
        return MealAnalysisResult(title: title, calories: item.calories, proteinGrams: item.proteinGrams,
                                  carbohydrateGrams: item.carbohydrateGrams, fatGrams: item.fatGrams,
                                  summary: roughNote, status: .analyzed, items: [item], confidence: 0.4,
                                  isModelGenerated: false)
    }

    private static func reconcile(_ analysis: MealAnalysisResult) -> MealAnalysisResult {
        let items = analysis.items.isEmpty
            ? [FoodItem(name: analysis.title, calories: analysis.calories, proteinGrams: analysis.proteinGrams,
                        carbohydrateGrams: analysis.carbohydrateGrams, fatGrams: analysis.fatGrams)]
            : analysis.items
        return MealAnalysisResult(
            title: analysis.title,
            calories: items.reduce(0) { $0 + $1.calories },
            proteinGrams: items.reduce(0) { $0 + $1.proteinGrams },
            carbohydrateGrams: items.reduce(0) { $0 + $1.carbohydrateGrams },
            fatGrams: items.reduce(0) { $0 + $1.fatGrams },
            fiberGrams: analysis.fiberGrams,
            summary: analysis.summary,
            status: analysis.status,
            items: items,
            confidence: analysis.confidence,
            refinementID: analysis.refinementID,
            isModelGenerated: analysis.isModelGenerated,
            modelName: analysis.modelName,
            modelHTTPStatus: analysis.modelHTTPStatus,
            modelLatencyMilliseconds: analysis.modelLatencyMilliseconds,
            layer3Attempts: analysis.layer3Attempts
        )
    }

    static func expand(items: [(n: String, s: Int)],
                       totals: (kcal: Double, p: Double, c: Double, f: Double)) -> [FoodItem] {
        guard !items.isEmpty else { return [] }
        let shares = items.map { max(0, $0.s) }

        func allocate(_ total: Double) -> [Double] {
            let target = max(0, Int(total.rounded()))
            let sum = shares.reduce(0, +)
            guard sum > 0 else {
                return shares.indices.map { $0 == 0 ? Double(target) : 0 }
            }
            let exact = shares.map { Double(target) * Double($0) / Double(sum) }
            var units = exact.map { Int(floor($0)) }
            let remaining = max(0, target - units.reduce(0, +))
            let order = exact.indices.sorted {
                let left = exact[$0] - floor(exact[$0])
                let right = exact[$1] - floor(exact[$1])
                return left == right ? $0 < $1 : left > right
            }
            if !order.isEmpty {
                for index in 0..<remaining { units[order[index % order.count]] += 1 }
            }
            return units.map(Double.init)
        }

        let kcal = allocate(totals.kcal)
        let protein = allocate(totals.p)
        let carbs = allocate(totals.c)
        let fat = allocate(totals.f)
        return items.indices.map { index in
            FoodItem(name: items[index].n, calories: kcal[index], proteinGrams: protein[index],
                     carbohydrateGrams: carbs[index], fatGrams: fat[index])
        }
    }

    private static func log(cache: TimeInterval, local: TimeInterval, net: TimeInterval, total: TimeInterval) {
        logger.info("analysis ms cache=\(Int(cache * 1000)) local=\(Int(local * 1000)) net=\(Int(net * 1000)) total=\(Int(total * 1000))")
    }
}

enum LocalPantryDB {
    private struct Food: Decodable {
        let n: String
        let al: [String]
        let k: Double
        let p: Double
        let c: Double
        let f: Double
        let piece: Double?
    }

    private final class RemoteStore: @unchecked Sendable {
        private let lock = NSLock()
        private var remoteFoods: [Food] = []
        private var version: String?
        private var revision = 0

        func snapshot() -> (foods: [Food], version: String?, revision: Int) {
            lock.lock()
            defer { lock.unlock() }
            return (remoteFoods, version, revision)
        }

        func replace(_ foods: [Food], version: String?) {
            lock.lock()
            remoteFoods = foods
            self.version = version
            revision += 1
            lock.unlock()
        }
    }

    private final class AliasTokenCache: @unchecked Sendable {
        private let lock = NSLock()
        private var revision: Int?
        private var tokens = Set<String>()

        func value(for revision: Int, build: () -> Set<String>) -> Set<String> {
            lock.lock()
            defer { lock.unlock() }
            guard self.revision != revision else { return tokens }
            tokens = build()
            self.revision = revision
            return tokens
        }
    }

    private static let remoteStore = RemoteStore()
    private static let aliasTokenCache = AliasTokenCache()

    private struct Candidate {
        let food: Food
        let inputIndices: [Int]
        let exactPhrase: Bool
        let order: Int
    }

    struct Match {
        let analysis: MealAnalysisResult
        let name: String
        let score: Double
    }

    private static let stopWords: Set<String> = [
        "a", "an", "the", "of", "with", "and", "plus", "one", "two", "three", "small", "medium", "large",
        "plate", "bowl", "serving", "portion", "pieces", "piece", "cup", "spoon", "spoons", "tablespoon", "tbsp",
        "teaspoon", "tsp", "can", "glass", "g", "gram", "grams", "kg", "ml", "kcal", "for", "on", "in", "و", "مع", "من", "في", "كوب", "ملعقة",
        "جرام", "جرامات", "غرام", "غرامات", "مل"
    ]

    private static let data = #"""
    [
      {"n":"mjadara","al":["مجدرة"],"k":168,"p":7,"c":25,"f":4},
      {"n":"foul mudammas","al":["فول"],"k":110,"p":8,"c":19,"f":1},
      {"n":"hummus","al":["حمص"],"k":166,"p":8,"c":14,"f":9},
      {"n":"falafel","al":["فلافل"],"k":280,"p":13,"c":30,"f":13},
      {"n":"chicken shawarma","al":["شاورما دجاج"],"k":190,"p":22,"c":12,"f":7},
      {"n":"grilled chicken","al":["دجاج مشوي","chicken breast"],"k":165,"p":31,"c":0,"f":4},
      {"n":"chicken nuggets","al":["ناغتس"],"k":296,"p":15,"c":18,"f":18},
      {"n":"white rice","al":["رز","أرز"],"k":130,"p":3,"c":28,"f":0},
      {"n":"bulgur","al":["برغل"],"k":83,"p":3,"c":19,"f":0},
      {"n":"freekeh","al":["فريكة"],"k":341,"p":13,"c":72,"f":2},
      {"n":"pita bread","al":["خبز","pite","pita","بيتا","خبز بيتا","خبز عربي","رغيف","رغيف خبز","رغيف خبز بيتا"],"k":275,"p":9,"c":56,"f":1,"piece":60},
      {"n":"labneh","al":["لبنة"],"k":180,"p":9,"c":6,"f":14},
      {"n":"yogurt","al":["لبن","زبادي"],"k":61,"p":4,"c":5,"f":3},
      {"n":"halloumi","al":["حلوم"],"k":320,"p":21,"c":2,"f":26},
      {"n":"white cheese","al":["جبنة بيضا"],"k":260,"p":14,"c":4,"f":21},
      {"n":"zaatar with oil","al":["زعتر"],"k":330,"p":11,"c":35,"f":18},
      {"n":"boiled egg","al":["بيض","eggs"],"k":155,"p":13,"c":1,"f":11,"piece":50},
      {"n":"lentil soup","al":["شوربة عدس"],"k":116,"p":7,"c":15,"f":3},
      {"n":"fattoush","al":["فتوش"],"k":120,"p":2,"c":12,"f":7},
      {"n":"tabbouleh","al":["تبولة"],"k":110,"p":3,"c":12,"f":6},
      {"n":"warak enab","al":["ورق عنب"],"k":170,"p":4,"c":20,"f":9},
      {"n":"maklouba","al":["مقلوبة"],"k":150,"p":8,"c":18,"f":6},
      {"n":"kabsa chicken","al":["كبسة"],"k":160,"p":10,"c":20,"f":5},
      {"n":"samosa","al":["سمبوسك"],"k":260,"p":6,"c":26,"f":14,"piece":40},
      {"n":"kibbeh","al":["كبة"],"k":220,"p":12,"c":15,"f":12,"piece":90},
      {"n":"grilled kofta","al":["كفتة"],"k":250,"p":17,"c":4,"f":18},
      {"n":"grilled fish","al":["سمك مشوي"],"k":140,"p":26,"c":0,"f":4},
      {"n":"tuna can","al":["تونة"],"k":130,"p":28,"c":0,"f":2},
      {"n":"french fries","al":["بطاطا مقلية"],"k":312,"p":3,"c":41,"f":15},
      {"n":"boiled potato","al":["بطاطا"],"k":87,"p":2,"c":20,"f":0},
      {"n":"banana","al":["موز"],"k":89,"p":1,"c":23,"f":0,"piece":120},
      {"n":"apple","al":["تفاح"],"k":52,"p":0,"c":14,"f":0,"piece":180},
      {"n":"dates","al":["تمر"],"k":282,"p":2,"c":75,"f":0,"piece":24},
      {"n":"mixed nuts","al":["مكسرات"],"k":607,"p":20,"c":21,"f":54},
      {"n":"peanut butter","al":["زبدة فول"],"k":588,"p":25,"c":20,"f":50},
      {"n":"cola can","al":["كولا","cola","soda","soda drink"],"k":42,"p":0,"c":11,"f":0,"piece":330},
      {"n":"orange juice cup","al":["عصير"],"k":45,"p":1,"c":10,"f":0,"piece":250},
      {"n":"tea with sugar","al":["شاي"],"k":30,"p":0,"c":8,"f":0,"piece":200},
      {"n":"arabic coffee","al":["قهوة"],"k":2,"p":0,"c":0,"f":0,"piece":60},
      {"n":"latte","al":["لاتيه"],"k":60,"p":3,"c":5,"f":3,"piece":240},
      {"n":"brown bread","al":["خبز أسمر","خبز القمح"],"k":247,"p":13,"c":41,"f":3},
      {"n":"saj bread","al":["خبز صاج","shrak"],"k":275,"p":9,"c":55,"f":1},
      {"n":"croissant","al":["كرواسون"],"k":406,"p":8,"c":45,"f":21,"piece":60},
      {"n":"toast bread","al":["توست","خبز محمص"],"k":266,"p":9,"c":49,"f":3,"piece":30},
      {"n":"pizza slice","al":["بيتزا"],"k":266,"p":11,"c":33,"f":10,"piece":110},
      {"n":"manakish zaatar","al":["مناقيش زعتر","manakeesh"],"k":310,"p":8,"c":40,"f":14,"piece":120},
      {"n":"cheese fatayer","al":["فطيرة جبن","فطاير جبنة"],"k":295,"p":10,"c":34,"f":13,"piece":90},
      {"n":"spinach fatayer","al":["فطيرة سبانخ"],"k":245,"p":8,"c":32,"f":10,"piece":85},
      {"n":"lahm bi ajeen","al":["لحم بعجين"],"k":285,"p":14,"c":28,"f":13,"piece":70},
      {"n":"burger beef","al":["برجر لحم","beef burger"],"k":295,"p":17,"c":24,"f":16,"piece":150},
      {"n":"shawarma beef","al":["شاورما لحم"],"k":220,"p":18,"c":14,"f":11},
      {"n":"shawarma sandwich","al":["ساندويتش شاورما"],"k":240,"p":13,"c":26,"f":9,"piece":280},
      {"n":"falafel sandwich","al":["ساندويتش فلافل"],"k":230,"p":9,"c":30,"f":9,"piece":260},
      {"n":"club sandwich","al":["كلوب ساندويتش"],"k":220,"p":12,"c":22,"f":10,"piece":240},
      {"n":"waffle","al":["وافل"],"k":291,"p":7,"c":37,"f":13,"piece":75},
      {"n":"pancakes","al":["بانكيك","pancake"],"k":227,"p":6,"c":28,"f":10,"piece":60},
      {"n":"muffin","al":["مافن","كعكة"],"k":297,"p":6,"c":46,"f":10,"piece":115},
      {"n":"donut","al":["دونات","donut"],"k":421,"p":5,"c":52,"f":22,"piece":65},
      {"n":"french toast","al":["توست فرنسي"],"k":239,"p":9,"c":24,"f":12,"piece":90},
      {"n":"bagel","al":["بايغل","bagel"],"k":257,"p":10,"c":50,"f":2,"piece":90},
      {"n":"tortilla wrap","al":["تورتيلا","wrap"],"k":297,"p":8,"c":51,"f":8,"piece":50},
      {"n":"naan bread","al":["نان","خبز هندي"],"k":262,"p":9,"c":45,"f":5,"piece":80},
      {"n":"biryani chicken","al":["برياني دجاج","biryani"],"k":175,"p":10,"c":22,"f":6},
      {"n":"biryani lamb","al":["برياني لحم"],"k":195,"p":12,"c":22,"f":7},
      {"n":"mandi chicken","al":["مندي دجاج","مندي"],"k":180,"p":11,"c":23,"f":5},
      {"n":"majboos","al":["مجبوس"],"k":170,"p":9,"c":24,"f":5},
      {"n":"mansaf","al":["منسف"],"k":210,"p":11,"c":22,"f":9},
      {"n":"maqluba eggplant","al":["مقلوبة باذنجان"],"k":165,"p":6,"c":22,"f":6},
      {"n":"maftool","al":["مفتول","moghrabieh"],"k":180,"p":7,"c":28,"f":5},
      {"n":"musakhan","al":["مسخن"],"k":260,"p":12,"c":22,"f":14,"piece":350},
      {"n":"mac and cheese","al":["ماك اند تشيز","macaroni cheese"],"k":210,"p":8,"c":24,"f":9},
      {"n":"spaghetti bolognese","al":["سباغيتي بولونيز","معكرونة لحم"],"k":165,"p":9,"c":22,"f":5},
      {"n":"pasta bechamel","al":["مكرونة بالبشاميل","pasta bechamel"],"k":180,"p":9,"c":22,"f":7},
      {"n":"lasagna","al":["لازانيا"],"k":185,"p":10,"c":18,"f":8,"piece":250},
      {"n":"ravioli","al":["رافيولي"],"k":175,"p":8,"c":24,"f":5,"piece":200},
      {"n":"couscous","al":["كسكس","couscous"],"k":112,"p":4,"c":23,"f":0},
      {"n":"rice with vermicelli","al":["رز بالشعيرية"],"k":145,"p":3,"c":29,"f":2},
      {"n":"stuffed zucchini","al":["محشي كوسا","kousa mahshi"],"k":135,"p":6,"c":16,"f":5},
      {"n":"stuffed eggplant","al":["محشي باذنجان","sheikh mahshi"],"k":150,"p":7,"c":15,"f":7},
      {"n":"kebab","al":["كباب","kebab"],"k":250,"p":18,"c":3,"f":19,"piece":100},
      {"n":"shish tawook","al":["شيش طاووق","tawook"],"k":165,"p":26,"c":2,"f":6,"piece":120},
      {"n":"grilled lamb","al":["لحم مشوي","lamb grill"],"k":220,"p":24,"c":0,"f":14},
      {"n":"beef steak","al":["ستيك لحم","steak"],"k":195,"p":26,"c":0,"f":10,"piece":200},
      {"n":"grilled minced meat","al":["كفتة مشوية","kofta"],"k":245,"p":17,"c":4,"f":18,"piece":120},
      {"n":"fried chicken","al":["دجاج مقلي","crispy chicken"],"k":245,"p":19,"c":11,"f":14,"piece":150},
      {"n":"roast chicken","al":["دجاج مشوي بالفرن"],"k":190,"p":25,"c":0,"f":9,"piece":180},
      {"n":"chicken curry","al":["دجاج بالكاري","curry chicken"],"k":175,"p":14,"c":8,"f":10},
      {"n":"chicken lemon","al":["دجاج بالليمون"],"k":160,"p":22,"c":3,"f":7},
      {"n":"tandoori chicken","al":["دجاج تندوري","tandoori"],"k":165,"p":24,"c":4,"f":6},
      {"n":"turkey breast","al":["ديك رومي","turkey"],"k":135,"p":28,"c":0,"f":2},
      {"n":"mortadella","al":["مرتديلا"],"k":280,"p":11,"c":4,"f":25,"piece":15},
      {"n":"beef sausage","al":["سجق","سوسيس"],"k":301,"p":18,"c":3,"f":25,"piece":50},
      {"n":"fried fish","al":["سمك مقلي"],"k":205,"p":20,"c":6,"f":11,"piece":150},
      {"n":"salmon fillet","al":["سلمون","salmon"],"k":208,"p":20,"c":0,"f":13,"piece":150},
      {"n":"shrimp","al":["جمبري","روبيان"],"k":99,"p":24,"c":0,"f":0,"piece":100},
      {"n":"calamari","al":["كاليماري","حبار"],"k":175,"p":18,"c":8,"f":7,"piece":120},
      {"n":"seafood mix","al":["مأكولات بحرية","seafood"],"k":145,"p":18,"c":3,"f":6},
      {"n":"sardines canned","al":["سردين معلب","sardines"],"k":208,"p":25,"c":0,"f":11,"piece":90},
      {"n":"fish fillet grilled","al":["فيليه سمك مشوي"],"k":135,"p":23,"c":0,"f":4,"piece":150},
      {"n":"boiled chickpeas","al":["حمص مسلوق"],"k":164,"p":9,"c":27,"f":3},
      {"n":"red lentils cooked","al":["عدس أحمر","shorbet adas"],"k":116,"p":9,"c":20,"f":0},
      {"n":"white beans","al":["فاصوليا بيضاء","fasolia"],"k":139,"p":9,"c":25,"f":0},
      {"n":"lobya","al":["لوبيا","black eyed peas"],"k":115,"p":8,"c":20,"f":0},
      {"n":"peas cooked","al":["بازلاء","bassela"],"k":79,"p":5,"c":14,"f":0},
      {"n":"molokhia","al":["ملوخية"],"k":55,"p":4,"c":7,"f":1},
      {"n":"bamya","al":["بامية","okra"],"k":33,"p":2,"c":7,"f":0},
      {"n":"fried eggplant","al":["باذنجان مقلي","magdous"],"k":240,"p":2,"c":12,"f":21},
      {"n":"roasted eggplant","al":["باذنجان مشوي","babaganoush base"],"k":35,"p":1,"c":9,"f":0},
      {"n":"mashed potato","al":["بطاطا مهروسة","puree"],"k":88,"p":2,"c":18,"f":1},
      {"n":"cheddar cheese","al":["جبنة شيدر","cheddar"],"k":403,"p":25,"c":1,"f":33,"piece":30},
      {"n":"feta cheese","al":["جبنة فيتا","feta"],"k":264,"p":14,"c":4,"f":21,"piece":30},
      {"n":"mozzarella","al":["موزاريلا"],"k":280,"p":22,"c":2,"f":20,"piece":30},
      {"n":"parmesan cheese","al":["بارميزان"],"k":431,"p":38,"c":4,"f":29,"piece":5},
      {"n":"cream cheese","al":["جبنة كريمية","kiri"],"k":342,"p":6,"c":4,"f":34,"piece":20},
      {"n":"ashta cream","al":["قشطة","ashta"],"k":235,"p":3,"c":4,"f":23,"piece":30},
      {"n":"butter","al":["زبدة"],"k":717,"p":1,"c":0,"f":81,"piece":10},
      {"n":"ghee","al":["سمن","samneh"],"k":900,"p":0,"c":0,"f":100,"piece":15},
      {"n":"whole milk","al":["حليب كامل","milk"],"k":61,"p":3,"c":5,"f":3,"piece":240},
      {"n":"skim milk","al":["حليب خالي الدسم"],"k":35,"p":3,"c":5,"f":0,"piece":240},
      {"n":"laban rayeb","al":["لبن رايب","ayran"],"k":40,"p":3,"c":5,"f":1,"piece":240},
      {"n":"halloumi grilled","al":["حلوم مشوي","halloumi grill"],"k":320,"p":22,"c":2,"f":26,"piece":60},
      {"n":"fried egg","al":["بيض مقلي","fried egg"],"k":196,"p":14,"c":1,"f":15,"piece":55},
      {"n":"omelette","al":["عجة","eggs omelette"],"k":154,"p":11,"c":2,"f":11,"piece":120},
      {"n":"scrambled eggs","al":["بيض مخفوق","scrambled"],"k":149,"p":10,"c":2,"f":11,"piece":100},
      {"n":"green salad","al":["سلطة خضراء","salad"],"k":20,"p":1,"c":4,"f":0,"piece":150},
      {"n":"greek salad","al":["سلطة يونانية"],"k":95,"p":3,"c":6,"f":7,"piece":200},
      {"n":"caesar salad","al":["سلطة سيزر","caesar"],"k":135,"p":6,"c":9,"f":9,"piece":200},
      {"n":"cucumber","al":["خيار","cucumber"],"k":16,"p":1,"c":4,"f":0,"piece":100},
      {"n":"tomato","al":["طماطم","bandora","بندورة","بندوره","بندورا","tomato"],"k":18,"p":1,"c":4,"f":0,"piece":120},
      {"n":"lettuce","al":["خس","khas"],"k":15,"p":1,"c":3,"f":0,"piece":60},
      {"n":"carrot","al":["جزر","carrot"],"k":41,"p":1,"c":10,"f":0,"piece":75},
      {"n":"bell pepper","al":["فلفل","felfel"],"k":31,"p":1,"c":6,"f":0,"piece":120},
      {"n":"onion","al":["بصل","basal"],"k":40,"p":1,"c":9,"f":0,"piece":80},
      {"n":"mushrooms","al":["فطر","mushrooms"],"k":22,"p":3,"c":3,"f":0,"piece":80},
      {"n":"corn cup","al":["ذرة","corn"],"k":86,"p":3,"c":19,"f":1,"piece":160},
      {"n":"olives","al":["زيتون","zeitoun"],"k":115,"p":1,"c":6,"f":11,"piece":30},
      {"n":"avocado","al":["أفوكادو","avocado"],"k":160,"p":2,"c":9,"f":15,"piece":150},
      {"n":"orange","al":["برتقال","burtuqal"],"k":47,"p":1,"c":12,"f":0,"piece":180},
      {"n":"grapes","al":["عنب","enab"],"k":69,"p":1,"c":18,"f":0,"piece":150},
      {"n":"strawberries","al":["فراولة","frawla"],"k":32,"p":1,"c":8,"f":0,"piece":150},
      {"n":"blueberries","al":["توت","berries"],"k":57,"p":1,"c":14,"f":0,"piece":100},
      {"n":"kiwi","al":["كيوي","kiwi"],"k":61,"p":1,"c":15,"f":1,"piece":75},
      {"n":"watermelon","al":["بطيخ","bateekh"],"k":30,"p":1,"c":8,"f":0,"piece":300},
      {"n":"melon","al":["شمام","shamam"],"k":34,"p":1,"c":8,"f":0,"piece":250},
      {"n":"mango","al":["مانجو","manga"],"k":60,"p":1,"c":15,"f":0,"piece":200},
      {"n":"pineapple","al":["أناناس","ananas"],"k":50,"p":1,"c":13,"f":0,"piece":165},
      {"n":"peach","al":["خوخ","khokh"],"k":39,"p":1,"c":10,"f":0,"piece":150},
      {"n":"apricot","al":["مشمش","mishmish"],"k":48,"p":1,"c":11,"f":0,"piece":35},
      {"n":"fig fresh","al":["تين","teen"],"k":74,"p":1,"c":19,"f":0,"piece":50},
      {"n":"pomegranate","al":["رمان","roman"],"k":83,"p":2,"c":19,"f":1,"piece":150},
      {"n":"almonds","al":["لوز","loz"],"k":579,"p":21,"c":22,"f":50,"piece":30},
      {"n":"cashews","al":["كاجو","cashew"],"k":553,"p":18,"c":30,"f":44,"piece":30},
      {"n":"pistachios","al":["فستق","fostoq"],"k":560,"p":20,"c":28,"f":45,"piece":30},
      {"n":"walnuts","al":["جوز","joz"],"k":654,"p":15,"c":14,"f":65,"piece":25},
      {"n":"hazelnuts","al":["بندق","bondoq"],"k":628,"p":15,"c":17,"f":61,"piece":25},
      {"n":"raisins","al":["زبيب","zabib"],"k":299,"p":3,"c":79,"f":0,"piece":30},
      {"n":"dried figs","al":["تين مجفف"],"k":249,"p":3,"c":64,"f":1,"piece":10},
      {"n":"prunes","al":["قراصيا","prunes"],"k":240,"p":2,"c":64,"f":0,"piece":30},
      {"n":"medjool dates","al":["تمر مجهول","majhool"],"k":277,"p":2,"c":75,"f":0,"piece":24},
      {"n":"dried apricot","al":["مشمش مجفف","qamaraddin"],"k":241,"p":3,"c":63,"f":0,"piece":15},
      {"n":"kunafa","al":["كنافة","kunafeh"],"k":385,"p":7,"c":42,"f":21,"piece":120},
      {"n":"baklava","al":["بقلاوة","baqlawa"],"k":428,"p":6,"c":43,"f":27,"piece":40},
      {"n":"harissa","al":["هريسة","basbousa similar"],"k":375,"p":5,"c":52,"f":17,"piece":80},
      {"n":"basbousa","al":["بسبوسة","namoura"],"k":395,"p":4,"c":55,"f":18,"piece":70},
      {"n":"um ali","al":["أم علي","om ali"],"k":280,"p":5,"c":32,"f":15,"piece":180},
      {"n":"qatayef","al":["قطايف","ataif"],"k":275,"p":6,"c":38,"f":12,"piece":50},
      {"n":"awwama","al":["عوامة","luqaimat"],"k":370,"p":4,"c":52,"f":17,"piece":30},
      {"n":"luqaimat","al":["لقيمات","lugaimat"],"k":365,"p":4,"c":51,"f":16,"piece":30},
      {"n":"chocolate cake","al":["كيك شوكولاتة","choco cake"],"k":371,"p":5,"c":52,"f":16,"piece":110},
      {"n":"vanilla cake","al":["كيك فانيليا","cake"],"k":297,"p":4,"c":52,"f":9,"piece":100},
      {"n":"cheesecake","al":["تشيز كيك","cheesecake"],"k":321,"p":6,"c":26,"f":22,"piece":125},
      {"n":"ice cream scoop","al":["آيس كريم","ice cream"],"k":207,"p":4,"c":24,"f":11,"piece":75},
      {"n":"creme caramel","al":["كريم كراميل","flan"],"k":147,"p":3,"c":23,"f":5,"piece":120},
      {"n":"muhallabia","al":["مهلبية","mhallabi"],"k":140,"p":3,"c":20,"f":6,"piece":150},
      {"n":"rice pudding","al":["أرز بحليب","riz bi haleeb"],"k":135,"p":3,"c":22,"f":4,"piece":150},
      {"n":"turkish coffee","al":["قهوة تركية","turkish coffee"],"k":5,"p":0,"c":1,"f":0,"piece":60},
      {"n":"americano","al":["قهوة أمريكية","black coffee"],"k":2,"p":0,"c":0,"f":0,"piece":240},
      {"n":"cappuccino","al":["كابتشينو"],"k":50,"p":3,"c":4,"f":3,"piece":180},
      {"n":"espresso","al":["إسبريسو"],"k":2,"p":0,"c":0,"f":0,"piece":30},
      {"n":"mocha","al":["موكا","cafe mocha"],"k":85,"p":3,"c":12,"f":3,"piece":240},
      {"n":"green tea","al":["شاي أخضر","green tea"],"k":2,"p":0,"c":0,"f":0,"piece":240},
      {"n":"mint tea","al":["شاي نعناع","mint tea"],"k":15,"p":0,"c":4,"f":0,"piece":200},
      {"n":"fresh orange juice","al":["عصير برتقال طازج","fresh juice"],"k":45,"p":1,"c":10,"f":0,"piece":250},
      {"n":"lemonade","al":["ليموناضة","lemonana"],"k":40,"p":0,"c":10,"f":0,"piece":300},
      {"n":"mango smoothie","al":["سموذي مانجو","smoothie"],"k":90,"p":1,"c":19,"f":1,"piece":300},
      {"n":"hot chocolate","al":["شوكولاتة ساخنة","hot choc"],"k":89,"p":3,"c":14,"f":3,"piece":240},
      {"n":"apple juice","al":["عصير تفاح","apple juice"],"k":46,"p":0,"c":11,"f":0,"piece":250},
      {"n":"coconut water","al":["ماء جوز الهند","coconut water"],"k":19,"p":1,"c":4,"f":0,"piece":250},
      {"n":"strawberry juice","al":["عصير فراولة"],"k":50,"p":0,"c":13,"f":0,"piece":250},
      {"n":"hummus with tahini","al":["حمص بالطحينة"],"k":177,"p":8,"c":14,"f":10},
      {"n":"toum","al":["ثومية","toom"],"k":470,"p":1,"c":12,"f":48},
      {"n":"mayonnaise","al":["مايونيز","mayo"],"k":680,"p":1,"c":1,"f":75,"piece":15},
      {"n":"ketchup","al":["كاتشب","ketchup"],"k":112,"p":2,"c":26,"f":0,"piece":15},
      {"n":"mustard","al":["مستردة","mustard"],"k":66,"p":4,"c":6,"f":4,"piece":5},
      {"n":"soy sauce","al":["صوص صويا","soy sauce"],"k":53,"p":8,"c":5,"f":0,"piece":15},
      {"n":"olive oil tbsp","al":["ملعقة زيت زيتون","olive oil"],"k":884,"p":0,"c":0,"f":100,"piece":14},
      {"n":"honey tbsp","al":["ملعقة عسل","honey"],"k":304,"p":0,"c":82,"f":0,"piece":21},
      {"n":"jam tbsp","al":["ملعقة مربى","jam"],"k":262,"p":0,"c":69,"f":0,"piece":20},
      {"n":"nutella tbsp","al":["نوتيلا"],"k":539,"p":6,"c":58,"f":31,"piece":15},
      {"n":"peanut butter tbsp","al":["زبدة فول سوداني","peanut butter"],"k":588,"p":25,"c":20,"f":50,"piece":16},
      {"n":"almond butter tbsp","al":["زبدة لوز"],"k":614,"p":21,"c":19,"f":56,"piece":16},
      {"n":"dark chocolate","al":["شوكولاتة داكنة","dark chocolate"],"k":546,"p":5,"c":60,"f":31,"piece":20},
      {"n":"taco","al":["تاكو","taco"],"k":226,"p":11,"c":21,"f":11,"piece":170},
      {"n":"burrito","al":["بوريتو","burrito"],"k":180,"p":8,"c":22,"f":7,"piece":350},
      {"n":"sushi roll","al":["سوشي","sushi"],"k":150,"p":6,"c":25,"f":3,"piece":120},
      {"n":"spring roll","al":["سبرينج رول","spring roll"],"k":195,"p":5,"c":22,"f":9,"piece":50},
      {"n":"beef hot dog","al":["هوت دوغ","hotdog"],"k":247,"p":11,"c":20,"f":14,"piece":150},
      {"n":"beef shawarma plate","al":["صحن شاورما لحم"],"k":210,"p":15,"c":18,"f":9},
      {"n":"chicken shawarma plate","al":["صحن شاورما دجاج"],"k":195,"p":18,"c":16,"f":7},
      {"n":"mixed grill","al":["مشاوي مشكلة","mixed grill"],"k":230,"p":20,"c":5,"f":15,"piece":250},
      {"n":"meat with rice","al":["لحم مع رز"],"k":185,"p":11,"c":22,"f":6},
      {"n":"chicken and fries","al":["دجاج مع بطاطا","chicken fries"],"k":235,"p":15,"c":22,"f":10},
      {"n":"butter chicken","al":["دجاج بالزبدة","butter chicken"],"k":185,"p":12,"c":8,"f":12},
      {"n":"chicken tikka","al":["تكا دجاج","tikka"],"k":175,"p":22,"c":5,"f":7},
      {"n":"gyro","al":["جيرو","gyros"],"k":215,"p":14,"c":18,"f":10,"piece":280},
      {"n":"falafel plate","al":["صحن فلافل"],"k":250,"p":11,"c":26,"f":12},
      {"n":"stuffed vine leaves","al":["ورق عنب محشي"],"k":168,"p":4,"c":20,"f":9,"piece":50},
      {"n":"rice and yogurt","al":["رز ولبن","ryce laban"],"k":95,"p":4,"c":16,"f":2},
      {"n":"freekeh with chicken","al":["فريكة دجاج"],"k":205,"p":15,"c":25,"f":5},
      {"n":"freekeh with meat","al":["فريكة لحم"],"k":220,"p":16,"c":24,"f":7},
      {"n":"baked kibbeh","al":["كبة بالصينية","kibbeh bil saneh"],"k":240,"p":10,"c":22,"f":13,"piece":120},
      {"n":"yogurt soup","al":["شوربة لبن","laban soup"],"k":70,"p":4,"c":8,"f":2,"piece":250},
      {"n":"vegetable soup","al":["شوربة خضار","veg soup"],"k":45,"p":2,"c":7,"f":1,"piece":250},
      {"n":"chicken soup","al":["شوربة دجاج","chicken soup"],"k":55,"p":5,"c":4,"f":2,"piece":250},
      {"n":"beef stew","al":["يخنة لحم","stew"],"k":145,"p":10,"c":10,"f":7},
      {"n":"musakhan roll","al":["مسخن رول","musakhan wrap"],"k":245,"p":11,"c":22,"f":13,"piece":200}
    ]
    """#

    private static let bundledFoods: [Food] = (try? JSONDecoder().decode([Food].self, from: Data(data.utf8))) ?? []

    private static func mergedFoods(remote: [Food]) -> [Food] {
        var merged = bundledFoods
        for food in remote {
            let key = RootNorm.key(food.n)
            if let index = merged.firstIndex(where: { RootNorm.key($0.n) == key }) {
                merged[index] = food
            } else {
                merged.append(food)
            }
        }
        return merged
    }

    private static var foods: [Food] {
        mergedFoods(remote: remoteStore.snapshot().foods)
    }

    private static var exactAliasTokens: Set<String> {
        let snapshot = remoteStore.snapshot()
        return aliasTokenCache.value(for: snapshot.revision) {
            Set(mergedFoods(remote: snapshot.foods).flatMap { food in
                ([food.n] + food.al).flatMap { alias in
                    tokens(in: RootNorm.key(alias))
                }
            })
        }
    }

    static var databaseVersion: String { remoteStore.snapshot().version ?? "bundle" }

    static func clearRemote() {
        remoteStore.replace([], version: nil)
    }

    @discardableResult
    static func installRemoteJSON(_ data: Data, version: String?) -> Bool {
        guard data.count <= 1_000_000,
              let decoded = try? JSONDecoder().decode([Food].self, from: data),
              !decoded.isEmpty,
              decoded.allSatisfy({
                  !$0.n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      && $0.k.isFinite && $0.k >= 0
                      && $0.p.isFinite && $0.p >= 0
                      && $0.c.isFinite && $0.c >= 0
                      && $0.f.isFinite && $0.f >= 0
              }) else { return false }
        remoteStore.replace(decoded, version: version ?? "remote")
        return true
    }

    static func analyze(_ text: String, minimumCoverage: Double, confidence: Double, note: String) -> MealAnalysisResult? {
        match(text, minimumCoverage: minimumCoverage, confidence: confidence, note: note)?.analysis
    }

    static func match(_ text: String, minimumCoverage: Double, confidence: Double, note: String,
                      allowsFuzzy: Bool = true) -> Match? {
        let text = FoodUnitNormalizer.normalize(text)
        let words = tokens(in: RootNorm.key(text)).filter { !stopWords.contains($0) && !$0.allSatisfy(\.isNumber) }
        guard !words.isEmpty else { return nil }

        var candidates: [Candidate] = []
        for (order, food) in foods.enumerated() {
            var best: Candidate?
            for alias in [food.n] + food.al {
                let aliasWords = tokens(in: RootNorm.key(alias)).filter { !stopWords.contains($0) }
                guard !aliasWords.isEmpty else { continue }
                let contiguous = contiguousMatch(aliasWords, in: words, allowsFuzzy: allowsFuzzy)
                let indices = contiguous ?? words.indices.filter { index in
                    aliasWords.contains { tokensMatch(words[index], $0, allowsFuzzy: allowsFuzzy) }
                }
                guard !indices.isEmpty else { continue }
                let candidate = Candidate(food: food, inputIndices: indices, exactPhrase: contiguous != nil, order: order)
                if best == nil || candidate.exactPhrase && !best!.exactPhrase
                    || candidate.exactPhrase == best!.exactPhrase && candidate.inputIndices.count > best!.inputIndices.count {
                    best = candidate
                }
            }
            if let best { candidates.append(best) }
        }

        candidates.sort {
            if $0.exactPhrase != $1.exactPhrase { return $0.exactPhrase }
            if $0.inputIndices.count != $1.inputIndices.count { return $0.inputIndices.count > $1.inputIndices.count }
            return $0.order < $1.order
        }
        var covered = Set<Int>()
        var selected: [(Food, Double)] = []
        for candidate in candidates {
            let newIndices = Set(candidate.inputIndices).subtracting(covered)
            guard !newIndices.isEmpty else { continue }
            covered.formUnion(newIndices)
            let context = context(for: candidate.food, in: text, allowsFuzzy: allowsFuzzy)
            selected.append((candidate.food, portionGrams(in: context, pieceGrams: candidate.food.piece)))
        }
        let coverage = Double(covered.count) / Double(words.count)
        guard !selected.isEmpty, coverage >= minimumCoverage else { return nil }

        let items = selected.map { food, grams in
            let factor = grams / 100
            return FoodItem(
                name: food.n,
                portionDescription: "\(Int(grams.rounded())) g",
                calories: food.k * factor,
                proteinGrams: food.p * factor,
                carbohydrateGrams: food.c * factor,
                fatGrams: food.f * factor
            )
        }
        let title = selected.map(\.0.n).joined(separator: " + ")
        let analysis = result(title: title, items: items, confidence: confidence, note: note)
        return Match(analysis: analysis, name: title, score: coverage)
    }

    static func portionGrams(in text: String, pieceGrams: Double?) -> Double {
        computePortionGrams(in: text, pieceGrams: pieceGrams)
    }

    private static func computePortionGrams(in text: String, pieceGrams: Double?) -> Double {
        let lower = text.lowercased()
        if let quantity = capturedNumber(in: lower, pattern: "(\\d+(?:[.,]\\d+)?)\\s*(kilograms?|kg|grams?|g|ml)\\b", unitCapture: true) {
            let unit = quantity.unit ?? "g"
            return unit == "kg" || unit.hasPrefix("kilogram") ? quantity.value * 1000 : quantity.value
        }
        let count = capturedNumber(in: lower, pattern: "(\\d+(?:[.,]\\d+)?)", unitCapture: false)?.value
        let isSpoon = lower.contains("spoon") || lower.contains("tbsp") || lower.contains("tsp") || lower.contains("ملعقة")
        let isCup = lower.contains("cup") || lower.contains("كوب")
        if !isSpoon, !isCup, let pieceGrams, let count {
            return max(1, count) * pieceGrams
        }
        if isSpoon { return max(1, count ?? 1) * 15 }
        if isCup { return max(1, count ?? 1) * 240 }
        if let pieceGrams { return pieceGrams }
        return 100
    }

    private static func context(for food: Food, in text: String, allowsFuzzy: Bool) -> String {
        let separators = [",", "،", ";", " and ", " with ", " plus ", " و ", " مع "]
        var separated = text
        for separator in separators {
            separated = separated.replacingOccurrences(of: separator, with: "|", options: .caseInsensitive)
        }
        let clauses = separated.split(separator: "|").map(String.init)
        for clause in clauses {
            let clauseWords = tokens(in: RootNorm.key(clause))
            let aliases = [food.n] + food.al
            if aliases.contains(where: { alias in
                let aliasWords = tokens(in: RootNorm.key(alias)).filter { !stopWords.contains($0) }
                return contiguousMatch(aliasWords, in: clauseWords, allowsFuzzy: allowsFuzzy) != nil
                    || clauseWords.contains(where: { word in
                        aliasWords.contains { tokensMatch(word, $0, allowsFuzzy: allowsFuzzy) }
                    })
            }) {
                return clause
            }
        }
        return text
    }

    private static func result(title: String, items: [FoodItem], confidence: Double, note: String) -> MealAnalysisResult {
        MealAnalysisResult(title: title, calories: items.reduce(0) { $0 + $1.calories },
                           proteinGrams: items.reduce(0) { $0 + $1.proteinGrams },
                           carbohydrateGrams: items.reduce(0) { $0 + $1.carbohydrateGrams },
                           fatGrams: items.reduce(0) { $0 + $1.fatGrams },
                           summary: note, status: .analyzed, items: items, confidence: confidence,
            isModelGenerated: false)
    }

    private static func tokens(in value: String) -> [String] {
        value.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    private static func contiguousMatch(_ alias: [String], in words: [String], allowsFuzzy: Bool) -> [Int]? {
        guard alias.count <= words.count else { return nil }
        for start in 0...(words.count - alias.count) {
            let matched = alias.indices.allSatisfy {
                tokensMatch(words[start + $0], alias[$0], allowsFuzzy: allowsFuzzy)
            }
            if matched { return Array(start..<(start + alias.count)) }
        }
        return nil
    }

    private static func tokensMatch(_ lhs: String, _ rhs: String, allowsFuzzy: Bool) -> Bool {
        if lhs == rhs { return true }
        guard allowsFuzzy else { return false }
        let aliases = exactAliasTokens
        guard !(aliases.contains(lhs) && aliases.contains(rhs)) else { return false }
        let shorter = min(lhs.count, rhs.count)
        guard shorter >= 4 else { return false }
        return levenshtein(lhs, rhs) <= 1
    }

    private static func levenshtein(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        var previous = Array(0...b.count)
        for (i, left) in a.enumerated() {
            var current = [i + 1] + Array(repeating: 0, count: b.count)
            for (j, right) in b.enumerated() {
                current[j + 1] = min(previous[j + 1] + 1, current[j] + 1, previous[j] + (left == right ? 0 : 1))
            }
            previous = current
        }
        return previous[b.count]
    }

    private static func capturedNumber(in text: String, pattern: String, unitCapture: Bool) -> (value: Double, unit: String?)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let numberRange = Range(match.range(at: 1), in: text) else { return nil }
        let value = Double(text[numberRange].replacingOccurrences(of: ",", with: ".")) ?? 0
        let unit: String?
        if unitCapture, let unitRange = Range(match.range(at: 2), in: text) {
            unit = String(text[unitRange]).lowercased()
        } else {
            unit = nil
        }
        return (value, unit)
    }
}
