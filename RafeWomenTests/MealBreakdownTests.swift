import Foundation
import Testing
@testable import RafeWomen

struct MealBreakdownTests {

    private static func item(_ name: String, _ kcal: Double, portion: String? = nil) -> FoodItem {
        FoodItem(name: name, portionDescription: portion, calories: kcal,
                 proteinGrams: 1, carbohydrateGrams: 1, fatGrams: 1)
    }

    /// Stored once: every food gets an id of its own when it is made, and
    /// these tests compare the very same foods.
    private let sampleItems: [FoodItem] = [
        Self.item("Falafel", 340, portion: "5 pieces"), Self.item("Hummus", 210),
        Self.item("Bread", 240), Self.item("Tea", 30)
    ]

    // MARK: Snapshot storage

    @Test func snapshotRoundTripsThroughJSON() {
        let snapshot = MealBreakdownSnapshot(items: sampleItems, summary: "s", confidence: 0.7,
                                             isModelGenerated: true)
        let data = MealBreakdownSnapshot.encoded(snapshot)
        #expect(MealBreakdownSnapshot.decoded(from: data) == snapshot)
    }

    @Test func emptyOrCorruptDataReadsAsNoBreakdown() {
        #expect(MealBreakdownSnapshot.decoded(from: nil) == nil)
        #expect(MealBreakdownSnapshot.decoded(from: Data()) == nil)
        #expect(MealBreakdownSnapshot.decoded(from: Data("not json".utf8)) == nil)
        #expect(MealBreakdownSnapshot.encoded(MealBreakdownSnapshot(items: [])) == nil)
    }

    // MARK: Draft and meal

    @Test func makeMealKeepsTheItemsWhenThereAreSome() {
        var draft = MealDraft(source: .text)
        draft.title = "Falafel"
        draft.calories = 820
        draft.items = sampleItems
        let meal = draft.makeMeal()
        #expect(meal.breakdown?.items == sampleItems)
    }

    @Test func makeMealLeavesNoBlobWhenThereAreNoItems() {
        var draft = MealDraft(source: .manual)
        draft.title = "Toast"
        draft.calories = 200
        #expect(draft.makeMeal().breakdownData == nil)
    }

    @Test func reusingAMealKeepsItsBreakdown() {
        var draft = MealDraft(source: .text)
        draft.title = "Falafel"
        draft.calories = 820
        draft.items = sampleItems
        let reused = MealDraft(from: draft.makeMeal())
        #expect(reused.items == sampleItems)
    }

    // MARK: Leaves

    @Test func leavesAddUpToTheTotalExactly() {
        let leaves = MealBreakdownMath.leaves(items: sampleItems, multiplier: 1, totalCalories: 820)
        #expect(leaves.count == 4)
        #expect(leaves.reduce(0) { $0 + $1.calories } == 820)
        #expect(!leaves.contains { $0.isAdjustment })
    }

    @Test func leavesScaleWithTheLoggedServing() {
        let leaves = MealBreakdownMath.leaves(items: sampleItems, multiplier: 0.5, totalCalories: 410)
        #expect(leaves.map(\.calories) == [170, 105, 120, 15])
    }

    @Test func aBigEditBecomesAnAdjustmentLeaf() {
        let leaves = MealBreakdownMath.leaves(items: sampleItems, multiplier: 1, totalCalories: 860)
        #expect(leaves.count == 5)
        #expect(leaves.last?.isAdjustment == true)
        #expect(leaves.last?.calories == 40)
        #expect(leaves.reduce(0) { $0 + $1.calories } == 860)
    }

    @Test func roundingNoiseIsFoldedIntoTheBiggestItem() {
        let leaves = MealBreakdownMath.leaves(items: sampleItems, multiplier: 1, totalCalories: 825)
        #expect(leaves.count == 4)
        #expect(leaves.first?.calories == 345)
        #expect(leaves.reduce(0) { $0 + $1.calories } == 825)
    }

    @Test func aMealWithoutItemsHasNoLeaves() {
        #expect(MealBreakdownMath.leaves(items: [], multiplier: 1, totalCalories: 500).isEmpty)
    }

    // MARK: Source note

    @Test func sourceNoteIsHonestAboutWhereTheNumbersCameFrom() {
        #expect(StemSourceNote.make(source: .text, status: .analyzed, editedByUser: false, hasBreakdown: true) == .estimatedFromText)
        #expect(StemSourceNote.make(source: .camera, status: .analyzed, editedByUser: false, hasBreakdown: true) == .estimatedFromPhoto)
        #expect(StemSourceNote.make(source: .text, status: .analyzed, editedByUser: true, hasBreakdown: true) == .estimatedEdited)
        #expect(StemSourceNote.make(source: .voice, status: .analyzed, editedByUser: false, hasBreakdown: true) == .spoken)
        #expect(StemSourceNote.make(source: .manual, status: .notAnalyzed, editedByUser: false, hasBreakdown: false) == .noBreakdown)
    }

    // MARK: Stem layout

    @Test func theStemIsFoldedAtTimeZeroAndOpenAtTheEnd() {
        let layout = StemLayout(leafCount: 4, rowHeight: 60, noteLines: 2)
        #expect(layout.height(at: 0) == 60)
        #expect(abs(layout.height(at: StemLayout.duration) - layout.openHeight) < 0.001)
    }

    @Test func heightNeverOvershootsOrShrinksWhileOpening() {
        let layout = StemLayout(leafCount: 4, rowHeight: 60, noteLines: 2)
        var previous = layout.height(at: 0)
        for step in 1...40 {
            let height = layout.height(at: Double(step) * StemLayout.duration / 40)
            #expect(height >= previous)
            #expect(height <= layout.openHeight + 0.001)
            previous = height
        }
    }

    @Test func manyLeavesStillFinishInsideTheFilm() {
        let layout = StemLayout(leafCount: 12, rowHeight: 60, noteLines: 2)
        // The last leaf must have started early enough to arrive and count up.
        #expect(layout.leafStart(11) + 0.42 + 0.6 <= StemLayout.duration + 0.001)
    }
}
