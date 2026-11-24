import XCTest
@testable import RafeWomen

final class WelcomeFirstPageTests: XCTestCase {
    func testFourStagesAndFourthIsNormal() {
        XCTAssertEqual(WelcomeStage.allCases.count, 4)
        XCTAssertEqual(WelcomeStage.allCases[3], .normal)
        XCTAssertEqual(WelcomeStage.allCases.map(\.title), ["Cycle","Pregnancy","Nursing","Normal"])
    }
    func testKcalMappingUsesDailyTargetService() {
        XCTAssertEqual(WelcomeStage.cycle.dailyKcal, 1638)
        XCTAssertEqual(WelcomeStage.pregnancy.dailyKcal, 1638)
        XCTAssertEqual(WelcomeStage.nursing.dailyKcal, 1968)
        XCTAssertEqual(WelcomeStage.normal.dailyKcal, 1638)
    }

    func testLoseGoalIsOfferedOnlyWhereSafe() {
        XCTAssertTrue(RafeGoalPolicy.allows(.loseWeight, for: .normal))
        XCTAssertTrue(RafeGoalPolicy.allows(.loseWeight, for: .cycle))
        XCTAssertFalse(RafeGoalPolicy.allows(.loseWeight, for: .pregnant))
        XCTAssertFalse(RafeGoalPolicy.allows(.loseWeight, for: .breastfeeding))
        XCTAssertFalse(RafeGoalPolicy.allows(.loseWeight, for: .breastfeeding, babyAgeWeeks: 8))
        XCTAssertTrue(RafeGoalPolicy.allows(.loseWeight, for: .breastfeeding, babyAgeWeeks: 9))
    }

    func testNursingTargetsEnforceEightWeekPauseAndLaterDeficitCap() {
        func snapshot(babyAgeWeeks: Int?) -> WomanProfileSnapshot {
            WomanProfileSnapshot(
                activeLifeStage: .breastfeeding,
                age: 30,
                heightCentimeters: 175,
                currentWeightKilograms: 80,
                activityLevel: .lightlyActive,
                nutritionGoal: .loseWeight,
                cycleLengthDays: nil,
                lastPeriodStartDate: nil,
                pregnancyWeek: nil,
                babyAgeMonths: nil,
                breastfeedingMode: .exclusive,
                clinicianProvidedTarget: nil,
                babyAgeWeeks: babyAgeWeeks
            )
        }

        let early = DailyTargetService.target(for: snapshot(babyAgeWeeks: 8))
        let unknownAge = DailyTargetService.target(for: snapshot(babyAgeWeeks: nil))
        let later = DailyTargetService.target(for: snapshot(babyAgeWeeks: 9))

        XCTAssertEqual(early.estimatedCalories, 2506)
        XCTAssertEqual(unknownAge.estimatedCalories, 2506)
        XCTAssertEqual(later.estimatedCalories, 2206)
        XCTAssertEqual(later.minimumCalories, 1800)
    }

    func testWhispersAndPalettesAreDistinct() {
        let whispers = Set(WelcomeStage.allCases.map(\.whisper))
        XCTAssertEqual(whispers.count, 4)
        for s in WelcomeStage.allCases { XCTAssertFalse(s.whisper.isEmpty) }
    }
    func testCodableRoundTrip() throws {
        for s in WelcomeStage.allCases {
            let data = try JSONEncoder().encode(s)
            XCTAssertEqual(try JSONDecoder().decode(WelcomeStage.self, from: data), s)
        }
    }
}
