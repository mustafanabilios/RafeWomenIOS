//
//  BarcodeSources.swift
//  RafeWomen
//
//  The source adapters behind the one BarcodeLookupService interface.
//
//  - OpenFoodFactsSource: v3 product endpoint, called directly from the
//    user's device (OFF limits are per IP — never proxy through a server).
//    DEBUG builds hit the staging host; RELEASE uses production. A custom
//    User-Agent is mandatory per OFF policy.
//  - USDABrandedSource: FoodData Central Branded search; only an exact
//    gtinUpc match is accepted, never a fuzzy name match. The data.gov
//    key comes from the Keychain (never committed, never DEMO_KEY in
//    release); the source disables itself when absent.
//  - LocalSnapshotSource: an empty Phase-2 seam behind a feature flag.
//
//  Deliberately NOT wired (adapter seams only):
//  - Edamam: its terms forbid caching beyond a few fields and require
//    attribution, which defeats the on-device cache this pipeline needs.
//  - FatSecret: OAuth client secret cannot ship inside a client app.
//

import Foundation

protocol BarcodeSource: Sendable {
    var id: BarcodeSourceID { get }
    /// nil = definitively "not found". Throws = transient failure.
    func lookup(_ gtin: String) async throws -> BarcodeProduct?
}

// MARK: - Open Food Facts

struct OpenFoodFactsSource: BarcodeSource {

    var id: BarcodeSourceID { .openFoodFacts }

    static let userAgent = {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        return "Rafe/\(version) (mustafanabilinvesting@gmail.com)"
    }()

    private let limiter: BarcodeRateLimiter
    private var session: URLSession

    /// Reads go to production in every build. The staging database lacks
    /// most real products, so it is opt-in for a DEBUG session only.
    private static var baseURL: URL {
        #if DEBUG
        if FeatureFlags.openFoodFactsStagingInDebug {
            return URL(string: "https://world.openfoodfacts.net")!
        }
        #endif
        return URL(string: "https://world.openfoodfacts.org")!
    }

    private static var usesStagingAuth: Bool {
        #if DEBUG
        return FeatureFlags.openFoodFactsStagingInDebug
        #else
        return false
        #endif
    }

    private static let fields = [
        "code", "product_name", "product_name_ar", "product_name_en",
        "generic_name", "generic_name_ar", "generic_name_en",
        "brands", "quantity", "product_quantity", "product_quantity_unit",
        "serving_size", "serving_quantity", "serving_quantity_unit",
        "nutriments", "completeness", "last_modified_t",
        "countries_tags", "image_front_small_url",
    ].joined(separator: ",")

    /// - Parameter session: a stand-in for the tests.
    init(limiter: BarcodeRateLimiter = BarcodeRateLimiter(), session: URLSession? = nil) {
        self.limiter = limiter
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        self.session = session ?? URLSession(configuration: config)
    }

    /// The library counts by address, and one address can be a whole street:
    /// a "busy" is asked once more after a moment instead of reaching her.
    private func answer(to request: URLRequest) async throws -> (Data, URLResponse) {
        let first = try await session.data(for: request)
        guard let http = first.1 as? HTTPURLResponse, [429, 503].contains(http.statusCode) else { return first }
        let asked = http.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) } ?? 1
        guard asked <= 3 else { return first }
        try await Task.sleep(for: .seconds(max(0.5, asked)))
        return try await session.data(for: request)
    }

    func lookup(_ gtin: String) async throws -> BarcodeProduct? {
        do {
            try await limiter.acquire(.openFoodFacts)
            let (data, response) = try await answer(to: Self.productRequest(gtin))
            let http = response as? HTTPURLResponse
            await limiter.recordResult(
                .openFoodFacts,
                statusCode: http?.statusCode,
                retryAfterSeconds: http?.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
            )

            switch http?.statusCode {
            case 200:
                if let decoded = Self.decode(data, gtin: gtin) { return decoded }
                // Contract fallback: if the fields parameter did not survive
                // v3, the full response is a superset of the same shape.
                let (plainData, plainResponse) = try await session.data(for: Self.productRequest(gtin, includeFields: false))
                await limiter.recordResult(
                    .openFoodFacts,
                    statusCode: (plainResponse as? HTTPURLResponse)?.statusCode,
                    retryAfterSeconds: nil
                )
                return Self.decode(plainData, gtin: gtin)
            case 404:
                return nil // definitive not-found
            case 429, 503:
                throw BarcodeLookupError.rateLimited
            default:
                throw BarcodeLookupError.network
            }
        } catch let error as BarcodeLookupError {
            throw error
        } catch is BarcodeSourceUnavailable {
            throw BarcodeLookupError.rateLimited
        } catch {
            if let failure = BarcodeTransportErrors.failure(for: error) {
                throw failure
            }
            throw CancellationError()
        }
    }

    private static func productRequest(_ gtin: String, includeFields: Bool = true) -> URLRequest {
        var url = baseURL.appendingPathComponent("api/v3/product/\(gtin)")
        if includeFields {
            url.append(queryItems: [URLQueryItem(name: "fields", value: fields)])
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if usesStagingAuth {
            request.setValue(
                "Basic \(Data("off:off".utf8).base64EncodedString())",
                forHTTPHeaderField: "Authorization"
            )
        }
        return request
    }

    // MARK: Decoding (tolerant of v3 and v2 shapes, missing fields never crash)

    static func decode(_ data: Data, gtin: String, fetchedAt: Date = Date()) -> BarcodeProduct? {
        guard let payload = try? JSONDecoder().decode(BarcodeOffResponse.self, from: data) else {
            return nil
        }
        guard payload.isFound, let product = payload.product else { return nil }

        let servingGrams = product.servingQuantity
            ?? product.servingSize.flatMap(BarcodeServingParser.grams)
        let nutrition = BarcodeQuality.sanitized(product.nutriments?.toNutrition() ?? BarcodeNutrition())
        let serving = product.nutriments?.toServingNutrition().map {
            BarcodeQuality.sanitized($0, servingGrams: servingGrams)
        }

        var record = BarcodeProduct(
            gtin: product.code ?? gtin,
            name: BarcodeProductMapper.displayName(
                name: product.productName,
                nameArabic: product.productNameArabic,
                nameEnglish: product.productNameEnglish,
                genericName: genericName(for: product),
                brand: product.brands,
                quantity: product.quantity
            ),
            brand: product.brands,
            quantity: product.quantity,
            servingSizeDescription: product.servingSize,
            servingQuantityGrams: servingGrams,
            per100g: nutrition,
            perServing: serving,
            source: .openFoodFacts,
            fetchedAt: fetchedAt,
            lastModified: product.lastModifiedT.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            completeness: product.completeness,
            imageURL: product.imageFrontSmallURL.flatMap(URL.init(string:)),
            packAmount: product.productQuantity,
            packUnit: product.productQuantityUnit,
            servingUnit: product.servingQuantityUnit
        )
        record.needsReview = BarcodeQuality.needsReview(record)
        return record
    }

    /// Generic name in the app's language, so a product with no brand name
    /// still reads as something ("biscuits with chocolate").
    private static func genericName(for product: BarcodeOffProduct) -> String? {
        if Locale.current.language.languageCode?.identifier == "ar" {
            return product.genericNameArabic ?? product.genericName ?? product.genericNameEnglish
        }
        return product.genericNameEnglish ?? product.genericName ?? product.genericNameArabic
    }
}

// MARK: - OFF response shapes (v3 "status" is a String, v2 is an Int)

struct BarcodeOffResponse: Decodable {
    struct Result: Decodable {
        var id: String?
    }

    /// v3 answers "success" (or "success_with_warnings" for a padded or
    /// normalized code), v2 answers 1. Both mean the product is there.
    enum Status: Decodable, Equatable {
        case found
        case notFound

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                self = text.lowercased().hasPrefix("success") ? .found : .notFound
            } else if let number = try? container.decode(Int.self) {
                self = number == 1 ? .found : .notFound
            } else {
                self = .notFound
            }
        }
    }

    var status: Status
    var result: Result?
    var product: BarcodeOffProduct?

    var isFound: Bool {
        if result?.id == "product_found" { return true }
        return status == .found
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(Status.self, forKey: .status) ?? .notFound
        result = try container.decodeIfPresent(Result.self, forKey: .result)
        product = try container.decodeIfPresent(BarcodeOffProduct.self, forKey: .product)
    }

    enum CodingKeys: String, CodingKey {
        case status, result, product
    }
}

struct BarcodeOffProduct: Decodable {
    var code: String?
    var productName: String?
    var productNameArabic: String?
    var productNameEnglish: String?
    var genericName: String?
    var genericNameArabic: String?
    var genericNameEnglish: String?
    var brands: String?
    var quantity: String?
    var servingSize: String?
    var servingQuantity: Double?
    var servingQuantityUnit: String?
    var productQuantity: Double?
    var productQuantityUnit: String?
    var nutriments: BarcodeOffNutriments?
    var completeness: Double?
    var lastModifiedT: Int?
    var countriesTags: [String]?
    var imageFrontSmallURL: String?

    enum CodingKeys: String, CodingKey {
        case code
        case productName = "product_name"
        case productNameArabic = "product_name_ar"
        case productNameEnglish = "product_name_en"
        case genericName = "generic_name"
        case genericNameArabic = "generic_name_ar"
        case genericNameEnglish = "generic_name_en"
        case brands, quantity
        case servingSize = "serving_size"
        case servingQuantity = "serving_quantity"
        case servingQuantityUnit = "serving_quantity_unit"
        case productQuantity = "product_quantity"
        case productQuantityUnit = "product_quantity_unit"
        case nutriments, completeness
        case lastModifiedT = "last_modified_t"
        case countriesTags = "countries_tags"
        case imageFrontSmallURL = "image_front_small_url"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Every text field is optional and never fails the record.
        code = try? container.decodeIfPresent(String.self, forKey: .code)
        productName = try? container.decodeIfPresent(String.self, forKey: .productName)
        productNameArabic = try? container.decodeIfPresent(String.self, forKey: .productNameArabic)
        productNameEnglish = try? container.decodeIfPresent(String.self, forKey: .productNameEnglish)
        genericName = try? container.decodeIfPresent(String.self, forKey: .genericName)
        genericNameArabic = try? container.decodeIfPresent(String.self, forKey: .genericNameArabic)
        genericNameEnglish = try? container.decodeIfPresent(String.self, forKey: .genericNameEnglish)
        brands = try? container.decodeIfPresent(String.self, forKey: .brands)
        quantity = try? container.decodeIfPresent(String.self, forKey: .quantity)
        servingSize = try? container.decodeIfPresent(String.self, forKey: .servingSize)
        // Numbers arrive as digits or numeric strings across OFF mirrors.
        servingQuantity = container.lossyDouble(forKey: .servingQuantity)
        servingQuantityUnit = try? container.decodeIfPresent(String.self, forKey: .servingQuantityUnit)
        productQuantity = container.lossyDouble(forKey: .productQuantity)
        productQuantityUnit = try? container.decodeIfPresent(String.self, forKey: .productQuantityUnit)
        nutriments = try? container.decodeIfPresent(BarcodeOffNutriments.self, forKey: .nutriments)
        completeness = container.lossyDouble(forKey: .completeness)
        lastModifiedT = container.lossyInt(forKey: .lastModifiedT)
        countriesTags = try? container.decodeIfPresent([String].self, forKey: .countriesTags)
        imageFrontSmallURL = try? container.decodeIfPresent(String.self, forKey: .imageFrontSmallURL)
    }
}

struct BarcodeOffNutriments: Decodable {
    var energyKcal100g: Double?
    var energyKj100g: Double?
    var energy100g: Double?
    var energyKcalServing: Double?
    var energyKjServing: Double?
    var energyServing: Double?
    var proteins100g: Double?
    var proteinsServing: Double?
    var carbs100g: Double?
    var carbsServing: Double?
    var fat100g: Double?
    var fatServing: Double?
    var fiber100g: Double?
    var fiberServing: Double?
    var salt100g: Double?
    var sodium100g: Double?

    enum CodingKeys: String, CodingKey {
        case energyKcal100g = "energy-kcal_100g"
        case energyKj100g = "energy-kj_100g"
        case energy100g = "energy_100g"
        case energyKcalServing = "energy-kcal_serving"
        case energyKjServing = "energy-kj_serving"
        case energyServing = "energy_serving"
        case proteins100g = "proteins_100g"
        case proteinsServing = "proteins_serving"
        case carbs100g = "carbohydrates_100g"
        case carbsServing = "carbohydrates_serving"
        case fat100g = "fat_100g"
        case fatServing = "fat_serving"
        case fiber100g = "fiber_100g"
        case fiberServing = "fiber_serving"
        case salt100g = "salt_100g"
        case sodium100g = "sodium_100g"
    }

    /// One malformed nutrient must never fail the whole product.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        energyKcal100g = container.lossyDouble(forKey: .energyKcal100g)
        energyKj100g = container.lossyDouble(forKey: .energyKj100g)
        energy100g = container.lossyDouble(forKey: .energy100g)
        energyKcalServing = container.lossyDouble(forKey: .energyKcalServing)
        energyKjServing = container.lossyDouble(forKey: .energyKjServing)
        energyServing = container.lossyDouble(forKey: .energyServing)
        proteins100g = container.lossyDouble(forKey: .proteins100g)
        proteinsServing = container.lossyDouble(forKey: .proteinsServing)
        carbs100g = container.lossyDouble(forKey: .carbs100g)
        carbsServing = container.lossyDouble(forKey: .carbsServing)
        fat100g = container.lossyDouble(forKey: .fat100g)
        fatServing = container.lossyDouble(forKey: .fatServing)
        fiber100g = container.lossyDouble(forKey: .fiber100g)
        fiberServing = container.lossyDouble(forKey: .fiberServing)
        salt100g = container.lossyDouble(forKey: .salt100g)
        sodium100g = container.lossyDouble(forKey: .sodium100g)
    }

    /// kJ converts to kcal ONLY when kcal is missing (÷ 4.184); the plain
    /// `energy_100g` key is always kJ.
    func toNutrition() -> BarcodeNutrition {
        var kcal = energyKcal100g
        if kcal == nil {
            if let kJ = energyKj100g {
                kcal = kJ / 4.184
            } else if let kJ = energy100g {
                kcal = kJ / 4.184
            }
        }
        return BarcodeNutrition(
            kcal: kcal,
            proteinGrams: proteins100g,
            carbohydrateGrams: carbs100g,
            fatGrams: fat100g,
            fiberGrams: fiber100g,
            saltGrams: salt100g,
            sodiumGrams: sodium100g
        )
    }

    func toServingNutrition() -> BarcodeNutrition? {
        var kcal = energyKcalServing
        if kcal == nil {
            if let kJ = energyKjServing {
                kcal = kJ / 4.184
            } else if let kJ = energyServing {
                kcal = kJ / 4.184
            }
        }
        let nutrition = BarcodeNutrition(
            kcal: kcal,
            proteinGrams: proteinsServing,
            carbohydrateGrams: carbsServing,
            fatGrams: fatServing,
            fiberGrams: fiberServing
        )
        return nutrition.isComplete || nutrition.kcal != nil ? nutrition : nil
    }
}

// MARK: - USDA FoodData Central (Branded)

struct USDABrandedSource: BarcodeSource {

    var id: BarcodeSourceID { .usdaBranded }

    private let limiter: BarcodeRateLimiter
    private var session: URLSession
    private let apiKey: String?

    init(limiter: BarcodeRateLimiter = BarcodeRateLimiter()) {
        self.limiter = limiter
        self.apiKey = ApiKeyManager.shared.get(key: "USDA_FDC_API_KEY")
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 4
        config.timeoutIntervalForResource = 8
        session = URLSession(configuration: config)
    }

    var isConfigured: Bool { apiKey != nil }

    func lookup(_ gtin: String) async throws -> BarcodeProduct? {
        guard let apiKey else { return nil } // hedge silently disabled

        try await limiter.acquire(.usda)
        var components = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/foods/search")!
        components.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "query", value: gtin),
            URLQueryItem(name: "dataType", value: "Branded"),
            URLQueryItem(name: "pageSize", value: "5"),
        ]
        var request = URLRequest(url: components.url!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        let retryAfter = (response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Retry-After")
            .flatMap { Double($0) }
        await limiter.recordResult(.usda, statusCode: status, retryAfterSeconds: retryAfter)

        switch status {
        case 200:
            return try Self.decodeExactMatch(data, gtin: gtin)
        case 404:
            return nil
        case 429:
            throw BarcodeLookupError.rateLimited
        default:
            throw BarcodeLookupError.network
        }
    }

    /// ONLY an exact gtinUpc match (compared after stripping leading
    /// zeros) is accepted. Never a fuzzy name match.
    static func decodeExactMatch(_ data: Data, gtin: String, fetchedAt: Date = Date()) throws -> BarcodeProduct? {
        let payload = try JSONDecoder().decode(BarcodeUSDAResponse.self, from: data)
        let normalized = gtin.drop { $0 == "0" }
        guard let food = payload.foods?.first(where: { food in
            food.gtinUpc?.drop { $0 == "0" } == normalized
        }) else {
            return nil
        }

        var nutrition = BarcodeNutrition()
        for nutrient in food.foodNutrients ?? [] {
            switch nutrient.nutrientName {
            case "Energy": nutrition.kcal = nutrient.value
            case "Protein": nutrition.proteinGrams = nutrient.value
            case "Carbohydrate, by difference": nutrition.carbohydrateGrams = nutrient.value
            case "Total lipid (fat)": nutrition.fatGrams = nutrient.value
            case "Fiber, total dietary": nutrition.fiberGrams = nutrient.value
            case "Sodium, Na": nutrition.sodiumGrams = nutrient.value.map { $0 / 1000 }
            default: break
            }
        }

        // Branded FDC nutrients are per 100 g; per-serving derives from
        // the serving size when the record carries one.
        nutrition = BarcodeQuality.sanitized(nutrition)
        let servingGrams = food.servingSize
        var perServing: BarcodeNutrition?
        if let servingGrams, servingGrams > 0 {
            perServing = BarcodeQuality.sanitized(
                nutrition.scaled(by: servingGrams / 100),
                servingGrams: servingGrams
            )
        }

        var record = BarcodeProduct(
            gtin: gtin,
            name: food.description ?? "Unknown product",
            brand: food.brandOwner,
            quantity: nil,
            servingSizeDescription: servingGrams.map { "\(Int($0)) g" },
            servingQuantityGrams: servingGrams,
            per100g: nutrition,
            perServing: perServing,
            source: .usdaBranded,
            fetchedAt: fetchedAt,
            lastModified: nil,
            completeness: nil,
            imageURL: nil,
            servingUnit: food.servingSizeUnit
        )
        record.needsReview = BarcodeQuality.needsReview(record)
        return record
    }
}

struct BarcodeUSDAResponse: Decodable {
    var foods: [BarcodeUSDAFood]?
}

struct BarcodeUSDAFood: Decodable {
    var fdcId: Int?
    var description: String?
    var brandOwner: String?
    var gtinUpc: String?
    var servingSize: Double?
    var servingSizeUnit: String?
    var foodNutrients: [BarcodeUSDANutrient]?
}

struct BarcodeUSDANutrient: Decodable {
    var nutrientName: String?
    var unitName: String?
    var value: Double?
}

// MARK: - Phase 2 seam (not built; flag off)

/// Regional offline snapshot source, Phase 2. Would be built from OFF's
/// daily exports (full dumps nightly + 14-day deltas) and needs a backend
/// job plus ODbL share-alike legal review. The protocol seam and flag
/// exist so the pipeline can accept it without changes later.
protocol LocalSnapshotSource: BarcodeSource {}

enum BarcodePipelineConfig {
    /// Feature flag for the Phase-2 offline snapshot. Default off.
    static let localSnapshotEnabled = false
}


// MARK: - Transport failures

/// Maps transport errors onto the pipeline's typed failures. nil means the
/// caller was cancelled, which is not a lookup failure.
enum BarcodeTransportErrors {
    static func failure(for error: Error) -> BarcodeLookupError? {
        if error is CancellationError { return nil }
        if let unavailable = error as? BarcodeSourceUnavailable {
            _ = unavailable
            return .rateLimited
        }
        guard let urlError = error as? URLError else { return .network }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return .offline
        case .timedOut:
            return .timeout
        case .cancelled:
            return nil
        default:
            return .network
        }
    }
}

// MARK: - Tolerant number decoding

/// OFF mixes numbers and numeric strings, and one bad field must never
/// fail the whole product.
extension KeyedDecodingContainer {
    func lossyDouble(forKey key: Key) -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return Double(value) }
        guard let text = try? decodeIfPresent(String.self, forKey: key) else { return nil }
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(cleaned)
    }

    func lossyInt(forKey key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        guard let value = lossyDouble(forKey: key) else { return nil }
        return Int(value.rounded())
    }
}
