import Foundation
import Testing
@testable import RafeWomen

struct FoodUnitNormalizerTests {

    /// Every spelling of an amount ends up as one canonical text. The cases cover
    /// the ten most spoken languages and the digits of their scripts.
    private static let cases: [(String, String)] = [
        ("200 جرام ارز", "200 g ارز"),
        ("200 جم ارز", "200 g ارز"),
        ("200 غرام ارز", "200 g ارز"),
        ("200 غم ارز", "200 g ارز"),
        ("200جم ارز", "200 g ارز"),
        ("٢٠٠ جم أرز", "200 g أرز"),
        ("200 ج ارز", "200 g ارز"),
        ("200 جرامًا", "200 g"),
        ("200 g rice", "200 g rice"),
        ("200g rice", "200 g rice"),
        ("200 Grams rice", "200 g rice"),
        ("200 gr rice", "200 g rice"),
        ("200 gm rice", "200 g rice"),
        ("1,5 kilograms", "1.5 kg"),
        ("1.5 كيلو لحم", "1.5 kg لحم"),
        ("نص 2 كغ", "نص 2 kg"),
        ("2 kilos", "2 kg"),
        ("2 quilos de arroz", "2 kg de arroz"),
        ("1,500 g", "1500 g"),
        ("1.500 g", "1500 g"),
        ("1,500 kg", "1.5 kg"),
        ("0,500 kg", "0.5 kg"),
        ("12,345,678 g", "12345678 g"),
        ("250 ml", "250 ml"),
        ("250 مل", "250 ml"),
        ("250 мл", "250 ml"),
        ("250 cc", "250 ml"),
        ("٢٥٠ ملل", "250 ml"),
        ("1 l", "1000 ml"),
        ("1,5 litros", "1500 ml"),
        ("2 لتر", "2000 ml"),
        ("2 л", "2000 ml"),
        ("3 dl", "300 ml"),
        ("33 cl", "330 ml"),
        ("8 oz steak", "227 g steak"),
        ("1 lb", "454 g"),
        ("2 libras", "907 g"),
        ("8 fl oz", "237 ml"),
        ("4 onzas", "113 g"),
        ("3 盎司", "85 g"),
        ("2 cups", "2 cup"),
        ("2 tazas de arroz", "2 cup de arroz"),
        ("2 tasses", "2 cup"),
        ("٣ اكواب", "3 cup"),
        ("1 xícara", "1 cup"),
        ("2 чашки", "2 cup"),
        ("1 стакан", "1 cup"),
        ("2 tablespoons", "2 tbsp"),
        ("2 tbsp", "2 tbsp"),
        ("2 cucharadas", "2 tbsp"),
        ("2 cuillères à soupe", "2 tbsp"),
        ("2 c. à s.", "2 tbsp."),
        ("2 colheres de sopa", "2 tbsp"),
        ("2 ст. л.", "2 tbsp."),
        ("2 столовые ложки", "2 tbsp"),
        ("2 ملاعق كبيرة", "2 tbsp"),
        ("ملعقة كبيرة زيت", "tbsp زيت"),
        ("2 ملعقة اكل", "2 tbsp"),
        ("2 معلقة أكل", "2 tbsp"),
        ("2 बड़ा चम्मच", "2 tbsp"),
        ("2 টেবিল চামচ", "2 tbsp"),
        ("2 کھانے کے چمچ", "2 tbsp"),
        ("2汤匙", "2 tbsp"),
        ("1 teaspoon", "1 tsp"),
        ("1 cucharadita", "1 tsp"),
        ("1 cuillère à café", "1 tsp"),
        ("1 colher de chá", "1 tsp"),
        ("1 чайная ложка", "1 tsp"),
        ("ملعقة صغيرة سكر", "tsp سكر"),
        ("1 ملعقة شاي", "1 tsp"),
        ("1 छोटा चम्मच", "1 tsp"),
        ("1 চা চামচ", "1 tsp"),
        ("1 چائے کا چمچ", "1 tsp"),
        ("1茶匙", "1 tsp"),
        ("500 kcal", "500 kcal"),
        ("500 calories", "500 kcal"),
        ("500 سعرة", "500 kcal"),
        ("500 سعرة حرارية", "500 kcal"),
        ("500 ккал", "500 kcal"),
        ("500 कैलोरी", "500 kcal"),
        ("500 ক্যালরি", "500 kcal"),
        ("500 کیلوری", "500 kcal"),
        ("500卡路里", "500 kcal"),
        ("500 calorías", "500 kcal"),
        ("500 Cal", "500 kcal"),
        ("200 ग्राम चावल", "200 g चावल"),
        ("२०० ग्राम", "200 g"),
        ("2 किलो", "2 kg"),
        ("250 मिली", "250 ml"),
        ("2 लीटर", "2000 ml"),
        ("200 গ্রাম", "200 g"),
        ("২০০ গ্রাম", "200 g"),
        ("2 কেজি", "2 kg"),
        ("200 گرام", "200 g"),
        ("۲۰۰ گرام", "200 g"),
        ("2 کلو", "2 kg"),
        ("200克鸡肉", "200 g鸡肉"),
        ("2公斤", "2 kg"),
        ("3斤", "1500 g"),
        ("2两", "100 g"),
        ("500毫升", "500 ml"),
        ("1升", "1000 ml"),
        ("200 г риса", "200 g риса"),
        ("2 кг", "2 kg"),
        ("200 грамм", "200 g"),
        ("200 граммов", "200 g"),
        ("200 gramos", "200 g"),
        ("200 grammes", "200 g"),
        ("200 gramas", "200 g"),
        ("2 gluten free bread", "2 gluten free bread"),
        ("3 grapes", "3 grapes"),
        ("2 cloves garlic", "2 cloves garlic"),
        ("5 calamari", "5 calamari"),
        ("2 جبنة", "2 جبنة"),
        ("2 كوبايه", "2 كوبايه"),
        ("rice and chicken", "rice and chicken"),
        ("1/2 cup", "1/2 cup"),
        ("a cupcake", "a cupcake"),
        ("pasta,200g.", "pasta,200 g."),
        ("200-300 g", "200-300 g"),
    ]

    @Test func everySpellingBecomesTheCanonicalAmount() {
        for (input, expected) in Self.cases {
            #expect(FoodUnitNormalizer.normalize(input) == expected, "\(input)")
        }
    }

    @Test func normalizingTwiceChangesNothing() {
        for (_, expected) in Self.cases {
            #expect(FoodUnitNormalizer.normalize(expected) == expected, "\(expected)")
        }
    }

    @Test func emptyTextStaysEmpty() {
        #expect(FoodUnitNormalizer.normalize("") == "")
    }

    @Test func fourArabicSpellingsOfGramsGiveTheSameLocalAnalysis() {
        let spellings = ["200 جرام فلافل", "200 جم فلافل", "200 غرام فلافل", "200 غم فلافل", "٢٠٠ جم فلافل", "200g فلافل"]
        let results = spellings.map {
            LocalPantryDB.match($0, minimumCoverage: 1, confidence: 0.8, note: "")?.analysis
        }
        #expect(results.allSatisfy { $0 != nil })
        let calories = results.compactMap { $0?.calories }
        #expect(Set(calories).count == 1)
    }

    @Test func gramsReadTheSameInEveryLanguage() {
        #expect(RootNorm.grams(in: "٢٥٠ جم") == 250)
        #expect(RootNorm.grams(in: "250 غرام") == 250)
        #expect(RootNorm.grams(in: "250 г") == 250)
        #expect(RootNorm.grams(in: "२५० ग्राम") == 250)
        #expect(RootNorm.grams(in: "1,5 كيلو") == 1500)
        #expect(RootNorm.grams(in: "8 oz") == 227)
    }
}
