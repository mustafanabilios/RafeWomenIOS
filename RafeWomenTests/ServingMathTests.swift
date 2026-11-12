import Testing
@testable import RafeWomen

struct ServingMathTests {
    @Test func valuesScaleToTheSelectedQuarterServing() {
        #expect(ServingMath.scaled(840, 0.5) == 420)
        #expect(ServingMath.scaled(840, 1.75) == 1470)
    }

    @Test func sliderSnapsToTheNearestQuarterServing() {
        #expect(ServingMath.snap(0.31) == 0.25)
        #expect(ServingMath.snap(0.9) == 1.0)
    }

    @Test func fractionUsesHumanReadableServingNotation() {
        #expect(ServingMath.fraction(1.5) == "1½")
    }

    @Test func editedDisplayValueUpdatesThePerServingBase() {
        #expect(ServingMath.base(fromEdited: 420, 0.5) == 840)
    }

    @Test func everyServingStepRoundTripsThroughItsIndex() {
        for (index, step) in ServingMath.steps.enumerated() {
            #expect(ServingMath.index(step) == index)
        }
    }

    @Test func mealDraftCarriesTheStoredServingMultiplier() {
        let meal = Meal(
            title: "A half serving",
            calories: 420,
            proteinGrams: 18,
            carbohydrateGrams: 52,
            fatGrams: 12,
            servingMultiplier: 0.5
        )
        let reopened = MealDraft(from: meal)

        #expect(reopened.servingMultiplier == 0.5)
        #expect(reopened.makeMeal().servingMultiplier == 0.5)
    }
}
