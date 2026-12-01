import CoreGraphics
import Foundation
import Testing
@testable import RafeWomen

struct SheetSnapResolverTests {

    private let halfTop: CGFloat = 318

    // MARK: - Velocity decides first

    @Test func anUpwardFlickAlwaysOpensFully() {
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 318, velocity: -0.36, halfTop: halfTop) == .full)
        #expect(SheetSnapResolver.resolve(startDetent: .full, top: 200, velocity: -0.8, halfTop: halfTop) == .full)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 600, velocity: -0.5, halfTop: halfTop) == .full)
    }

    @Test func aDownwardFlickFromHalfClosesOnlyAfterFortyPoints() {
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 359, velocity: 0.36, halfTop: halfTop) == .close)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 358, velocity: 0.36, halfTop: halfTop) == .half)
        // Fell back into shorter-than-half territory: a down flick should not close.
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 100, velocity: 0.36, halfTop: halfTop) == .half)
    }

    @Test func aDownwardFlickFromFullReturnsToHalf() {
        #expect(SheetSnapResolver.resolve(startDetent: .full, top: 500, velocity: 0.4, halfTop: halfTop) == .half)
    }

    // MARK: - Position decides when the flick is too slow

    @Test func theFullBoundaryIsExact() {
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 159.9, velocity: 0, halfTop: halfTop) == .full)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 160, velocity: 0, halfTop: halfTop) == .half)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 161, velocity: 0, halfTop: halfTop) == .half)
    }

    @Test func theCloseBoundaryIsExact() {
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 450, velocity: 0, halfTop: halfTop) == .half)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 450.1, velocity: 0, halfTop: halfTop) == .close)
    }

    @Test func theVelocityThresholdIsExact() {
        // Exactly 0.35 is not "more than 0.35", so the position rules apply.
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 500, velocity: 0.35, halfTop: halfTop) == .close)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 300, velocity: 0.35, halfTop: halfTop) == .half)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 600, velocity: -0.35, halfTop: halfTop) == .close)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 100, velocity: -0.35, halfTop: halfTop) == .full)
    }

    @Test func aReleaseStraightAtHalfStaysAtHalf() {
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: halfTop, velocity: 0, halfTop: halfTop) == .half)
        #expect(SheetSnapResolver.resolve(startDetent: .full, top: 0, velocity: 0, halfTop: halfTop) == .full)
    }

    // MARK: - Guards

    @Test func nonFiniteInputsFallBackToHalfInsteadOfCrashing() {
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: .nan, velocity: 0, halfTop: halfTop) == .half)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: 300, velocity: .nan, halfTop: halfTop) == .half)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: .greatestFiniteMagnitude, velocity: 0, halfTop: halfTop) == .close)
        #expect(SheetSnapResolver.resolve(startDetent: .half, top: .infinity, velocity: 0, halfTop: halfTop) == .half)
    }

    // MARK: - Geometry helpers

    @Test func detentTopsAreWhereTheSpecPutsThem() {
        #expect(SheetSnapResolver.top(for: .half, halfTop: halfTop) == 318)
        #expect(SheetSnapResolver.top(for: .full, halfTop: halfTop) == 0)
    }

    @Test func progressToFullIsClampedAndSafeAtZeroHeight() {
        #expect(SheetSnapResolver.progressToFull(top: 0, halfTop: halfTop) == 1)
        #expect(SheetSnapResolver.progressToFull(top: 318, halfTop: halfTop) == 0)
        #expect(abs(SheetSnapResolver.progressToFull(top: 159, halfTop: halfTop) - 0.5) < 0.0001)
        #expect(SheetSnapResolver.progressToFull(top: 400, halfTop: halfTop) == 0)
        #expect(SheetSnapResolver.progressToFull(top: 0, halfTop: 0) == 0)
        #expect(SheetSnapResolver.progressToFull(top: .nan, halfTop: halfTop) == 0)
    }
}
