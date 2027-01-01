//
//  LabelReadingTests.swift
//  RafeWomenTests
//
//  Nutrition tables as packs print them and cameras see them: two columns,
//  two scripts, a leaning photo, a line that was missed. Layouts follow real
//  labels; the numbers are made up.
//

import CoreGraphics
import Foundation
import Testing
@testable import RafeWomen

@Suite struct LabelReadingTests {

    /// A line of the page, measured from the top left the way it is printed.
    private func line(_ text: String, _ x: Double, _ y: Double, width: Double, height: Double = 0.02, lean: Double = 0) -> OCRLine {
        func corner(_ x: Double, _ y: Double) -> CGPoint {
            // Leaning about the middle of the page.
            let (dx, dy) = (x - 0.5, y - 0.5)
            return CGPoint(x: 0.5 + dx * cos(lean) - dy * sin(lean), y: 1 - (0.5 + dx * sin(lean) + dy * cos(lean)))
        }
        return OCRLine(text: text, topLeft: corner(x, y), topRight: corner(x + width, y),
                       bottomLeft: corner(x, y + height), bottomRight: corner(x + width, y + height))
    }

    private func table(_ rows: [[(String, Double, Double)]], top: Double = 0.2, step: Double = 0.035, lean: Double = 0) -> [OCRLine] {
        rows.enumerated().flatMap { index, row in
            row.map { line($0.0, $0.1, top + Double(index) * step, width: $0.2, lean: lean) }
        }
    }

    // MARK: - Columns

    /// The serving comes first and the 100 g second: the old reader took the
    /// serving's numbers and called them 100 g.
    private let servingFirst: [[(String, Double, Double)]] = [
        [("Serving size: 25 g", 0.1, 0.3)],
        [("per serving", 0.45, 0.14), ("per 100 g", 0.7, 0.14)],
        [("Energy", 0.1, 0.12), ("125 kcal", 0.46, 0.12), ("500 kcal", 0.71, 0.12)],
        [("Protein", 0.1, 0.12), ("2 g", 0.49, 0.05), ("8 g", 0.74, 0.05)],
        [("Fat, total", 0.1, 0.14), ("6 g", 0.49, 0.05), ("24 g", 0.73, 0.07)],
        [("- saturated", 0.1, 0.14), ("3 g", 0.49, 0.05), ("12 g", 0.73, 0.07)],
        [("Carbohydrate", 0.1, 0.2), ("15.8 g", 0.47, 0.08), ("63 g", 0.73, 0.07)],
        [("- sugars", 0.1, 0.12), ("8 g", 0.49, 0.05), ("32 g", 0.73, 0.07)],
    ]

    @Test func eachColumnKeepsItsOwnAmount() {
        let label = NutritionLabelParser.parse(lines: table(servingFirst))
        #expect(label.isComplete)
        #expect(label.addsUp)
        let factor = label.basis == .per100g ? 1 : 100 / (label.servingGrams ?? 1)
        #expect(abs((label.kcal ?? 0) * factor - 500) < 1)
        #expect(abs((label.protein ?? 0) * factor - 8) < 0.5)
        #expect(abs((label.fat ?? 0) * factor - 24) < 0.5)
        #expect(abs((label.carbs ?? 0) * factor - 63) < 0.5)
    }

    @Test func aLeaningPhotoReadsTheSame() {
        for lean in [-0.09, 0.05, 0.12] {
            let label = NutritionLabelParser.parse(lines: table(servingFirst, lean: lean))
            let factor = label.basis == .per100g ? 1 : 100 / (label.servingGrams ?? 1)
            #expect(label.addsUp, "lean \(lean)")
            #expect(abs((label.fat ?? 0) * factor - 24) < 0.5, "lean \(lean)")
        }
    }

    /// Only the serving's column says "25 g"; no heading names 100 g's column
    /// twice. The fuller column is the 100 g.
    @Test func twoColumnsTellEachOthersAmount() {
        var rows = servingFirst
        rows[0] = []
        rows[1] = [("per 100 g", 0.6, 0.14)]
        let label = NutritionLabelParser.parse(lines: table(rows))
        let factor = label.basis == .per100g ? 1 : 100 / (label.servingGrams ?? 1)
        #expect(abs((label.kcal ?? 0) * factor - 500) < 10)
    }

    // MARK: - Languages

    @Test func arabicTablesRunRightToLeft() {
        let label = NutritionLabelParser.parse(lines: table([
            [("القيمة الغذائية لكل ١٠٠ جم", 0.3, 0.4)],
            [("الطاقة", 0.75, 0.1), ("٢٥٠ كيلو كالوري", 0.2, 0.2)],
            [("البروتين", 0.73, 0.12), ("٨٫٥ جم", 0.22, 0.1)],
            [("الكربوهيدرات", 0.68, 0.17), ("٤ جم", 0.24, 0.07)],
            [("الدهون الكلية", 0.68, 0.17), ("٢٢ جم", 0.23, 0.08)],
            [("دهون مشبعة", 0.7, 0.15), ("١٣ جم", 0.23, 0.08)],
        ]))
        #expect(label.basis == .per100g)
        #expect(label.kcal == 250)
        #expect(label.protein == 8.5)
        #expect(label.carbs == 4)
        #expect(label.fat == 22)
        #expect(label.addsUp)
    }

    @Test func bothScriptsInOneBoxCountOnce() {
        let label = NutritionLabelParser.parse(lines: table([
            [("per 100 g", 0.55, 0.2)],
            [("energy / الطاقة", 0.05, 0.3), ("479 kcal", 0.55, 0.15)],
            [("protein / البروتين", 0.05, 0.3), ("7،1 غرام/71g", 0.55, 0.22)],
            [("carbohydrate / كربوهيدرات", 0.05, 0.4), ("41،5 غرام/41.5g", 0.55, 0.22)],
            [("total fat / إجمالي الدهون", 0.05, 0.35), ("31،5 غرام/31.5g", 0.55, 0.22)],
            [("of which saturated fat / منها مشبعة", 0.05, 0.42), ("20،5 غرام/20.5g", 0.55, 0.22)],
        ]))
        #expect(label.protein == 7.1)
        #expect(label.carbs == 41.5)
        #expect(label.fat == 31.5)
        #expect(label.addsUp)
    }

    @Test func frenchPacksAreRead() {
        let label = NutritionLabelParser.parse(lines: table([
            [("Valeurs nutritionnelles moyennes", 0.05, 0.45), ("pour 100 g", 0.65, 0.16)],
            [("Énergie", 0.05, 0.12), ("1961 kJ", 0.66, 0.12)],
            [("467 kcal", 0.66, 0.13)],
            [("Matières grasses", 0.05, 0.22), ("18 g", 0.68, 0.07)],
            [("dont acides gras saturés", 0.05, 0.32), ("2,0 g", 0.68, 0.08)],
            [("Glucides", 0.05, 0.12), ("63 g", 0.68, 0.07)],
            [("dont sucres", 0.05, 0.15), ("17 g", 0.68, 0.07)],
            [("Fibres alimentaires", 0.05, 0.25), ("5,6 g", 0.68, 0.08)],
            [("Protéines", 0.05, 0.13), ("11 g", 0.68, 0.07)],
            [("Sel", 0.05, 0.05), ("0,86 g", 0.68, 0.09)],
        ]))
        #expect(label.kcal == 467)
        #expect(label.protein == 11)
        #expect(label.carbs == 63)
        #expect(label.fat == 18)
        #expect(label.fiber == 5.6)
        #expect(label.addsUp)
    }

    @Test func anAmericanLabelCountsItsServing() {
        let label = NutritionLabelParser.parse(lines: table([
            [("Nutrition Facts", 0.1, 0.5)],
            [("Serving size 1 slice (45g/1.6oz)", 0.1, 0.55)],
            [("Calories", 0.1, 0.2), ("110", 0.6, 0.1)],
            [("Total Fat 1.5g", 0.1, 0.25), ("2%", 0.65, 0.05)],
            [("Trans Fat 0g", 0.14, 0.2)],
            [("Sodium 170mg", 0.1, 0.23), ("7%", 0.65, 0.05)],
            [("Total Carbohydrate 22g", 0.1, 0.38), ("8%", 0.65, 0.05)],
            [("Total Sugars 4g", 0.14, 0.25)],
            [("Protein 5g", 0.1, 0.18), ("9%", 0.65, 0.05)],
            [("2,000 calories a day is used for general nutrition advice.", 0.1, 0.7)],
        ]))
        #expect(label.basis == .perServing)
        #expect(label.servingGrams == 45)
        #expect(label.kcal == 110)
        #expect(label.protein == 5)
        #expect(label.carbs == 22)
        #expect(label.fat == 1.5)
    }

    // MARK: - What the camera gets wrong

    /// "12 g" came out as "129", and a lone 0 wasn't seen at all.
    @Test func aSlipOfTheReaderIsMended() {
        let label = NutritionLabelParser.parse(lines: table([
            [("Per 100 ml", 0.5, 0.2)],
            [("Energy", 0.1, 0.12), ("48 kcal", 0.55, 0.12)],
            [("Fat", 0.1, 0.06), ("0 g", 0.57, 0.05)],
            [("Carbohydrates", 0.1, 0.2), ("129", 0.57, 0.06)],
            [("Protein", 0.1, 0.12)],
            [("Salt", 0.1, 0.07), ("0.01 g", 0.57, 0.1)],
        ]))
        #expect(label.carbs == 12)
        #expect(label.protein == 0)
        #expect(label.fat == 0)
        #expect(label.isLiquid)
        #expect(label.lowConfidence.contains("carbs"))
    }

    @Test func threeNumbersAndTheCaloriesSayTheFourth() {
        let label = NutritionLabelParser.parse(lines: table([
            [("per 100 g", 0.5, 0.2)],
            [("Energy", 0.1, 0.12), ("504 kcal", 0.55, 0.12)],
            [("Protein", 0.1, 0.12), ("4.3 g", 0.57, 0.08)],
            [("Carbohydrate", 0.1, 0.2)],
            [("Fat", 0.1, 0.06), ("22 g", 0.57, 0.06)],
        ]))
        #expect(label.workedOut == "carbs")
        #expect(abs((label.carbs ?? 0) - 72.2) < 0.2)
        #expect(!label.addsUp)
    }

    @Test func aPhotoOfSomethingElseIsEmpty() {
        #expect(NutritionLabelParser.parse(lines: []).isEmpty)
        #expect(NutritionLabelParser.parse(text: ["Strawberry yogurt", "Keep refrigerated", "Best before 04/2027"]).isEmpty)
        // Water has a table too, and nothing in it to eat.
        let water = NutritionLabelParser.parse(text: ["Composition mg/l", "Calcium 37", "Magnesium 12", "Sodium 9"])
        #expect(!water.isComplete)
    }

    // MARK: - Several looks

    private let whole = ParsedNutritionLabel(basis: .per100g, servingGrams: 30, kcal: 153, protein: 8.2, carbs: 4.5,
                                             fat: 11.4, addsUp: true)

    @Test func twoLooksThatAgreeAreEnough() {
        var evidence = LabelEvidence()
        evidence.add(whole)
        #expect(evidence.settled == nil)
        evidence.add(whole)
        #expect(evidence.settled?.fat == 11.4)
    }

    @Test func aMisreadLookIsOutvoted() {
        var slip = whole
        slip.fat = 1.4
        slip.addsUp = false
        var evidence = LabelEvidence()
        for look in [whole, slip, whole] { evidence.add(look) }
        #expect(evidence.seen(.fat) == 11.4)
        #expect(evidence.settled?.fat == 11.4)
    }

    /// The table didn't fit in one picture: half now, half a moment later.
    @Test func halvesComeTogether() {
        var top = whole
        top.fat = nil
        top.addsUp = false
        var bottom = whole
        bottom.kcal = nil
        bottom.protein = nil
        bottom.addsUp = false
        var evidence = LabelEvidence()
        evidence.add(top)
        #expect(evidence.missing == [.fat])
        for look in [bottom, top, bottom] { evidence.add(look) }
        #expect(evidence.missing.isEmpty)
        #expect(evidence.settled?.addsUp == true)
    }

    /// A serving's fat never completes 100 g's calories.
    @Test func amountsAreNeverMixed() {
        var hundred = whole
        hundred.fat = nil
        hundred.addsUp = false
        let serving = ParsedNutritionLabel(basis: .perServing, servingGrams: 30, kcal: nil, protein: nil, carbs: nil, fat: 3.4)
        var evidence = LabelEvidence()
        for look in [hundred, serving, hundred] { evidence.add(look) }
        #expect(evidence.seen(.fat) == nil)
        #expect(evidence.settled == nil)
    }

    @Test func aServingWithoutItsWeightIsAskedFor() {
        var serving = whole
        serving.basis = .perServing
        serving.servingGrams = nil
        var evidence = LabelEvidence()
        evidence.add(serving)
        evidence.add(serving)
        #expect(evidence.needsServing)
        #expect(evidence.settled == nil)
        var size = ParsedNutritionLabel()
        size.basis = .perServing
        size.servingGrams = 40
        size.kcal = 153
        evidence.add(size)
        #expect(!evidence.needsServing)
        #expect(evidence.settled?.servingGrams == 40)
    }

    @Test func aGuessWaitsForMoreLooks() {
        var guess = whole
        guess.fat = 11.3
        guess.workedOut = "fat"
        guess.lowConfidence = ["fat"]
        guess.addsUp = false
        var evidence = LabelEvidence()
        for _ in 0..<3 { evidence.add(guess) }
        #expect(evidence.settled == nil)
        for _ in 0..<9 { evidence.add(guess) }
        #expect(evidence.settled?.workedOut == "fat")
    }
}
