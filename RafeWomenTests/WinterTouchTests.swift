import Foundation
import Testing
@testable import RafeWomen

struct WinterTouchTests {
    private func date(_ month: Int, _ day: Int) -> Date {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = month
        parts.day = day
        parts.hour = 12
        return Calendar(identifier: .gregorian).date(from: parts)!
    }

    @Test func seasonIsDecemberToFebruary() {
        let calendar = Calendar(identifier: .gregorian)
        #expect(WinterTouch.isSeason(date(12, 1), calendar: calendar))
        #expect(WinterTouch.isSeason(date(1, 15), calendar: calendar))
        #expect(WinterTouch.isSeason(date(2, 28), calendar: calendar))
        #expect(!WinterTouch.isSeason(date(3, 1), calendar: calendar))
        #expect(!WinterTouch.isSeason(date(11, 30), calendar: calendar))
    }

    @Test func southernHemisphereGetsNoSnow() {
        #expect(!WinterTouch.isNorthern(region: "AU"))
        #expect(!WinterTouch.isNorthern(region: "za"))
        #expect(WinterTouch.isNorthern(region: "US"))
        #expect(WinterTouch.isNorthern(region: "PS"))
        #expect(WinterTouch.isNorthern(region: nil))
    }

    @Test func flakesAreStableAndInside() {
        let a = SnowField.flakes(count: 30, seed: 11)
        let b = SnowField.flakes(count: 30, seed: 11)
        #expect(a.count == 30)
        #expect(zip(a, b).allSatisfy { $0.x == $1.x && $0.y == $1.y })
        #expect(a.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
    }
}
