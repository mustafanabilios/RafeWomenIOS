//
//  FoodAmountTests.swift
//  RafeWomen
//

import Foundation
import Testing
@testable import RafeWomen

struct FoodAmountTests {

    private func reads(_ text: String?, _ value: Double, _ kind: FoodAmount.Kind) -> Bool {
        let amount = FoodAmount(text)
        return abs(amount.value - value) < 0.001 && amount.kind == kind
    }

    @Test func readsTheAmountsPeopleWrite() {
        #expect(reads("150 g", 150, .measured))
        #expect(reads("٣٠٠ جرام", 300, .measured))
        #expect(reads("330 ml", 330, .measured))
        #expect(reads("2 eggs", 2, .counted))
        #expect(reads("½ cup, cooked", 0.5, .counted))
        #expect(reads("1½ cups", 1.5, .counted))
        #expect(reads("1/2 cup", 0.5, .counted))
        #expect(reads("1 1/2 cups", 1.5, .counted))
        #expect(reads("0.5 رغيف", 0.5, .counted))
        #expect(reads("1 can (330 ml)", 1, .counted))
        #expect(reads("a handful", 1, .times))
        #expect(reads("2-3 pieces", 1, .times))
        #expect(reads(nil, 1, .times))
    }

    @Test func writesThemTheSameWay() {
        #expect(FoodAmount("150 g").text == "150 g")
        #expect(FoodAmount("0.5 cup").text == "½ cup")
        #expect(FoodAmount("a handful").text == "a handful")
        #expect(FoodAmount(nil).text == "×1")
        #expect(FoodAmount("2 eggs").times(1.5).text == "3 eggs")
    }

    @Test func stepsAreRoundNumbers() {
        #expect(FoodAmount("150 g").more?.text == "175 g")
        #expect(FoodAmount("137 g").more?.text == "150 g")
        #expect(FoodAmount("150 g").less?.text == "125 g")
        #expect(FoodAmount("100 g").less?.text == "90 g")
        #expect(FoodAmount("5 g").less == nil)
        #expect(FoodAmount("2 eggs").more?.text == "2½ eggs")
        #expect(FoodAmount("3 eggs").more?.text == "4 eggs")
        #expect(FoodAmount("1 cup").less?.text == "½ cup")
        #expect(FoodAmount("½ cup").less?.text == "¼ cup")
        #expect(FoodAmount("¼ cup").less == nil)
        #expect(FoodAmount("a handful").more?.text == "×1½ a handful")
        #expect(FoodAmount("×1½ a handful").less?.text == "a handful")
    }

    @Test func upAndDownAgainEndsWhereItBegan() throws {
        let rice = FoodItem(name: "Rice", portionDescription: "½ cup, cooked", calories: 103,
                            proteinGrams: 2, carbohydrateGrams: 22, fatGrams: 0)
        let up = try #require(FoodAmount(rice.portionDescription).more)
        let bigger = PlateMath.food(rice, at: up)
        #expect(bigger.portionDescription == "1 cup, cooked")
        #expect(bigger.calories == 206)
        #expect(bigger.id == rice.id)
        let down = try #require(FoodAmount(bigger.portionDescription).less)
        #expect(PlateMath.food(rice, at: down) == rice)
    }

    @Test func aTotalSheTypedKeepsWhatSheMeant() {
        #expect(PlateMath.total(540, before: [310, 120, 110], after: [310, 120]) == 430)
        // She had typed 600 herself: only the difference is taken.
        #expect(PlateMath.total(600, before: [310, 120, 110], after: [310, 120, 220]) == 710)
        #expect(PlateMath.total(50, before: [310], after: [0]) == 0)
    }

    @Test func aSavedStemShowsTheAmountSheReallyHad() {
        let items = [FoodItem(name: "Rice", portionDescription: "100 g", calories: 130,
                              proteinGrams: 3, carbohydrateGrams: 28, fatGrams: 0)]
        let leaves = MealBreakdownMath.leaves(items: items, multiplier: 1.5, totalCalories: 195)
        #expect(leaves.first?.portion == "150 g")
    }
}
