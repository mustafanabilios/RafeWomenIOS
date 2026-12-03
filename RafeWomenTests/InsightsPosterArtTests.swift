import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import RafeWomen

struct PosterSpaceTests {
    @Test func svgCoordinatesMapIntoTheParallaxLayerExactly() {
        let space = PosterSpace()
        #expect(space.point(x: -40, y: 0) == CGPoint(x: -12, y: 0))
        #expect(space.point(x: 0, y: 0) == CGPoint(x: 40, y: 0))
        #expect(space.point(x: 150, y: 330) == CGPoint(x: 235, y: 429))
        #expect(space.point(x: 340, y: 560) == CGPoint(x: 482, y: 728))
    }

    @Test func closedCardSpaceScalesTheLayerWithoutHardCodedWindowDimensions() {
        let canvasSize = CGSize(width: 300, height: 560)
        let scale = min(canvasSize.width / PosterSpace.cardWidth, canvasSize.height / PosterSpace.cardHeight)
        let space = PosterSpace(canvasSize: canvasSize)
        #expect(abs(space.layerSize.width - PosterSpace.layerWidth * scale) < 0.001)
        #expect(abs(space.layerSize.height - PosterSpace.layerHeight * scale) < 0.001)
        #expect(abs(space.leftBleed - PosterSpace.viewBoxMinX * scale) < 0.001)
    }

    @Test func rotatedPointsOrbitTheirCenterWithoutChangingRadius() {
        let point = PosterSpace.rotatedPoint(x: 1, y: 0, around: .zero, degrees: 90)
        #expect(abs(point.x) < 0.0001)
        #expect(abs(point.y - 1) < 0.0001)
        #expect(PosterSpace.rotatedPoint(x: 10, y: 12, around: CGPoint(x: 10, y: 12), degrees: 45) == CGPoint(x: 10, y: 12))
    }

    @Test func invalidSpaceInputsStayFiniteAndClamped() {
        let space = PosterSpace(canvasSize: CGSize(width: CGFloat.infinity, height: CGFloat.nan))
        let point = space.point(x: .infinity, y: .nan)
        #expect(point.x.isFinite)
        #expect(point.y.isFinite)
        #expect(space.layerSize.width.isFinite)
        #expect(space.layerSize.height.isFinite)
    }
}

struct PosterMotionTests {
    @Test func easingKeyframesHitTheirDocumentedEndpointsAndMidpoints() {
        #expect(PosterMotion.breatheScale(time: 0) == 1)
        #expect(abs(PosterMotion.breatheScale(time: 3) - 1.07) < 0.0001)
        #expect(PosterMotion.breatheScale(time: 6) == 1)
        #expect(PosterMotion.floatY(time: 3) == -9)
        #expect(PosterMotion.drift1(time: 4.5) == CGSize(width: 9, height: -12))
        #expect(PosterMotion.drift2(time: 5.5) == CGSize(width: -11, height: 8))
        #expect(PosterMotion.drift3(time: 5) == CGSize(width: 6, height: 13))
        #expect(PosterMotion.swayDegrees(time: 0) == -3.5)
        #expect(PosterMotion.swayDegrees(time: 2.75) == 3.5)
    }

    @Test func delaysWrapAndSpinDirectionsMatchTheCssLoops() {
        #expect(abs(PosterMotion.phase(time: 1, delay: 2, duration: 6) - (5.0 / 6.0)) < 0.0001)
        #expect(PosterMotion.spinDegrees(time: 35) == 180)
        #expect(PosterMotion.spinDegrees(time: 35, reversed: true) == -180)
        #expect(PosterMotion.spinDegrees(time: 75, duration: 150) == 180)
        #expect(PosterMotion.phase(time: .infinity, duration: 6) == 0)
        #expect(PosterMotion.phase(time: 1, duration: 0) == 0)
    }

    @Test func twinkleRiseAndPulseUseTheirCssKeyframeRanges() {
        #expect(abs(PosterMotion.twinkleOpacity(time: 0) - 0.2) < 0.0001)
        #expect(abs(PosterMotion.twinkleOpacity(time: 1.7) - 1) < 0.0001)
        let riseStart = PosterMotion.riseFrame(time: 0)
        #expect(riseStart.offsetY == 0)
        #expect(riseStart.rotation == 0)
        #expect(riseStart.opacity == 0)
        let risePeak = PosterMotion.riseFrame(time: 1.05)
        #expect(abs(risePeak.opacity - 0.95) < 0.0001)
        let pulseStart = PosterMotion.pulseFrame(time: 0)
        #expect(pulseStart.scale == 0.7)
        #expect(pulseStart.opacity == 0.8)
    }
}

struct PosterArtDataTests {
    @Test func randomFractionMatchesTwoHandComputedJavascriptCases() {
        let firstN = (Double.pi / 2 - 17.3) / 91.7
        let secondN = (3 * Double.pi / 2 - 17.3) / 91.7
        // JS: frac(sin(pi/2) * 43758.5453) = .5453.
        #expect(abs(PosterArtData.rnd(firstN) - 0.5453) < 0.000001)
        // JS: frac(sin(3*pi/2) * 43758.5453) = .4547.
        #expect(abs(PosterArtData.rnd(secondN) - 0.4547) < 0.000001)
        #expect(PosterArtData.rnd(.nan) == 0)
    }

    @Test func svgGeneratorsKeepTheDesignCountsAndBounds() {
        #expect(PosterArtData.rhythmStars.count == 26)
        #expect(PosterArtData.gardenFlowers.count == 14)
        #expect(PosterArtData.gardenPetals.count == 5)
        let firstGardenPetal = PosterArtData.gardenPetals.first
        #expect(firstGardenPetal?.x == 0)
        #expect(firstGardenPetal?.y == -5.2)
        #expect(firstGardenPetal?.rotation == 0)
        let secondGardenPetal = PosterArtData.gardenPetals.dropFirst().first
        let secondPetalAngle = 72 * Double.pi / 180
        #expect(abs((secondGardenPetal?.x ?? 0) - CGFloat(5.2 * sin(secondPetalAngle))) < 0.0001)
        #expect(abs((secondGardenPetal?.y ?? 0) - CGFloat(-5.2 * cos(secondPetalAngle))) < 0.0001)
        #expect(secondGardenPetal?.rotation == 72)
        #expect(PosterArtData.gardenFireflies.count == 9)
        #expect(PosterArtData.macroSeeds.count == 12)
        #expect(PosterArtData.weightPetals.count == 9)
        #expect(PosterArtData.gardenFlowerCount(tendedDays: -2) == 3)
        #expect(PosterArtData.gardenFlowerCount(tendedDays: 60) == 14)
    }

    @Test func gardenScaleAndOrbScalesStayWithinSafeBounds() {
        #expect(PosterArtData.gardenScale(0.8) == 0.8)
        #expect(PosterArtData.gardenScale(2) == 1.5)
        #expect(PosterArtData.gardenScale(.nan) == 1)
        #expect(PosterArtData.macroOrbScale(index: 0, scales: [0.5]) == 0.85)
        #expect(PosterArtData.macroOrbScale(index: 0, scales: [1.1]) == 1.1)
        #expect(PosterArtData.macroOrbScale(index: 4, scales: [1, 1, 1]) == 1)
        #expect(PosterArtData.macroOrbScale(index: 0, scales: [.infinity]) == 1)
    }

    @Test func realGardenColoursAreConsumedNewestFirstWithoutUnsafeLookup() {
        let colours: [Color] = [.red, .green, .blue]
        #expect(PosterArtData.gardenColour(for: 0, newestFirst: colours) == .blue)
        #expect(PosterArtData.gardenColour(for: 2, newestFirst: colours) == .red)
        #expect(PosterArtData.gardenColour(for: 3, newestFirst: colours) == nil)
        #expect(PosterArtData.gardenColour(for: -1, newestFirst: colours) == nil)
    }

    @Test func rhythmDotsRetainStageSpecificCountsAndPhaseColours() {
        let cycle = PosterArtData.rhythmDots(style: .cycle(Array(repeating: .future, count: 28)), weekdayMarker: 0)
        let pregnancy = PosterArtData.rhythmDots(style: .pregnancy(week: 24), weekdayMarker: 0)
        let normal = PosterArtData.rhythmDots(style: .normal, weekdayMarker: 12)
        #expect(cycle.count == 28)
        #expect(cycle.first?.colour == .menstrual)
        #expect(cycle.indices.contains(5) && cycle[5].colour == .follicular)
        #expect(cycle.indices.contains(13) && cycle[13].colour == .midCycle)
        #expect(cycle.indices.contains(16) && cycle[16].colour == .luteal)
        #expect(pregnancy.count == 40)
        #expect(pregnancy.first?.kind == .completed)
        #expect(pregnancy.indices.contains(23) && pregnancy[23].kind == .today)
        #expect(pregnancy.indices.contains(24) && pregnancy[24].kind == .pending)
        #expect(normal.count == 28)
        #expect(normal.indices.contains(12) && normal[12].kind == .today)
    }

    @Test func weekdayMarkerUsesTheSuppliedDateAndCalendar() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let date = try #require(calendar.date(from: DateComponents(year: 2025, month: 5, day: 21, hour: 12)))
        #expect(PosterArtData.weekdayMarker(now: date, calendar: calendar) == 12)
    }
}

struct PosterGradientTests {
    @Test func faceScrimStopsAreMonotonicAndStayBelowTheAlphaCeiling() {
        let stops = InsightsDeckPalette.faceScrimStops
        #expect(stops.map { $0.location } == [0, 0.30, 0.60, 0.82, 1])
        #expect(stops.map { $0.alpha } == [0, 0.28, 0.66, 0.86, 0.92])
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.0.alpha <= $0.1.alpha })
        #expect((stops.last?.alpha ?? 1) <= 0.95)
    }

    @Test func allPosterGradientStopsMatchTheApprovedLocationsAndColours() {
        let cases: [(InsightsCardID, [Double], [Color])] = [
            (.summary, [0, 0.42, 0.74, 1], [InsightsDeckPalette.summaryGradientTop, InsightsDeckPalette.summaryButter, InsightsDeckPalette.summaryGradientMid, InsightsDeckPalette.summaryPetal]),
            (.garden, [0, 0.55, 1], [InsightsDeckPalette.gardenGradientTop, InsightsDeckPalette.gardenGradientMid, InsightsDeckPalette.posterNight]),
            (.macros, [0, 0.55, 1], [InsightsDeckPalette.macrosGradientTop, InsightsDeckPalette.macrosGradientMid, InsightsDeckPalette.macrosPeriwinkle]),
            (.weight, [0, 0.55, 1], [InsightsDeckPalette.weightGradientTop, InsightsDeckPalette.weightGradientMid, InsightsDeckPalette.weightPetal]),
            (.rhythm, [0, 0.48, 1], [InsightsDeckPalette.rhythmGradientTop, InsightsDeckPalette.rhythmGradientMid, InsightsDeckPalette.posterNight])
        ]

        for (card, locations, colors) in cases {
            let stops = InsightsDeckPalette.posterGradient(for: card).stops
            #expect(stops.map { Double($0.location) } == locations)
            #expect(stops.map(\.color) == colors)
        }
    }
}
