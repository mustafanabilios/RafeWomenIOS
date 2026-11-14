import XCTest
@testable import RafeWomen

final class WelcomeFirstPageTests: XCTestCase {
    func testFourStagesAndFourthIsNormal() {
        XCTAssertEqual(WelcomeStage.allCases.count, 4)
        XCTAssertEqual(WelcomeStage.allCases[3], .normal)
        XCTAssertEqual(WelcomeStage.allCases.map(\.title), ["Cycle","Pregnancy","Nursing","Normal"])
    }
    func testKcalMapping() {
        XCTAssertEqual(WelcomeStage.cycle.dailyKcal, 1850)
        XCTAssertEqual(WelcomeStage.pregnancy.dailyKcal, 2150)
        XCTAssertEqual(WelcomeStage.nursing.dailyKcal, 2300)
        XCTAssertEqual(WelcomeStage.normal.dailyKcal, 1750)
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
