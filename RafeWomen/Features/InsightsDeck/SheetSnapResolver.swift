//
//  SheetSnapResolver.swift
//  RafeWomen
//
//  The deck sheet's release rules (docs/InsightsDeck/SPEC.md, "Sheet
//  detents"). Pure: the caller passes the live top, the finger velocity
//  and the geometry, and gets back where the sheet should land.
//

import CoreGraphics

enum InsightsSheetDetent: Equatable {
    case half
    case full
}

enum InsightsSheetTarget: Equatable {
    case full
    case half
    case close
}

enum SheetSnapResolver {

    /// pt per millisecond.
    static let velocityThreshold: CGFloat = 0.35
    /// A top above this is closer to full than to half.
    static let fullTopBoundary: CGFloat = 160
    /// A top below this closes the sheet.
    static let closeTopBoundary: CGFloat = 450
    /// From half, a downward release only closes after this much travel.
    static let closeTravel: CGFloat = 40

    static func resolve(
        startDetent: InsightsSheetDetent,
        top: CGFloat,
        velocity: CGFloat,
        halfTop: CGFloat,
        fullTop: CGFloat = 0
    ) -> InsightsSheetTarget {
        let safeTop = top.isFinite ? top : halfTop
        let safeVelocity = velocity.isFinite ? velocity : 0

        if safeVelocity < -velocityThreshold { return .full }
        if safeVelocity > velocityThreshold {
            if startDetent == .half && (safeTop - halfTop) > closeTravel { return .close }
            return .half
        }
        if safeTop < fullTopBoundary { return .full }
        if safeTop > closeTopBoundary { return .close }
        return .half
    }

    /// Where a detent rests, in points.
    static func top(for detent: InsightsSheetDetent, halfTop: CGFloat, fullTop: CGFloat = 0) -> CGFloat {
        switch detent {
        case .half: halfTop
        case .full: fullTop
        }
    }

    /// 0 at the half detent, 1 at full. Drives the corner radius and the
    /// title's journey into the compact bar.
    static func progressToFull(top: CGFloat, halfTop: CGFloat) -> Double {
        guard halfTop > 0, top.isFinite else { return 0 }
        let value = 1 - Double(top / halfTop)
        return min(max(value, 0), 1)
    }
}
