import Foundation
import CryptoKit
import os

struct AnalysisRefinement: Sendable {
    let id: UUID
    let analysis: MealAnalysisResult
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

/// Local, permanent LRU for complete analysis view models.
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

/// Single analysis entry point. Cache and local matches return before any model call.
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
        var finalSource = "pending"
        let timestamp: Date
        let rawQueryText: String

        private enum CodingKeys: String, CodingKey {
            case cacheKeyPrefix8, cacheHit, localMatch, layer3, finalSource, timestamp, rawQueryText
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(cacheKeyPrefix8, forKey: .cacheKeyPrefix8)
            try container.encode(cacheHit, forKey: .cacheHit)
            try container.encode(localMatch, forKey: .localMatch)
            try container.encode(layer3, forKey: .layer3)
            try container.encode(finalSource, forKey: .finalSource)
            try container.encode(timestamp, forKey: .timestamp)
            try container.encode(rawQueryText, forKey: .rawQueryText)
        }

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
        UserDefaults.standard.string(forKey: routingTraceDefaultsKey)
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
    private static let offlineNote = "offline estimate — Rafe will refine when the line breathes."

    init(modelService: AIService) {
        model = ServiceBox(modelService)
    }

    var isBusyHour: Bool { model.service.isBusyHour }

    func prepareForAnalysis() {
        model.service.prepareForAnalysis()
    }

    func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
        let normalized = RootNorm.key(text)
        let key = normalized.count >= 3 ? Self.textCacheKey(normalized) : nil
        return await analyze(.text(text), key: key)
    }

    func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult {
        let digest = SHA256.hash(data: imageData).map { String(format: "%02x", $0) }.joined()
        return await analyze(.image(imageData), key: "img:" + digest)
    }

    private static func textCacheKey(_ normalizedText: String) -> String {
        SHA256.hash(data: Data(normalizedText.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func analyze(_ input: Input, key: String?) async -> MealAnalysisResult {
        let totalStart = Date()
        var route = RoutingTrace(
            cacheKeyPrefix8: key.map { String($0.prefix(8)) } ?? "skipped-short",
            timestamp: .now,
            rawQueryText: input.textValue ?? ""
        )
        defer { Self.logRouting(route) }

        let cacheStart = Date()
        if let key, let cached = MealCache.value(for: key) {
            route.cacheHit = true
            route.finalSource = "cache"
            if let requestID = cached.refinementID {
                scheduleRefinement(input, key: key, id: requestID)
            }
            Self.log(cache: Date().timeIntervalSince(cacheStart), local: 0, net: 0,
                     total: Date().timeIntervalSince(totalStart))
            return cached
        }
        let cacheTime = Date().timeIntervalSince(cacheStart)

        let localStart = Date()
        if case .text(let text) = input,
           let local = LocalPantryDB.match(text, minimumCoverage: 1.0, confidence: 0.8,
                                           note: "Estimated from familiar pantry foods — review portions and adjust what feels right.") {
            route.localMatch = LocalMatchRoute(name: local.name, score: local.score)
            route.finalSource = "local"
            let result = Self.reconcile(local.analysis)
            Self.log(cache: cacheTime, local: Date().timeIntervalSince(localStart), net: 0,
                     total: Date().timeIntervalSince(totalStart))
            return result
        }
        let localTime = Date().timeIntervalSince(localStart)

        let netStart = Date()
        let fallbackModel = Self.firstModel(for: input, service: model.service)
        do {
            let raw = try await Self.request(input, using: model.service)
            let result = Self.reconcile(raw)
            let modelRoute = Layer3Route(
                model: result.modelName ?? fallbackModel,
                httpStatus: result.modelHTTPStatus,
                ms: result.modelLatencyMilliseconds ?? Int(Date().timeIntervalSince(netStart) * 1000)
            )
            route.layer3 = modelRoute
            route.finalSource = "model"
            Self.logLayer3Invocation(modelRoute)
            if let key { MealCache.store(result, for: key) }
            Self.log(cache: cacheTime, local: localTime, net: Date().timeIntervalSince(netStart),
                     total: Date().timeIntervalSince(totalStart))
            return result
        } catch {
            let elapsed = Int(Date().timeIntervalSince(netStart) * 1000)
            if let details = error as? Layer3FailureDetails {
                let modelRoute = Layer3Route(
                    model: details.modelName,
                    httpStatus: details.httpStatus,
                    ms: details.latencyMilliseconds
                )
                route.layer3 = modelRoute
                Self.logLayer3Invocation(modelRoute)
            } else {
                let modelRoute = Layer3Route(model: fallbackModel, httpStatus: nil, ms: elapsed)
                route.layer3 = modelRoute
                Self.logLayer3Invocation(modelRoute)
            }

            let requestID = UUID()
            let localFallback = input.textValue.flatMap {
                LocalPantryDB.match($0, minimumCoverage: 0, confidence: 0.4, note: Self.offlineNote)?.analysis
            }
            var fallback = Self.reconcile(localFallback ?? Self.heuristic(for: input))
            fallback.confidence = 0.4
            fallback.summary = Self.offlineNote
            fallback.isModelGenerated = false
            fallback.refinementID = requestID
            route.finalSource = "fallback"
            if let key { scheduleRefinement(input, key: key, id: requestID) }
            Self.log(cache: cacheTime, local: localTime, net: Date().timeIntervalSince(netStart),
                     total: Date().timeIntervalSince(totalStart))
            return fallback
        }
    }

    private static func firstModel(for input: Input, service: AIService) -> String {
        guard service is GeminiAIService else { return "MockAIService" }
        return input.textValue == nil ? "gemini-2.5-flash" : "gemini-2.5-flash-lite"
    }

    private static func logLayer3Invocation(_ layer: Layer3Route) {
        let status = layer.httpStatus.map(String.init) ?? "none"
        let message = "layer3 invoked: \(layer.model) \(status) \(layer.ms)"
        logger.info("\(message, privacy: .public)")
        #if DEBUG
        print(message)
        #endif
    }

    private static func logRouting(_ trace: RoutingTrace) {
        let message = trace.prettyJSON
        UserDefaults.standard.set(message, forKey: routingTraceDefaultsKey)
        logger.info("\(message, privacy: .public)")
        #if DEBUG
        print("[AnalysisRouting] \(message)")
        #endif
        if !trace.cacheHit, trace.localMatch == nil, trace.layer3 == nil {
            let warning = "WARNING analysis completed without cache/local hit or layer3 invocation; \(message)"
            logger.warning("\(warning, privacy: .public)")
            #if DEBUG
            print(warning)
            #endif
        }
    }

    private static func request(
        _ input: Input,
        using service: AIService,
        backgroundRefine: Bool = false
    ) async throws -> MealAnalysisResult {
        if backgroundRefine, let gemini = service as? GeminiAIService {
            switch input {
            case .text(let text): return try await gemini.refineMealText(text)
            case .image(let data): return try await gemini.refineMealImage(data)
            }
        }
        switch input {
        case .text(let text): return try await service.analyzeMealText(text)
        case .image(let data): return try await service.analyzeMealImage(data)
        }
    }

    private func scheduleRefinement(_ input: Input, key: String?, id: UUID) {
        guard model.service is GeminiAIService,
              AnalysisRefinementStore.shared.begin(id) else { return }
        let serviceBox = model
        Task.detached(priority: .utility) {
            do {
                let refined = Self.reconcile(try await Self.request(input, using: serviceBox.service, backgroundRefine: true))
                if let key { MealCache.store(refined, for: key) }
                let update = AnalysisRefinement(id: id, analysis: refined)
                AnalysisRefinementStore.shared.publish(update)
            } catch {
                AnalysisRefinementStore.shared.finish(id)
                Self.logger.debug("analysis refinement failed")
            }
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
                                  summary: offlineNote, status: .analyzed, items: [item], confidence: 0.4,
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
            modelLatencyMilliseconds: analysis.modelLatencyMilliseconds
        )
    }

    /// Expands integer calorie shares into per-item macros with largest-remainder allocation.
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

/// Embedded, offline pantry index with normalized token overlap and bounded edit distance.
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

        func snapshot() -> ([Food], String?) {
            lock.lock()
            defer { lock.unlock() }
            return (remoteFoods, version)
        }

        func replace(_ foods: [Food], version: String?) {
            lock.lock()
            remoteFoods = foods
            self.version = version
            lock.unlock()
        }
    }

    private static let remoteStore = RemoteStore()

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
        "teaspoon", "tsp", "can", "glass", "g", "gram", "grams", "kg", "ml", "for", "on", "in", "و", "مع", "من", "في", "كوب", "ملعقة"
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
      {"n":"pita bread","al":["خبز","pite"],"k":275,"p":9,"c":56,"f":1},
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
      {"n":"latte","al":["لاتيه"],"k":60,"p":3,"c":5,"f":3,"piece":240}
    ]
    """#

    private static let bundledFoods: [Food] = (try? JSONDecoder().decode([Food].self, from: Data(data.utf8))) ?? []

    private static var foods: [Food] {
        var merged = bundledFoods
        for remote in remoteStore.snapshot().0 {
            let key = RootNorm.key(remote.n)
            if let index = merged.firstIndex(where: { RootNorm.key($0.n) == key }) {
                merged[index] = remote
            } else {
                merged.append(remote)
            }
        }
        return merged
    }

    static var databaseVersion: String { remoteStore.snapshot().1 ?? "bundle" }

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

    static func match(_ text: String, minimumCoverage: Double, confidence: Double, note: String) -> Match? {
        let words = tokens(in: RootNorm.key(text)).filter { !stopWords.contains($0) && !$0.allSatisfy(\.isNumber) }
        guard !words.isEmpty else { return nil }

        var candidates: [Candidate] = []
        for (order, food) in foods.enumerated() {
            var best: Candidate?
            for alias in [food.n] + food.al {
                let aliasWords = tokens(in: RootNorm.key(alias)).filter { !stopWords.contains($0) }
                guard !aliasWords.isEmpty else { continue }
                let contiguous = contiguousMatch(aliasWords, in: words)
                let indices = contiguous ?? words.indices.filter { index in
                    aliasWords.contains { tokensMatch(words[index], $0) }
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
            let context = context(for: candidate.food, in: text)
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

    private static func context(for food: Food, in text: String) -> String {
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
                return contiguousMatch(aliasWords, in: clauseWords) != nil
                    || clauseWords.contains(where: { word in aliasWords.contains { tokensMatch(word, $0) } })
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

    private static func contiguousMatch(_ alias: [String], in words: [String]) -> [Int]? {
        guard alias.count <= words.count else { return nil }
        for start in 0...(words.count - alias.count) {
            let matched = alias.indices.allSatisfy { tokensMatch(words[start + $0], alias[$0]) }
            if matched { return Array(start..<(start + alias.count)) }
        }
        return nil
    }

    private static func tokensMatch(_ lhs: String, _ rhs: String) -> Bool {
        if lhs == rhs { return true }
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

