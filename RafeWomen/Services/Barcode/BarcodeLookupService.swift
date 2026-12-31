//
//  BarcodeLookupService.swift
//  RafeWomen
//
//  The one pipeline behind barcode lookups:
//  validate GTIN instantly → L1/L2 cache → Open Food Facts → USDA hedge
//  → typed outcome. Concurrent lookups of the same code are deduplicated.
//  Events emitted during the lookup are REAL pipeline stages only — the
//  waiting UI never fabricates progress. No barcode is ever logged in
//  release builds, and no user identifier is sent to any source.
//
//  Privacy: the only thing that leaves the device is the barcode number,
//  sent to Open Food Facts or USDA, and to Open Food Facts again for the
//  photo of a product it knows. There is no account, no device id and
//  no analytics parameter. Nutrition-label photos are read on device by
//  Vision and are never uploaded or stored; the cache writes a JSON file
//  in Application Support and nothing else.
//

import Foundation
import os.signpost

final class BarcodeLookupService: Sendable {

    private let cache: BarcodeCache
    private let limiter: BarcodeRateLimiter
    private let openFoodFacts: BarcodeSource
    private let usda: BarcodeSource
    private let dedupe: Deduplicator

    static let signposter = OSSignposter(subsystem: "com.rafe.barcode", category: "lookup")

    /// The pipeline the app shares; sources and cache live for the session.
    static let shared = BarcodeLookupService()

    init(
        cache: BarcodeCache = BarcodeCache(),
        limiter: BarcodeRateLimiter = BarcodeRateLimiter(),
        openFoodFacts: BarcodeSource? = nil,
        usda: BarcodeSource = USDABrandedSource()
    ) {
        self.cache = cache
        self.limiter = limiter
        self.openFoodFacts = openFoodFacts ?? OpenFoodFactsSource(limiter: limiter)
        self.usda = usda
        self.dedupe = Deduplicator()
    }

    // MARK: - Public entry

    func lookup(
        _ rawCode: String,
        events: @escaping @Sendable (BarcodeLookupStage) -> Void = { _ in }
    ) async -> BarcodeLookupOutcome {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        // The user's own products are always first: raw code, then GTIN.
        if let saved = savedProduct(for: trimmed) {
            events(.cache)
            return .found(saved)
        }
        guard let gtin = GTINNormalizer.canonicalGTIN13(from: trimmed) else {
            return .invalidCode
        }
        if let saved = savedProduct(for: gtin) {
            events(.cache)
            return .found(saved)
        }
        // Deduplicate concurrent lookups of the same code.
        return await dedupe.lookup(gtin) {
            await self.performLookup(gtin, events: events)
        }
    }

    /// Memory plus a fresh cache only — no network, for an instant result.
    func cachedOutcome(for rawCode: String) async -> BarcodeProduct? {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if let saved = savedProduct(for: trimmed) { return saved }
        guard let gtin = GTINNormalizer.canonicalGTIN13(from: trimmed) else { return nil }
        if let saved = savedProduct(for: gtin) { return saved }
        if case .fresh(let product)? = await cache.snapshot(for: gtin) { return product }
        return nil
    }

    /// What the library said about a code she has had before, if it is still on
    /// the phone: its serving, pack and photo. Her own numbers stay hers.
    func libraryRecord(for rawCode: String) async -> BarcodeProduct? {
        guard let gtin = GTINNormalizer.canonicalGTIN13(from: rawCode) else { return nil }
        switch await cache.snapshot(for: gtin) {
        case .fresh(let product), .stale(let product): return product
        case .notFound, nil: return nil
        }
    }

    /// Forgets every fetched product. The user's own memory is untouched.
    func clearCache() async {
        await cache.removeAll()
    }

    /// Stores what Rafe learned from the user under the raw code and the
    /// canonical GTIN, and clears any negative cache entry for that GTIN.
    func saveUserProduct(_ meal: BarcodeMemory.Meal, rawCode: String) {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        BarcodeMemory.remember(trimmed, meal)
        guard let gtin = GTINNormalizer.canonicalGTIN13(from: trimmed) else { return }
        BarcodeMemory.remember(gtin, meal)
        Task { await cache.remove(gtin) }
    }

    // MARK: - Pipeline

    private func performLookup(
        _ gtin: String,
        events: @escaping @Sendable (BarcodeLookupStage) -> Void
    ) async -> BarcodeLookupOutcome {
        let state = Self.signposter.beginInterval("lookup")
        defer { Self.signposter.endInterval("lookup", state) }

        if Task.isCancelled { return .failed(.network) }

        // L1 + L2.
        if let snapshot = await cache.snapshot(for: gtin) {
            switch snapshot {
            case .fresh(let product):
                events(.cache)
                return .found(product)
            case .stale(let product):
                // Stale-while-revalidate: answer instantly, refresh quietly.
                events(.cache)
                if FeatureFlags.openFoodFactsSource {
                    let source = openFoodFacts
                    let store = cache
                    Task.detached(priority: .utility) {
                        if let refreshed = try? await source.lookup(gtin) {
                            await store.store(refreshed, for: gtin)
                        }
                    }
                }
                return .found(product)
            case .notFound:
                events(.cache)
                return .notFound
            }
        }

        if Task.isCancelled { return .failed(.network) }

        let answers = await answerFromSources(gtin: gtin, events: events)

        // A cancelled caller never turns into a cached miss.
        if Task.isCancelled { return .failed(.network) }

        let merged = Self.merge(answers.off?.product, answers.usda?.product)
        let result: BarcodeLookupOutcome
        if let product = merged {
            // Calories are what she came for: with one macro missing the card
            // still has an answer, and says what is missing.
            result = product.isComplete || product.hasCalories
                ? .found(product)
                : .partial(name: product.name, brand: product.brand)
        } else {
            let attempted = [answers.off, answers.usda].compactMap { $0 }
            if !attempted.isEmpty, attempted.allSatisfy({ $0.notFound }) {
                // Definitive not-found only when every enabled source
                // actually answered "no product".
                result = .notFound
            } else if attempted.isEmpty, answers.timedOut {
                result = .failed(.timeout)
            } else {
                result = .failed(Self.preferredFailure(attempted))
            }
        }

        // Cache positive results; negative only on definitive misses.
        switch result {
        case .found(let product):
            await cache.store(product, for: gtin)
        case .partial:
            // Partial records are not cached: they improve when either
            // source has a better day.
            break
        case .notFound:
            await cache.storeNotFound(for: gtin)
        case .invalidCode, .failed:
            break // transient failures are never cached
        }

        events(.preparing)
        return result
    }

    // MARK: - Sources

    private struct Answers {
        var off: SourceResult?
        var usda: SourceResult?
        var timedOut = false
    }

    /// Open Food Facts first, USDA only when OFF cannot answer alone — with
    /// one exception: North-American GTINs still run both in parallel,
    /// because USDA is strong there.
    private func answerFromSources(
        gtin: String,
        events: @escaping @Sendable (BarcodeLookupStage) -> Void
    ) async -> Answers {
        let offEnabled = FeatureFlags.openFoodFactsSource
        let usdaConfigured = (usda as? USDABrandedSource)?.isConfigured ?? true
        let hedged = offEnabled && usdaConfigured && Self.isNorthAmericanGTIN(gtin)
        let box = CancelBox()
        let deadline = ContinuousClock.now.advanced(by: .seconds(9))

        return await withTaskCancellationHandler {
            let offTask: Task<SourceResult, Never>? = offEnabled
                ? Task { await self.fetchResult(from: self.openFoodFacts, gtin: gtin) }
                : nil
            if let offTask { box.add { offTask.cancel() } }

            let usdaTask: Task<SourceResult, Never>? = usdaConfigured
                ? Task { await self.fetchResult(from: self.usda, gtin: gtin) }
                : nil
            if let usdaTask { box.add { usdaTask.cancel() } }

            var answers = Answers()

            if hedged, let offTask, let usdaTask {
                events(.openFoodFacts)
                events(.usda)
                let both = await Self.awaitBoth(offTask, usdaTask, deadline: deadline)
                answers.off = both.off
                answers.usda = both.usda
                answers.timedOut = both.timedOut
            } else {
                if let offTask {
                    events(.openFoodFacts)
                    answers.off = await Self.awaitSource(offTask, deadline: deadline)
                    if answers.off == nil { answers.timedOut = true }
                }
                if let usdaTask {
                    if Self.needsUSDA(after: answers.off) {
                        events(.usda)
                        answers.usda = await Self.awaitSource(usdaTask, deadline: deadline)
                        if answers.usda == nil { answers.timedOut = true }
                    } else {
                        usdaTask.cancel()
                    }
                }
            }

            box.cancel()
            return answers
        } onCancel: {
            box.cancel()
        }
    }

    private static func isNorthAmericanGTIN(_ gtin: String) -> Bool {
        guard let prefix = gtin.first?.wholeNumberValue else { return false }
        return prefix == 0 || prefix == 1
    }

    /// USDA earns its quota only when OFF left a gap.
    private static func needsUSDA(after off: SourceResult?) -> Bool {
        guard let off else { return true }
        if off.notFound || off.isFailure { return true }
        return off.product?.isComplete != true
    }

    private static func preferredFailure(_ results: [SourceResult]) -> BarcodeLookupError {
        let failures = results.compactMap { $0.failure }
        for candidate in [BarcodeLookupError.rateLimited, .offline, .timeout, .network] {
            if failures.contains(candidate) { return candidate }
        }
        return .network
    }

    /// Awaits one source, bounded by the shared deadline. nil = no answer.
    private static func awaitSource(
        _ task: Task<SourceResult, Never>,
        deadline: ContinuousClock.Instant
    ) async -> SourceResult? {
        let remaining = ContinuousClock.now.duration(to: deadline)
        return await withTaskGroup(of: SourceResult?.self) { group in
            group.addTask { await task.value }
            group.addTask {
                if remaining > .zero {
                    try? await Task.sleep(for: remaining)
                }
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private static func awaitBoth(
        _ off: Task<SourceResult, Never>,
        _ usda: Task<SourceResult, Never>,
        deadline: ContinuousClock.Instant
    ) async -> (off: SourceResult?, usda: SourceResult?, timedOut: Bool) {
        let remaining = ContinuousClock.now.duration(to: deadline)
        return await withTaskGroup(of: (Int, SourceResult?).self) { group in
            group.addTask { (1, Optional(await off.value)) }
            group.addTask { (2, Optional(await usda.value)) }
            group.addTask {
                if remaining > .zero {
                    try? await Task.sleep(for: remaining)
                }
                return (0, nil)
            }
            var offAnswer: SourceResult?
            var usdaAnswer: SourceResult?
            var timedOut = false
            for await (index, result) in group {
                switch index {
                case 1: offAnswer = result
                case 2: usdaAnswer = result
                default: timedOut = true
                }
                if timedOut || (offAnswer != nil && usdaAnswer != nil) {
                    group.cancelAll()
                    break
                }
            }
            group.cancelAll()
            return (offAnswer, usdaAnswer, timedOut)
        }
    }

    /// Cancels the in-flight sources the moment the caller's task is cancelled.
    private final class CancelBox: @unchecked Sendable {
        private let lock = NSLock()
        private var actions: [() -> Void] = []
        private var isCancelled = false

        func add(_ action: @escaping () -> Void) {
            lock.lock()
            if isCancelled {
                lock.unlock()
                action()
                return
            }
            actions.append(action)
            lock.unlock()
        }

        func cancel() {
            lock.lock()
            isCancelled = true
            let pending = actions
            actions = []
            lock.unlock()
            for action in pending { action() }
        }
    }

    /// The user's own entry for a code, as a product record.
    func savedProduct(for code: String) -> BarcodeProduct? {
        guard let meal = BarcodeMemory.recall(code) else { return nil }
        let gtin = GTINNormalizer.canonicalGTIN13(from: code) ?? code
        return BarcodeProduct(
            gtin: gtin,
            name: meal.name,
            brand: nil,
            quantity: nil,
            servingSizeDescription: nil,
            servingQuantityGrams: meal.grams,
            per100g: BarcodeNutrition(
                kcal: meal.kcalPer100,
                proteinGrams: meal.p,
                carbohydrateGrams: meal.c,
                fatGrams: meal.f,
                fiberGrams: nil,
                saltGrams: nil,
                sodiumGrams: nil
            ),
            perServing: nil,
            source: .userSaved,
            fetchedAt: Date(),
            lastModified: nil,
            completeness: 1,
            imageURL: nil,
            servingUnit: meal.unit
        )
    }

    private func fetchResult(
        from source: BarcodeSource,
        gtin: String
    ) async -> SourceResult {
        do {
            let product = try await source.lookup(gtin)
            return .result(product)
        } catch let error as BarcodeLookupError {
            return .failure(error)
        } catch {
            return .failure(BarcodeTransportErrors.failure(for: error) ?? .network)
        }
    }

    // MARK: - Merge rules

    /// Field-by-field merge; a complete record wins over an incomplete
    /// one; ties prefer the newer last-modified.
    static func merge(_ a: BarcodeProduct?, _ b: BarcodeProduct?) -> BarcodeProduct? {
        switch (a, b) {
        case (nil, nil):
            return nil
        case (let only?, nil), (nil, let only?):
            return only
        case (let a?, let b?):
            if a.isComplete != b.isComplete {
                return a.isComplete ? a : b
            }
            if a.isComplete {
                // Both complete: prefer the more complete / newer record.
                let aModified = a.lastModified ?? .distantPast
                let bModified = b.lastModified ?? .distantPast
                let aCompleteness = a.completeness ?? 0
                let bCompleteness = b.completeness ?? 0
                if aCompleteness != bCompleteness {
                    return aCompleteness > bCompleteness ? a : b
                }
                return aModified >= bModified ? a : b
            }
            // Both incomplete: field-by-field union.
            var merged = a
            merged.brand = merged.brand ?? b.brand
            merged.quantity = merged.quantity ?? b.quantity
            merged.servingSizeDescription = merged.servingSizeDescription ?? b.servingSizeDescription
            merged.servingQuantityGrams = merged.servingQuantityGrams ?? b.servingQuantityGrams
            merged.servingUnit = merged.servingUnit ?? b.servingUnit
            if merged.packAmount == nil {
                merged.packAmount = b.packAmount
                merged.packUnit = b.packUnit
            }
            merged.per100g = BarcodeNutrition(
                kcal: merged.per100g.kcal ?? b.per100g.kcal,
                proteinGrams: merged.per100g.proteinGrams ?? b.per100g.proteinGrams,
                carbohydrateGrams: merged.per100g.carbohydrateGrams ?? b.per100g.carbohydrateGrams,
                fatGrams: merged.per100g.fatGrams ?? b.per100g.fatGrams,
                fiberGrams: merged.per100g.fiberGrams ?? b.per100g.fiberGrams,
                saltGrams: merged.per100g.saltGrams ?? b.per100g.saltGrams,
                sodiumGrams: merged.per100g.sodiumGrams ?? b.per100g.sodiumGrams
            )
            if merged.perServing == nil { merged.perServing = b.perServing }
            let aModified = a.lastModified
            let bModified = b.lastModified
            if let newest = [aModified, bModified].compactMap({ $0 }).max() {
                merged.lastModified = newest
            }
            return merged
        }
    }

    // MARK: - Result plumbing

    struct SourceResult: Sendable {
        enum Kind: Sendable, Equatable {
            case pending
            case answered
            case failure(BarcodeLookupError)
        }

        var kind: Kind = .pending
        var product: BarcodeProduct?

        var isPending: Bool { kind == .pending }
        var notFound: Bool { kind == .answered && product == nil }
        var isFailure: Bool {
            if case .failure = kind { return true }
            return false
        }
        var failure: BarcodeLookupError? {
            if case .failure(let error) = kind { return error }
            return nil
        }
        var isCompleteResult: Bool { product?.isComplete == true }

        static func result(_ product: BarcodeProduct?) -> SourceResult {
            SourceResult(kind: .answered, product: product)
        }
        static func failure(_ error: BarcodeLookupError) -> SourceResult {
            SourceResult(kind: .failure(error), product: nil)
        }
    }

    // MARK: - Concurrent deduplication

    private actor Deduplicator {
        private var inFlight: [String: Task<BarcodeLookupOutcome, Never>] = [:]

        func lookup(_ gtin: String, _ work: @escaping @Sendable () async -> BarcodeLookupOutcome) async -> BarcodeLookupOutcome {
            if let existing = inFlight[gtin] {
                return await existing.value
            }
            let task = Task { await work() }
            inFlight[gtin] = task
            // The in-flight entry always clears, cancelled or not, and a
            // cancelled caller stops the work behind it.
            defer { inFlight[gtin] = nil }
            return await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
        }
    }
}
// MARK: - Performance instrumentation

extension BarcodeLookupService {
    /// Emits the total lookup duration for the performance budgets
    /// (network p50 target < 800 ms, absolute ceiling 9 s).
    func signLookupDuration(from start: Date) {
        Self.signposter.emitEvent("lookup-total-ms", "\(Int(-start.timeIntervalSinceNow * 1000))")
    }
}
