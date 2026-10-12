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

import Foundation
import os.signpost

final class BarcodeLookupService: Sendable {

    private let cache: BarcodeCache
    private let limiter: BarcodeRateLimiter
    private let openFoodFacts: BarcodeSource
    private let usda: BarcodeSource
    private let dedupe: Deduplicator

    static let signposter = OSSignposter(subsystem: "com.rafe.barcode", category: "lookup")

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
        guard let gtin = GTINNormalizer.canonicalGTIN13(from: rawCode) else {
            return .invalidCode
        }
        // Deduplicate concurrent lookups of the same code.
        return await dedupe.lookup(gtin) {
            await self.performLookup(gtin, events: events)
        }
    }

    // MARK: - Pipeline

    private func performLookup(
        _ gtin: String,
        events: @escaping @Sendable (BarcodeLookupStage) -> Void
    ) async -> BarcodeLookupOutcome {
        let state = Self.signposter.beginInterval("lookup")
        defer { Self.signposter.endInterval("lookup", state) }

        // L1 + L2.
        if let snapshot = await cache.snapshot(for: gtin) {
            switch snapshot {
            case .fresh(let product):
                events(.cache)
                return .found(product)
            case .stale(let product):
                // Stale-while-revalidate: answer instantly, refresh quietly.
                events(.cache)
                Task.detached(priority: .utility) {
                    let refreshed = try? await self.openFoodFacts.lookup(gtin)
                    if let product = refreshed {
                        await self.cache.store(product)
                    }
                }
                return .found(product)
            case .notFound:
                events(.cache)
                return .notFound
            }
        }

        // Network race: OFF starts immediately; USDA hedges 500 ms later
        // (or immediately for the North-American EAN prefix heuristic).
        events(.openFoodFacts)
        let usAmericanPrefix = gtin.prefix(1).first?.wholeNumberValue.map { $0 <= 1 } == true
        let usdaConfigured = (usda as? USDABrandedSource)?.isConfigured ?? true

        let offTask = Task { await fetchResult(from: openFoodFacts, gtin: gtin) }
        let usdaTask = Task {
            if !usAmericanPrefix {
                try? await Task.sleep(for: .milliseconds(500))
            }
            guard usdaConfigured else { return BarcodeLookupService.SourceResult.failure(.network) }
            events(.usda)
            return await fetchResult(from: usda, gtin: gtin)
        }

        // Wait until both sources answered, a complete record arrived
        // and the hedge had its chance, or 8 s absolute ceiling.
        let (offResult, usdaResult, timedOut) = await withTaskGroup(
            of: (Int, BarcodeLookupService.SourceResult).self,
            returning: (BarcodeLookupService.SourceResult, BarcodeLookupService.SourceResult, Bool).self
        ) { group in
            group.addTask { (1, await offTask.value) }
            group.addTask { (2, await usdaTask.value) }
            group.addTask {
                try? await Task.sleep(for: .seconds(8))
                return (0, BarcodeLookupService.SourceResult.failure(.timeout))
            }
            var off = BarcodeLookupService.SourceResult.failure(.network)
            var usda = BarcodeLookupService.SourceResult.failure(.network)
            var timedOut = false
            for await (index, result) in group {
                switch index {
                case 1: off = result
                case 2: usda = result
                default: timedOut = true
                }
                let completeAndDone = off.isCompleteResult && !usda.isPending
                if timedOut || (!off.isPending && !usda.isPending) || completeAndDone {
                    group.cancelAll()
                    break
                }
            }
            group.cancelAll()
            return (off, usda, timedOut)
        }

        offTask.cancel()
        usdaTask.cancel()

        let merged = Self.merge(offResult.product, usdaResult.product)
        let result: BarcodeLookupOutcome
        switch merged {
        case .some(let product) where product.isComplete:
            result = .found(product)
        case .some(let product):
            result = .partial(name: product.name, brand: product.brand)
        case .none:
            // Definitive not-found only when a source actually answered
            // "no product"; transient failures never look like misses.
            if offResult.isFailure, usdaResult.product == nil, !usdaResult.notFound {
                result = .failed(offResult.failure ?? .network)
            } else if usdaResult.isFailure, offResult.product == nil, !offResult.notFound {
                result = .failed(usdaResult.failure ?? .network)
            } else if timedOut, offResult.isPending || usdaResult.isPending {
                result = .failed(.timeout)
            } else {
                result = .notFound
            }
        }

        // Cache positive results; negative only on definitive misses.
        switch result {
        case .found(let product):
            await cache.store(product)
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
            return .failure(.network)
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
            let outcome = await task.value
            inFlight[gtin] = nil
            return outcome
        }
    }
}
// MARK: - Performance instrumentation

extension BarcodeLookupService {
    /// Emits the total lookup duration for the performance budgets
    /// (network p50 target < 800 ms, absolute ceiling 8 s).
    func signLookupDuration(from start: Date) {
        Self.signposter.emitEvent("lookup-total-ms", "\(Int(-start.timeIntervalSinceNow * 1000))")
    }
}
