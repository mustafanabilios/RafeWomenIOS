//
//  BarcodeScanTests.swift
//  RafeWomen
//
//  Which code counts, how much of the pack she had, and what Rafe remembers.
//

import Foundation
import Testing
@testable import RafeWomen

struct BarcodeScanTests {

    // MARK: Which code

    @Test func theCodeOfTheFoodIsTakenAndTheOthersAreLeft() {
        let website = ScannedCode.Seen(text: "https://example.com/recipes?id=123", distance: 0.01)
        let batch = ScannedCode.Seen(text: "L2026-12B", distance: 0.02)
        let food = ScannedCode.Seen(text: "4006381333931", distance: 0.3)
        #expect(ScannedCode.food(among: [website, batch, food]) == "4006381333931")
        #expect(ScannedCode.food(among: [website, batch]) == nil)
        #expect(ScannedCode.food(among: []) == nil)
    }

    @Test func ofTwoPacksTheOneInTheMiddle() {
        let edge = ScannedCode.Seen(text: "3017620422003", distance: 0.4)
        let middle = ScannedCode.Seen(text: "4006381333931", distance: 0.05)
        #expect(ScannedCode.food(among: [edge, middle]) == "4006381333931")
    }

    @Test func aQRWithTheProductNumberIsAFoodCodeToo() {
        #expect(ScannedCode.food(in: "https://id.gs1.org/01/09506000134352") == "9506000134352")
        #expect(ScannedCode.food(in: "https://brand.com/01/09506000134352/10/ABC?17=261231") == "9506000134352")
        #expect(ScannedCode.food(in: "https://brand.com/01/0950600013") == nil)
        #expect(ScannedCode.food(in: "https://shop.com/item/4006381333931") == nil)
        #expect(ScannedCode.food(in: "4006381333932") == nil)
    }

    @Test func aCartonLeadsToThePackInside() {
        // 1 061414100041 5 is the carton of 0 061414100041 8.
        #expect(GTINNormalizer.canonicalGTIN13(from: "10614141000415") == "0614141000418")
        #expect(ScannedCode.food(in: "(01)10614141000415") == "0614141000418")
        #expect(ScannedCode.food(in: "0110614141000415") == "0614141000418")
    }

    // MARK: How much

    @Test func drinksAreCountedInMl() {
        #expect(FoodMeasure(written: "33cl") == .milliliters)
        #expect(FoodMeasure(written: "1,5 L") == .milliliters)
        #expect(FoodMeasure(written: "250 مل") == .milliliters)
        #expect(FoodMeasure(written: "37,5 g") == .grams)
        #expect(FoodMeasure(written: "580 g (500 ml)") == .grams)
        #expect(FoodMeasure(written: "60p") == nil)
        #expect(FoodMeasure(written: "250") == nil)
    }

    @Test func servingsAreReadFromTheWeightNotTheCount() {
        #expect(BarcodeServingParser.grams(from: "1 cup (240 ml)") == 240)
        #expect(BarcodeServingParser.grams(from: "2 biscuits (30 g)") == 30)
        #expect(BarcodeServingParser.grams(from: "33 cl") == 330)
        #expect(BarcodeServingParser.grams(from: "33") == nil)
        #expect(BarcodeServingParser.grams(from: "2 rice cakes") == nil)
    }

    private func product(_ quantity: String?, _ amount: Double?, _ unit: String?,
                         serving: Double? = nil, servingUnit: String? = nil) -> BarcodeProduct {
        BarcodeProduct(
            gtin: "4006381333931", name: "Something", quantity: quantity, servingQuantityGrams: serving,
            per100g: BarcodeNutrition(kcal: 42, proteinGrams: 0, carbohydrateGrams: 10.6, fatGrams: 0),
            source: .openFoodFacts, fetchedAt: .now,
            packAmount: amount, packUnit: unit, servingUnit: servingUnit
        )
    }

    private func first(_ product: BarcodeProduct, usual: Double? = nil) -> BarcodePortion? {
        let choices = BarcodePortions.choices(serving: product.statedServing, pack: product.singlePack,
                                              usual: usual, measure: product.measure)
        let kind = BarcodePortions.first(among: choices, usual: usual, measure: product.measure)
        return choices.first { $0.kind == kind }
    }

    @Test func aPackForOneIsEatenWhole() {
        let bar = product("43 g", 43, "g")
        #expect(first(bar) == BarcodePortion(kind: .pack, amount: 43))
        let can = product("330 ml", 330, "ml")
        #expect(can.measure == .milliliters)
        #expect(first(can) == BarcodePortion(kind: .pack, amount: 330))
    }

    @Test func aFamilyPackIsNot() {
        #expect(first(product("750 g", 750, "g")) == BarcodePortion(kind: .hundred, amount: 100))
        #expect(product("5x84g", 420, "g").singlePack == nil)
        #expect(product("20g *24 pcs", 480, "g").singlePack == nil)
        #expect(product("x10 (350g)", 350, "g").singlePack == nil)
        // Half a litre and a half is a button, not the first guess.
        let bottle = product("750 ml", 750, "ml")
        #expect(first(bottle)?.kind == .hundred)
        #expect(BarcodePortions.choices(serving: nil, pack: bottle.singlePack, usual: nil, measure: .milliliters)
            .contains(BarcodePortion(kind: .pack, amount: 750)))
    }

    @Test func herUsualComesFirstThenTheMakersServing() {
        let can = product("330 ml", 330, "ml", serving: 250, servingUnit: "ml")
        #expect(first(can) == BarcodePortion(kind: .serving, amount: 250))
        #expect(first(can, usual: 200) == BarcodePortion(kind: .usual, amount: 200))
        #expect(first(can, usual: 100) == BarcodePortion(kind: .hundred, amount: 100))
        let kinds = BarcodePortions.choices(serving: 250, pack: 330, usual: 250, measure: .milliliters).map(\.kind)
        #expect(kinds == [.usual, .pack, .hundred])
    }

    @Test func iceCreamInMlWithAServingInGramsStaysInGrams() {
        let tub = product("500 ml", 500, "ml", serving: 66, servingUnit: "g")
        #expect(tub.measure == .grams)
        #expect(tub.singlePack == nil)
        // The library's "g" beside a serving that isn't there says nothing.
        #expect(product("330 ml", 330, "ml", servingUnit: "g").measure == .milliliters)
    }

    @Test func aBottleOfALiterAndAHalfIsNoServing() {
        let water = product("1500 ml", 1500, "ml", serving: 1500, servingUnit: "ml")
        #expect(water.statedServing == nil)
        #expect(water.measure == .milliliters)
        #expect(first(water) == BarcodePortion(kind: .hundred, amount: 100))
    }

    @Test func theLibrarysPackAndUnitsAreRead() throws {
        let json = #"""
        {"status":"success","product":{"product_name":"Cola","quantity":"33 cl","product_quantity":"330",
        "product_quantity_unit":"ml","serving_quantity":330,"serving_quantity_unit":"ml",
        "nutriments":{"energy-kcal_100g":42}}}
        """#
        let cola = try #require(OpenFoodFactsSource.decode(Data(json.utf8), gtin: "5"))
        #expect(cola.measure == .milliliters)
        #expect(cola.singlePack == 330)
        #expect(cola.hasCalories && !cola.isComplete)
        #expect(cola.missingMacros == ["protein", "carbs", "fat"])
        #expect(BarcodeProductMapper.foodItem(from: cola, portionGrams: 330).portionDescription == "330 ml")
    }

    @Test func productsKeptBeforePacksExistedStillOpen() throws {
        let old = #"""
        {"gtin":"1","name":"Old","per100g":{"kcal":10},"source":"open_food_facts","fetchedAt":0,"needsReview":false,
        "quantity":"1 L"}
        """#
        let product = try JSONDecoder().decode(BarcodeProduct.self, from: Data(old.utf8))
        #expect(product.packAmount == nil)
        #expect(product.measure == .milliliters)
        let meal = try JSONDecoder().decode(
            BarcodeMemory.Meal.self, from: Data(#"{"name":"a","kcalPer100":1,"p":0,"c":0,"f":0,"grams":30}"#.utf8))
        #expect(meal.unit == nil)
    }

    // MARK: What is remembered

    private func bar(_ grams: Double) -> MealDraft {
        BarcodeProduct(
            gtin: "4006381333931", name: "Bar 45 g",
            per100g: BarcodeNutrition(kcal: 500, proteinGrams: 10, carbohydrateGrams: 50, fatGrams: 28),
            source: .openFoodFacts, fetchedAt: .now
        ).makeDraft(portionGrams: grams, mealType: .snack)
    }

    @Test func aSizeInTheNameIsNotHerAmount() {
        let meal = bar(20).barcodeMeal
        #expect(abs(meal.kcalPer100 - 500) < 0.01)
        #expect(meal.grams == 20)
        #expect(meal.unit == "g")
    }

    @Test func twoServingsDontDoubleTheNumbers() {
        var draft = bar(20)
        // What the review page saves for "2 servings".
        draft.calories *= 2
        draft.proteinGrams *= 2
        draft.servingMultiplier = 2
        let meal = draft.barcodeMeal
        #expect(abs(meal.kcalPer100 - 500) < 0.01)
        #expect(abs(meal.p - 10) < 0.01)
        #expect(meal.grams == 40)
    }

    @Test func anAmountChangedOnTheReviewPageIsTheOneRemembered() {
        var draft = bar(20)
        draft.items[0].portionDescription = "40 g"
        draft.calories = 200
        let meal = draft.barcodeMeal
        #expect(abs(meal.kcalPer100 - 500) < 0.01)
        #expect(meal.grams == 40)
    }

    @Test func anImpossibleMemoryIsLookedUpAgain() {
        var meal = BarcodeMemory.Meal(name: "Bar", kcalPer100: 1000, p: 20, c: 100, f: 56, grams: 20)
        #expect(!meal.isPossible)
        meal.kcalPer100 = 500
        #expect(!meal.isPossible)
        (meal.p, meal.c, meal.f) = (10, 50, 28)
        #expect(meal.isPossible)
    }

    // MARK: Asking the library

    @Test func aBusyLibraryIsAskedOnceMore() async throws {
        let found = #"{"status":"success","product":{"product_name":"Bread","nutriments":{"energy-kcal_100g":250}}}"#
        let session = Library.session([(429, "{}"), (200, found)])
        let bread = try await OpenFoodFactsSource(session: session).lookup("4006381333931")
        #expect(bread?.name == "Bread")
        #expect(Library.asked == 2)
    }

    @Test func aShortCodeIsFoundAgainOnThePhone() async {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let cache = BarcodeCache(directory: folder)
        var wafer = product("17 g", 17, "g")
        wafer.gtin = "54074200"
        await cache.store(wafer, for: "0000054074200")
        guard case .fresh(let again)? = await cache.snapshot(for: "0000054074200") else {
            Issue.record("the product should be on the phone")
            return
        }
        #expect(again.gtin == "54074200")
    }
}

/// The food library, as far as a test needs it: answers in the order given.
private final class Library: URLProtocol {
    nonisolated(unsafe) private static var answers: [(Int, String)] = []
    nonisolated(unsafe) private(set) static var asked = 0
    private static let lock = NSLock()

    static func session(_ answers: [(Int, String)]) -> URLSession {
        lock.withLock {
            self.answers = answers
            asked = 0
        }
        let setup = URLSessionConfiguration.ephemeral
        setup.protocolClasses = [Library.self]
        return URLSession(configuration: setup)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let (status, body) = Library.lock.withLock { () -> (Int, String) in
            Library.asked += 1
            return Library.answers.isEmpty ? (500, "") : Library.answers.removeFirst()
        }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
