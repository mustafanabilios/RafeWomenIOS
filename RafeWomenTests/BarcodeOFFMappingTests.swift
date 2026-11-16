import Foundation
import Testing
@testable import RafeWomen

/// Contract tests for the Open Food Facts mapping and the on-device label
/// parser. Every fixture is inline, so no bundle resources are needed.
struct BarcodeOFFMappingTests {

    // MARK: - OFF mapping

    @Test func bambaDecodesCompleteWithItsOwnServing() throws {
        let json = #"""
        {"status":"success","product":{"code":"7290000066318","product_name":"במבה",
        "brands":"אסם","serving_size":"1 serving (80 g)","serving_quantity":80,
        "nutriments":{"energy-kcal_100g":535,"energy-kcal_serving":428,
        "proteins_100g":17,"carbohydrates_100g":49,"fat_100g":30},
        "completeness":0.86,"last_modified_t":1700000000}}
        """#
        let product = try #require(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "7290000066318"))

        #expect(product.isComplete)
        #expect(product.per100g.kcal == 535)
        #expect(product.servingQuantityGrams == 80)
        #expect(BarcodeProductMapper.defaultPortionGrams(for: product) == 80)

        let portion = BarcodeProductMapper.nutrition(for: product, portionGrams: 40)
        #expect(abs((portion.kcal ?? 0) - 214) < 1)
    }

    @Test func paddedEan8DecodesThroughSuccessWithWarnings() throws {
        let json = #"""
        {"status":"success_with_warnings","product":{"code":"54074200",
        "product_name":"Gâteau Nouba","brands":"Nouba","serving_quantity":"17.5",
        "nutriments":{"energy-kcal_100g":508,"proteins_100g":6,
        "carbohydrates_100g":62,"fat_100g":26}}}
        """#
        let product = try #require(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "0000054074200"))

        #expect(product.per100g.kcal == 508)
        #expect(product.servingQuantityGrams == 17.5)
    }

    @Test func kilojoulesConvertOnlyWhenKcalIsMissing() throws {
        let kilojouleKey = #"""
        {"status":"success","product":{"product_name":"Juice",
        "nutriments":{"energy-kj_100g":1000}}}
        """#
        let fromKj = try #require(OpenFoodFactsSource.decode(Data(kilojouleKey.utf8), gtin: "1"))
        #expect(abs((fromKj.per100g.kcal ?? 0) - 239.0) < 0.5)

        let plainKey = #"""
        {"status":"success","product":{"product_name":"Juice",
        "nutriments":{"energy_100g":1000}}}
        """#
        let fromPlain = try #require(OpenFoodFactsSource.decode(Data(plainKey.utf8), gtin: "1"))
        #expect(abs((fromPlain.per100g.kcal ?? 0) - 239.0) < 0.5)
    }

    @Test func perServingOnlyValuesBecomePer100() throws {
        let json = #"""
        {"status":"success","product":{"product_name":"Bar","serving_quantity":30,
        "nutriments":{"energy-kcal_serving":150,"proteins_serving":3,
        "carbohydrates_serving":18,"fat_serving":7.5}}}
        """#
        let product = try #require(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "2"))
        let per100 = BarcodeProductMapper.per100Values(for: product)

        #expect(abs((per100.kcal ?? 0) - 500) < 0.5)
    }

    @Test func numericStringsAndGarbageDecodeTolerantly() throws {
        let json = #"""
        {"status":"success","product":{"product_name":"Lossy",
        "nutriments":{"energy-kcal_100g":200,"proteins_100g":"6,3","fat_100g":"n/a"}}}
        """#
        let product = try #require(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "3"))

        #expect(product.per100g.proteinGrams == 6.3)
        #expect(product.per100g.fatGrams == nil)
    }

    @Test func absurdValuesAreSanitizedAway() throws {
        let json = #"""
        {"status":"success","product":{"product_name":"Absurd",
        "nutriments":{"energy-kcal_100g":5390,"fat_100g":250}}}
        """#
        let product = try #require(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "4"))

        #expect(product.per100g.kcal == nil)
        #expect(product.per100g.fatGrams == nil)
        #expect(!product.isComplete)

        let block = BarcodeNutrition(kcal: 5390, proteinGrams: nil, carbohydrateGrams: nil, fatGrams: 250)
        let cleaned = BarcodeQuality.sanitized(block)
        #expect(cleaned.kcal == nil)
        #expect(cleaned.fatGrams == nil)
    }

    @Test func productNotFoundBodyReturnsNil() {
        let json = #"""
        {"status":"failure","result":{"id":"product_not_found"},
        "errors":[{"message":"Product not found"}]}
        """#
        #expect(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "5") == nil)
    }

    @Test func namePreferenceFollowsTheAppLanguage() {
        let arabic = BarcodeProductMapper.displayName(
            name: "Plain", nameArabic: "عربي", nameEnglish: "English",
            genericName: "Generic", brand: nil, quantity: nil, languageCode: "ar"
        )
        #expect(arabic == "عربي")

        let english = BarcodeProductMapper.displayName(
            name: "Plain", nameArabic: "عربي", nameEnglish: "English",
            genericName: "Generic", brand: nil, quantity: nil, languageCode: "en"
        )
        #expect(english == "English")

        let generic = BarcodeProductMapper.displayName(
            name: nil, nameArabic: nil, nameEnglish: nil,
            genericName: "biscuits", brand: nil, quantity: nil, languageCode: "en"
        )
        #expect(generic == "biscuits")
    }

    @Test func brandsUseTheFirstTokenAndTheSubtitleJoinsQuantity() {
        #expect(BarcodeProductMapper.primaryBrand("Ferrero, Nutella") == "Ferrero")
        #expect(BarcodeProductMapper.primaryBrand("  ,  ") == nil)

        let product = BarcodeProduct(
            gtin: "3017620422003",
            name: "Nutella",
            brand: "Ferrero, Nutella",
            quantity: "400 g",
            servingSizeDescription: nil,
            servingQuantityGrams: nil,
            per100g: BarcodeNutrition(kcal: 539),
            perServing: nil,
            source: .openFoodFacts,
            fetchedAt: .now
        )
        #expect(BarcodeProductMapper.subtitle(for: product) == "Ferrero · 400 g")
    }

    // MARK: - Label parser

    @Test func englishLabelReadsThePer100Column() {
        let parsed = NutritionLabelParser.parse(text: [
            "Nutrition Facts",
            "per 100 g",
            "Energy 2125 kJ / 508 kcal",
            "Fat 24 g",
            "of which saturates 11 g",
            "Carbohydrate 66 g",
            "of which sugars 30 g",
            "Protein 7 g",
        ])

        #expect(parsed.basis == .per100g)
        #expect(parsed.kcal == 508)
        #expect(parsed.fat == 24)
        #expect(parsed.carbs == 66)
        #expect(parsed.protein == 7)
    }

    @Test func arabicLabelReadsArabicIndicDigits() {
        let parsed = NutritionLabelParser.parse(text: [
            "القيمة الغذائية لكل ١٠٠ غ",
            "الطاقة ٥٣٥ كيلو كالوري",
            "البروتين ١٧ غ",
            "الكربوهيدرات ٤٩ غ",
            "منها سكريات ٢ غ",
            "الدهون ٣٠ غ",
            "الدهون المشبعة ٥ غ",
        ])

        #expect(parsed.basis == .per100g)
        #expect(parsed.kcal == 535)
        #expect(parsed.protein == 17)
        #expect(parsed.carbs == 49)
        #expect(parsed.fat == 30)
    }

    @Test func servingBasisWithKilojoulesOnly() {
        let parsed = NutritionLabelParser.parse(text: [
            "Serving size 30 g",
            "per serving",
            "Energy 627 kJ",
            "Protein 3 g",
            "Carbohydrates 18 g",
            "Fat 7.5 g",
        ])

        #expect(parsed.basis == .perServing)
        #expect(parsed.servingGrams == 30)
        #expect(abs((parsed.kcal ?? 0) - 150) < 1)
        #expect(parsed.protein == 3)
        #expect(parsed.carbs == 18)
        #expect(parsed.fat == 7.5)
    }

    // MARK: - Codes and memory

    @Test func nonGtinPayloadsAreRejectedBeforeAnyNetworkCall() {
        #expect(GTINNormalizer.canonicalGTIN13(from: "https://x.y") == nil)
        #expect(GTINNormalizer.canonicalGTIN13(from: "12345") == nil)
        #expect(GTINNormalizer.canonicalGTIN13(from: "4006381333931") == "4006381333931")
    }

    /// BarcodeMemory has no injectable defaults, so this test uses the test
    /// host's own store and clears it afterwards. It never touches a real
    /// device: it runs on a simulator.
    @Test func savedProductComesBackAsUserSaved() async {
        let code = "4006381333931"
        let meal = BarcodeMemory.Meal(name: "A test product", kcalPer100: 250, p: 5, c: 30, f: 12, grams: 40)
        BarcodeLookupService.shared.saveUserProduct(meal, rawCode: code)
        defer { BarcodeMemory.clear() }

        let outcome = await BarcodeLookupService.shared.lookup(code)
        guard case .found(let product) = outcome else {
            Issue.record("expected the saved product to come back from memory")
            return
        }
        #expect(product.source == .userSaved)
        #expect(product.gtin == code)
        #expect(product.per100g.kcal == 250)
    }
}
