//
//  BarcodeServiceTests.swift
//  RafeWomen
//
//  Launch-run suite for the barcode pipeline (this environment has no
//  standalone test bundle, so suites run on debug launches and report —
//  never assert fatally). Covers GTIN normalization, cache TTLs, the
//  token bucket, merge rules, serving parsing, the sanity check, and
//  contract decoding against recorded JSON fixtures (offline).
//

import Foundation

enum BarcodeServiceTests {

    /// Mutable clock box so cache TTLs can be exercised without waiting.
    private final class ClockBox: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    /// Lock-guarded failure collector shared across concurrent tasks.
    private final class FailureBox: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [String] = []

        func append(_ name: String) {
            lock.lock()
            list.append(name)
            lock.unlock()
        }

        var all: [String] {
            lock.lock()
            defer { lock.unlock() }
            return list
        }
    }

    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        // MARK: GTIN normalization

        expect(GTINNormalizer.canonicalGTIN13(from: "3017620422003") == "3017620422003", "GTIN: valid EAN-13")
        expect(GTINNormalizer.canonicalGTIN13(from: "3017620422004") == nil, "GTIN: invalid check digit rejected")
        expect(GTINNormalizer.canonicalGTIN13(from: "3 0176 2042 2003") == "3017620422003", "GTIN: whitespace tolerated")
        expect(GTINNormalizer.canonicalGTIN13(from: "041622393109") == "0041622393109", "GTIN: UPC-A -> GTIN-13")
        expect(GTINNormalizer.canonicalGTIN13(from: "036000291452") == "0036000291452", "GTIN: UPC-A 2")
        expect(GTINNormalizer.canonicalGTIN13(from: "01234558") == "0012345000058", "GTIN: UPC-E expansion")
        expect(GTINNormalizer.canonicalGTIN13(from: "12345678") == nil, "GTIN: bad UPC-E rejected")
        expect(GTINNormalizer.canonicalGTIN13(from: "73513537") == "0000073513537", "GTIN: EAN-8 padded")
        expect(GTINNormalizer.canonicalGTIN13(from: "10360002914521") == "036000291452", "GTIN: GTIN-14 indicator dropped")
        expect(GTINNormalizer.canonicalGTIN13(from: "abc123") == nil, "GTIN: letters rejected")
        expect(GTINNormalizer.canonicalGTIN13(from: "30176204220034") == nil, "GTIN: wrong length rejected")

        // MARK: Cache TTLs

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let clock = ClockBox(Date(timeIntervalSince1970: 1_700_000_000))
        let cache = BarcodeCache(directory: dir, clock: { clock.now })

        let product = BarcodeProduct(
            gtin: "1",
            name: "Test",
            brand: nil, quantity: nil, servingSizeDescription: nil, servingQuantityGrams: nil,
            per100g: BarcodeNutrition(kcal: 100, proteinGrams: 1, carbohydrateGrams: 2, fatGrams: 3),
            perServing: nil, source: .openFoodFacts, fetchedAt: clock.now
        )

        let cacheFailures = runAsync { report in
            await cache.store(product)
            if case .fresh = await cache.snapshot(for: "1") {} else { report("cache: fresh hit") }

            clock.now = clock.now.addingTimeInterval(8 * 24 * 3600)
            if case .stale = await cache.snapshot(for: "1") {} else { report("cache: stale after 8d") }

            clock.now = clock.now.addingTimeInterval(40 * 24 * 3600)
            if await cache.snapshot(for: "1") != nil { report("cache: expired after 40d") }

            await cache.storeNotFound(for: "2")
            if case .notFound = await cache.snapshot(for: "2") {} else { report("cache: negative hit") }

            clock.now = clock.now.addingTimeInterval(25 * 3600)
            if await cache.snapshot(for: "2") != nil { report("cache: negative TTL 24h") }
        }
        failures.append(contentsOf: cacheFailures)

        // MARK: Token bucket (bounded acquisition) + circuit breaker

        let limiter = BarcodeRateLimiter()
        let limiterFailures = runAsync { report in
            // Burst of 3 goes through immediately.
            for _ in 0..<3 {
                do { try await limiter.acquire(.openFoodFacts) } catch { report("bucket: burst") }
            }
            // A 4th request inside the window is refused by the bounded
            // wait (3 s cap) — no hang, no unlimited drain.
            let start = Date()
            let refused = (try? await limiter.acquire(.openFoodFacts)) == nil
            let elapsed = Date().timeIntervalSince(start)
            if !refused || elapsed < 2 { report("bucket: bounded wait") }

            // Circuit breaker: 3 failures open the source.
            await limiter.recordResult(.openFoodFacts, statusCode: 503, retryAfterSeconds: nil)
            await limiter.recordResult(.openFoodFacts, statusCode: 503, retryAfterSeconds: nil)
            await limiter.recordResult(.openFoodFacts, statusCode: 503, retryAfterSeconds: nil)
            let breakerOpen = (try? await limiter.acquire(.openFoodFacts)) == nil
            if !breakerOpen { report("breaker: opens after 3 failures") }

            // Success resets it.
            await limiter.recordResult(.openFoodFacts, statusCode: 200, retryAfterSeconds: nil)
        }
        failures.append(contentsOf: limiterFailures)

        // MARK: Merge rules

        let complete = product
        let incomplete = BarcodeProduct(
            gtin: "1", name: "Test2", brand: "Brand B",
            quantity: nil, servingSizeDescription: nil, servingQuantityGrams: nil,
            per100g: BarcodeNutrition(kcal: nil, proteinGrams: 1, carbohydrateGrams: nil, fatGrams: nil),
            perServing: nil, source: .usdaBranded, fetchedAt: clock.now,
            lastModified: Date(timeIntervalSince1970: 1_700_001_000)
        )
        let merged = BarcodeLookupService.merge(complete, incomplete)
        expect(merged?.per100g.kcal == 100, "merge: complete record wins")

        let merged2 = BarcodeLookupService.merge(incomplete, nil)
        expect(merged2?.brand == "Brand B", "merge: single record passthrough")

        let union = BarcodeLookupService.merge(
            BarcodeProduct(
                gtin: "x", name: "A", brand: nil, quantity: nil,
                servingSizeDescription: nil, servingQuantityGrams: nil,
                per100g: BarcodeNutrition(kcal: 10, proteinGrams: nil, carbohydrateGrams: nil, fatGrams: nil),
                perServing: nil, source: .openFoodFacts, fetchedAt: clock.now
            ),
            BarcodeProduct(
                gtin: "x", name: "A", brand: "B", quantity: nil,
                servingSizeDescription: nil, servingQuantityGrams: nil,
                per100g: BarcodeNutrition(kcal: nil, proteinGrams: 2, carbohydrateGrams: nil, fatGrams: nil),
                perServing: nil, source: .usdaBranded, fetchedAt: clock.now
            )
        )
        expect(union?.per100g.kcal == 10 && union?.per100g.proteinGrams == 2 && union?.brand == "B",
               "merge: incomplete field-by-field union")

        // MARK: Serving parsing

        expect(BarcodeServingParser.grams(from: "30 g") == 30, "serving: 30 g")
        expect(BarcodeServingParser.parse("15g")?.amount == 15, "serving: no space")
        expect(BarcodeServingParser.grams(from: "half a glass") == nil, "serving: words rejected")

        // MARK: Sanity check (never blocks, only flags)

        let sane = BarcodeProduct(
            gtin: "s", name: "Sane", brand: nil, quantity: nil, servingSizeDescription: nil, servingQuantityGrams: nil,
            per100g: BarcodeNutrition(kcal: 100, proteinGrams: 5, carbohydrateGrams: 10, fatGrams: 4),
            perServing: nil, source: .openFoodFacts, fetchedAt: clock.now
        )
        expect(!BarcodeQuality.needsReview(sane), "sanity: balanced record passes")

        let inflated = BarcodeProduct(
            gtin: "i", name: "Inflated", brand: nil, quantity: nil, servingSizeDescription: nil, servingQuantityGrams: nil,
            per100g: BarcodeNutrition(kcal: 500, proteinGrams: 0, carbohydrateGrams: 0, fatGrams: 0),
            perServing: nil, source: .openFoodFacts, fetchedAt: clock.now
        )
        expect(BarcodeQuality.needsReview(inflated), "sanity: kcal far from 4P+4C+9F flagged")

        let tooDense = BarcodeProduct(
            gtin: "d", name: "Dense", brand: nil, quantity: nil, servingSizeDescription: nil, servingQuantityGrams: nil,
            per100g: BarcodeNutrition(kcal: 950, proteinGrams: 0, carbohydrateGrams: 0, fatGrams: 100),
            perServing: nil, source: .openFoodFacts, fetchedAt: clock.now
        )
        expect(BarcodeQuality.needsReview(tooDense), "sanity: >900 kcal/100g flagged")

        // MARK: Contract decoding — recorded fixtures (offline)

        let offFound = """
        {"status":"success","product":{"code":"3017620422003","product_name":"Nutella",
        "product_name_ar":"نوتيلا","brands":"Ferrero","quantity":"400 g","serving_size":"15 g",
        "serving_quantity":15,"nutriments":{"energy-kcal_100g":539,"proteins_100g":6.3,
        "carbohydrates_100g":57.5,"fat_100g":30.9,"fiber_100g":3.4},
        "completeness":0.87,"last_modified_t":1700000000,
        "countries_tags":["en:france"],"image_front_small_url":"https://images.openfoodfacts.org/x.jpg"}}
        """
        let offFoundProduct = OpenFoodFactsSource.decode(Data(offFound.utf8), gtin: "3017620422003")
        expect(offFoundProduct?.name == "Nutella", "contract OFF v3: name")
        expect(offFoundProduct?.per100g.kcal == 539, "contract OFF v3: kcal")
        expect(offFoundProduct?.isComplete == true, "contract OFF v3: complete")
        expect(offFoundProduct?.servingQuantityGrams == 15, "contract OFF v3: serving quantity")

        let offNotFound = #"{"status":"not_found"}"#
        expect(OpenFoodFactsSource.decode(Data(offNotFound.utf8), gtin: "1") == nil, "contract OFF v3: not found")

        let offV2Shape = #"{"status":1,"product":{"product_name":"Legacy","nutriments":{"energy_100g":1000}}}"#
        let offV2 = OpenFoodFactsSource.decode(Data(offV2Shape.utf8), gtin: "2")
        expect(abs((offV2?.per100g.kcal ?? 0) - 239) < 1, "contract OFF v2: kJ converted only when kcal missing")

        let offPartial = #"{"status":"success","product":{"product_name":"Partial","brands":"BrandX","nutriments":{"fat_100g":10}}}"#
        let offPartialProduct = OpenFoodFactsSource.decode(Data(offPartial.utf8), gtin: "3")
        expect(offPartialProduct != nil && offPartialProduct?.isComplete == false, "contract OFF v3: partial kept incomplete")

        let usdaMatch = """
        {"foods":[{"fdcId":1,"description":"NUTELLA","brandOwner":"FERRERO",
        "gtinUpc":"003017620422003","servingSize":37,"servingSizeUnit":"g",
        "foodNutrients":[{"nutrientName":"Energy","unitName":"KCAL","value":539},
        {"nutrientName":"Protein","unitName":"G","value":6.3},
        {"nutrientName":"Carbohydrate, by difference","unitName":"G","value":57.5},
        {"nutrientName":"Total lipid (fat)","unitName":"G","value":30.9},
        {"nutrientName":"Fiber, total dietary","unitName":"G","value":3.4}]}]}
        """
        let usdaProduct = try? USDABrandedSource.decodeExactMatch(Data(usdaMatch.utf8), gtin: "003017620422003")
        expect(usdaProduct?.brand == "FERRERO", "contract USDA: exact gtinUpc match accepted")
        expect(usdaProduct?.per100g.kcal == 539, "contract USDA: nutrients")

        let usdaFuzzy = """
        {"foods":[{"fdcId":2,"description":"NUTELLA SOMETHING ELSE","brandOwner":"OTHER",
        "gtinUpc":"0999999999999","foodNutrients":[]}]}
        """
        let usdaFuzzyProduct = try? USDABrandedSource.decodeExactMatch(Data(usdaFuzzy.utf8), gtin: "003017620422003")
        expect(usdaFuzzyProduct == nil, "contract USDA: fuzzy match rejected")

        let usdaEmpty = #"{"foods":[]}"#
        let usdaEmptyProduct = try? USDABrandedSource.decodeExactMatch(Data(usdaEmpty.utf8), gtin: "1")
        expect(usdaEmptyProduct == nil, "contract USDA: no match")

        // MARK: Draft mapping (through the app's existing draft init)

        if let offFoundProduct {
            let draft = offFoundProduct.makeDraft(portionGrams: 15, mealType: .snack)
            expect(abs(draft.calories - 80.85) < 1, "draft: per-serving 15 g kcal scaled")
            expect(draft.mealType == .snack, "draft: meal type applied")
            expect(draft.analysisStatus == .notAnalyzed, "draft: never presented as verified")
        } else {
            failures.append("draft: product missing")
        }

        if failures.isEmpty {
            #if DEBUG
            print("✅ BarcodeServiceTests: all passed")
            #endif
        } else {
            #if DEBUG
            print("⚠️ BarcodeServiceTests failures: \(failures.joined(separator: "; "))")
            #endif
        }
        return failures
    }

    /// Blocking helper so launch-run tests can await actor methods.
    /// The body is detached on purpose: a plain `Task {}` would inherit
    /// the caller's actor, and `group.wait()` blocking that same actor
    /// would deadlock the launch path (the app would hang before its
    /// first frame and be killed).
    private static func runAsync(
        _ body: @escaping @Sendable (_ report: (String) -> Void) async -> Void
    ) -> [String] {
        let group = DispatchGroup()
        let box = FailureBox()
        group.enter()
        Task.detached(priority: .utility) {
            await body { box.append($0) }
            group.leave()
        }
        group.wait()
        return box.all
    }
}