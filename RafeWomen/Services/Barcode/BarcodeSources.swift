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
        return "Rafe/\(version) (support@rafeapp.example)"
    }()

    private let limiter: BarcodeRateLimiter
    private var session: URLSession

    #if DEBUG
    private let baseURL = URL(string: "https://world.openfoodfacts.net")!
    private let stagingCredentials = "off:off" // staging host, auth off/off
    #else
    private let baseURL = URL(string: "https://world.openfoodfacts.org")!
    #endif

    private static let fields = [
        "code", "product_name", "product_name_ar", "product_name_en",
        "brands", "quantity", "serving_size", "serving_quantity",
        "nutriments", "completeness", "last_modified_t",
        "countries_tags", "image_front_small_url",
    ].joined(separator: ",")

    init(limiter: BarcodeRateLimiter = BarcodeRateLimiter()) {
        self.limiter = limiter
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 4 // fast path
        config.timeoutIntervalForResource = 8 // absolute
        session = URLSession(configuration: config)
    }

    func lookup(_ gtin: String) async throws -> BarcodeProduct? {
        try await limiter.acquire(.openFoodFacts)
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v3/product/\(gtin)"))
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.url?.append(queryItems: [URLQueryItem(name: "fields", value: Self.fields)])
        #if DEBUG
        request.setValue(
            "Basic \(Data("off:off".utf8).base64EncodedString())",
            forHTTPHeaderField: "Authorization"
        )
        #endif

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        let retryAfter = (response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Retry-After")
            .flatMap { Double($0) }
        await limiter.recordResult(.openFoodFacts, statusCode: status, retryAfterSeconds: retryAfter)

        switch status {
        case 200:
            let decoded = Self.decode(data, gtin: gtin)
            if decoded == nil {
                // Contract fallback: if the fields parameter did not
                // survive v3 (older mirrors reject it), retry once without
                // it — the full response is a superset of v2's product
                // shape and the same tolerant decoder handles both.
                var plain = URLRequest(url: baseURL.appendingPathComponent("api/v3/product/\(gtin)"))
                plain.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
                #if DEBUG
                plain.setValue(
                    "Basic \(Data("off:off".utf8).base64EncodedString())",
                    forHTTPHeaderField: "Authorization"
                )
                #endif
                let (plainData, plainResponse) = try await session.data(for: plain)
                await limiter.recordResult(
                    .openFoodFacts,
                    statusCode: (plainResponse as? HTTPURLResponse)?.statusCode,
                    retryAfterSeconds: nil
                )
                return Self.decode(plainData, gtin: gtin)
            }
            return decoded
        case 404:
            return nil // definitive not-found
        case 503:
            throw BarcodeLookupError.rateLimited
        default:
            throw BarcodeLookupError.network
        }
    }

    // MARK: Decoding (tolerant of v3 and v2 shapes, missing fields never crash)

    static func decode(_ data: Data, gtin: String, fetchedAt: Date = Date()) -> BarcodeProduct? {
        guard let payload = try? JSONDecoder().decode(BarcodeOffResponse.self, from: data) else {
            return nil
        }
        guard payload.isFound, let product = payload.product else { return nil }

        let nutrition = product.nutriments?.toNutrition() ?? BarcodeNutrition()
        let servingGrams = product.servingQuantity
            ?? product.servingSize.flatMap(BarcodeServingParser.grams)

        var record = BarcodeProduct(
            gtin: product.code ?? gtin,
            name: BarcodeProductMapper.displayName(
                name: product.productName,
                nameArabic: product.productNameArabic,
                brand: product.brands,
                quantity: product.quantity
            ),
            brand: product.brands,
            quantity: product.quantity,
            servingSizeDescription: product.servingSize,
            servingQuantityGrams: servingGrams,
            per100g: nutrition,
            perServing: product.nutriments?.toServingNutrition(),
            source: .openFoodFacts,
            fetchedAt: fetchedAt,
            lastModified: product.lastModifiedT.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            completeness: product.completeness,
            imageURL: product.imageFrontSmallURL.flatMap(URL.init(string:))
        )
        record.needsReview = BarcodeQuality.needsReview(record)
        return record
    }
}

// MARK: - OFF response shapes (v3 "status" is a String, v2 is an Int)

struct BarcodeOffResponse: Decodable {
    enum Status: Decodable {
        case found
        case notFound

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                self = text.lowercased() == "success" ? .found : .notFound
            } else if let number = try? container.decode(Int.self) {
                self = number == 1 ? .found : .notFound
            } else {
                self = .notFound
            }
        }
    }

    var status: Status
    var product: BarcodeOffProduct?

    var isFound: Bool { status == .found }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(Status.self, forKey: .status) ?? .notFound
        product = try container.decodeIfPresent(BarcodeOffProduct.self, forKey: .product)
    }

    enum CodingKeys: String, CodingKey {
        case status, product
    }
}

struct BarcodeOffProduct: Decodable {
    var code: String?
    var productName: String?
    var productNameArabic: String?
    var productNameEnglish: String?
    var brands: String?
    var quantity: String?
    var servingSize: String?
    var servingQuantity: Double?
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
        case brands, quantity
        case servingSize = "serving_size"
        case servingQuantity = "serving_quantity"
        case nutriments, completeness
        case lastModifiedT = "last_modified_t"
        case countriesTags = "countries_tags"
        case imageFrontSmallURL = "image_front_small_url"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try container.decodeIfPresent(String.self, forKey: .code)
        productName = try container.decodeIfPresent(String.self, forKey: .productName)
        productNameArabic = try container.decodeIfPresent(String.self, forKey: .productNameArabic)
        productNameEnglish = try container.decodeIfPresent(String.self, forKey: .productNameEnglish)
        brands = try container.decodeIfPresent(String.self, forKey: .brands)
        quantity = try container.decodeIfPresent(String.self, forKey: .quantity)
        servingSize = try container.decodeIfPresent(String.self, forKey: .servingSize)
        // serving_quantity arrives as number OR numeric string across
        // OFF mirrors; never crash on either.
        if let value = try? container.decodeIfPresent(Double.self, forKey: .servingQuantity) {
            servingQuantity = value
        } else if let text = try? container.decodeIfPresent(String.self, forKey: .servingQuantity) {
            servingQuantity = Double(text)
        }
        nutriments = try container.decodeIfPresent(BarcodeOffNutriments.self, forKey: .nutriments)
        completeness = try container.decodeIfPresent(Double.self, forKey: .completeness)
        lastModifiedT = try container.decodeIfPresent(Int.self, forKey: .lastModifiedT)
        countriesTags = try container.decodeIfPresent([String].self, forKey: .countriesTags)
        imageFrontSmallURL = try container.decodeIfPresent(String.self, forKey: .imageFrontSmallURL)
    }
}

struct BarcodeOffNutriments: Decodable {
    var energyKcal100g: Double?
    var energy100g: Double?
    var energyKcalServing: Double?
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
        case energy100g = "energy_100g"
        case energyKcalServing = "energy-kcal_serving"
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

    /// kJ converts to kcal ONLY when kcal is missing (÷ 4.184).
    func toNutrition() -> BarcodeNutrition {
        var kcal = energyKcal100g
        if kcal == nil, let kJ = energy100g {
            kcal = kJ / 4.184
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
        if kcal == nil, let kJ = energyServing {
            kcal = kJ / 4.184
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
        let servingGrams = food.servingSize
        var perServing: BarcodeNutrition?
        if let servingGrams, servingGrams > 0 {
            perServing = nutrition.scaled(by: servingGrams / 100)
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
            imageURL: nil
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
