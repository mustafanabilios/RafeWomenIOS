import CoreGraphics
import Foundation
import Testing
@testable import RafeWomen

struct DeckLayoutTests {

    private let metrics = DeckMetrics(canvas: CGSize(width: 390, height: 844))

    // MARK: - Metrics

    @Test func metricsFollowTheDesignCanvas() {
        #expect(abs(metrics.cardWidth - 299.91) < 0.05)
        #expect(abs(metrics.cardHeight - 559.57) < 0.05)
        #expect(metrics.posterSize == CGSize(width: 390, height: 728))
        #expect(abs(metrics.step - 291.99) < 0.05)
        #expect(abs(metrics.windowOrigin.x - 44.85) < 0.05)
        #expect(abs(metrics.windowOrigin.y - 112.25) < 0.05)
        #expect(abs(metrics.halfTop - 318.02) < 0.05)
        #expect(abs(metrics.titleFontSize - 62.01) < 0.05)
        #expect(abs(metrics.coverScale - 1.5083) < 0.01)
        #expect(metrics.canvas.width == 390)
    }

    @Test func aZeroCanvasNeverDividesByZero() {
        let empty = DeckMetrics(canvas: .zero)
        #expect(empty.cardWidth >= 0)
        #expect(empty.cardHeight >= 0)
        #expect(empty.step >= 1)
        #expect(empty.coverScale.isFinite)
    }

    // MARK: - Card transforms

    @Test func theCentredCardIsUntransformed() {
        let centre = DeckLayout.cardTransform(offset: 0)
        #expect(centre.scale == 1)
        #expect(centre.rotationY == 0)
        #expect(centre.opacity == 1)
        #expect(centre.zIndex == 0)
    }

    @Test func neighboursScaleTiltAndFadeByTheSpecedAmounts() {
        let next = DeckLayout.cardTransform(offset: 1)
        #expect(abs(next.scale - 0.9) < 0.0001)
        #expect(abs(next.rotationY + 16) < 0.0001)
        #expect(abs(next.opacity - 0.62) < 0.0001)
        #expect(next.zIndex == -1)

        let previous = DeckLayout.cardTransform(offset: -1)
        #expect(abs(previous.scale - 0.9) < 0.0001)
        #expect(abs(previous.rotationY - 16) < 0.0001)
        #expect(abs(previous.opacity - 0.62) < 0.0001)

        let half = DeckLayout.cardTransform(offset: 0.5)
        #expect(abs(half.scale - 0.95) < 0.0001)
        #expect(abs(half.rotationY + 8) < 0.0001)
        #expect(abs(half.opacity - 0.81) < 0.0001)
        #expect(abs(half.zIndex + 0.5) < 0.0001)
    }

    @Test func transformsCapAtTwoStepsAndVanishBeyondTwoPointTwo() {
        let second = DeckLayout.cardTransform(offset: 2)
        #expect(abs(second.scale - 0.8) < 0.0001)
        #expect(abs(second.rotationY + 32) < 0.0001)
        #expect(abs(second.opacity - 0.24) < 0.0001)

        let far = DeckLayout.cardTransform(offset: 2.5)
        #expect(abs(far.scale - 0.8) < 0.0001)
        #expect(abs(far.rotationY + 32) < 0.0001)
        #expect(far.opacity == 0)

        let veryFar = DeckLayout.cardTransform(offset: -10)
        #expect(abs(veryFar.rotationY - 32) < 0.0001)
        #expect(veryFar.opacity == 0)
    }

    @Test func aNonFiniteOffsetFadesInsteadOfCrashing() {
        let broken = DeckLayout.cardTransform(offset: .nan)
        #expect(broken.opacity == 0)
        #expect(broken.scale == 1)
        #expect(broken.rotationY == 0)
    }

    // MARK: - Parallax

    @Test func parallaxMovesBackAndFrontInOppositeDirections() {
        let none = DeckLayout.parallax(offset: 0)
        #expect(none.back == 0)
        #expect(none.front == 0)

        let forward = DeckLayout.parallax(offset: 1)
        #expect(forward.back == -26)
        #expect(forward.front == 40)

        let back = DeckLayout.parallax(offset: -2)
        #expect(back.back == 52)
        #expect(back.front == -80)

        let far = DeckLayout.parallax(offset: 9)
        #expect(far.back == -78)
        #expect(far.front == 120)
    }

    // MARK: - Paging

    @Test func aLongSwipePagesInItsOwnDirection() {
        #expect(DeckLayout.pagingTarget(dx: -60, velocity: 0, current: 2, count: 5) == 3)
        #expect(DeckLayout.pagingTarget(dx: 60, velocity: 0, current: 2, count: 5) == 1)
    }

    @Test func aShortFlickPagesOnlyWithEnoughVelocity() {
        #expect(DeckLayout.pagingTarget(dx: -20, velocity: -0.6, current: 2, count: 5) == 3)
        #expect(DeckLayout.pagingTarget(dx: -20, velocity: -0.2, current: 2, count: 5) == 2)
        #expect(DeckLayout.pagingTarget(dx: 20, velocity: 0.6, current: 2, count: 5) == 1)
        #expect(DeckLayout.pagingTarget(dx: 20, velocity: 0.2, current: 2, count: 5) == 2)
    }

    @Test func pagingBoundariesAreExact() {
        // dx must be past -12, and velocity strictly past -0.45.
        #expect(DeckLayout.pagingTarget(dx: -12, velocity: -0.9, current: 2, count: 5) == 2)
        #expect(DeckLayout.pagingTarget(dx: -13, velocity: -0.45, current: 2, count: 5) == 2)
        #expect(DeckLayout.pagingTarget(dx: -13, velocity: -0.46, current: 2, count: 5) == 3)
        #expect(DeckLayout.pagingTarget(dx: -50, velocity: 0, current: 2, count: 5) == 2)
        #expect(DeckLayout.pagingTarget(dx: -51, velocity: 0, current: 2, count: 5) == 3)
    }

    @Test func pagingClampsAtTheEnds() {
        #expect(DeckLayout.pagingTarget(dx: 80, velocity: 1.2, current: 0, count: 5) == 0)
        #expect(DeckLayout.pagingTarget(dx: -80, velocity: -1.2, current: 4, count: 5) == 4)
        #expect(DeckLayout.pagingTarget(dx: -80, velocity: -1.2, current: 9, count: 5) == 4)
        #expect(DeckLayout.pagingTarget(dx: -80, velocity: -1.2, current: 2, count: 0) == 0)
    }

    @Test func theEndsResistTheDrag() {
        #expect(abs(DeckLayout.resistedOffset(40, current: 0, count: 5) - 14) < 0.0001)
        #expect(abs(DeckLayout.resistedOffset(-40, current: 4, count: 5) + 14) < 0.0001)
        #expect(DeckLayout.resistedOffset(40, current: 2, count: 5) == 40)
        #expect(DeckLayout.resistedOffset(-40, current: 2, count: 5) == -40)
    }

    @Test func aDragFractionUsesTheDeckStep() {
        #expect(abs(DeckLayout.dragFraction(translation: 146, step: 292) - 0.5) < 0.0001)
        #expect(DeckLayout.dragFraction(translation: 100, step: 0) == 0)
    }

    // MARK: - Travelling title

    @Test func theTitleStartsOnTheScaledCardFace() {
        let geometry = DeckLayout.titleGeometry(open: 0, sheet: 0, metrics: metrics)
        #expect(abs(geometry.x - 68.69) < 0.1)
        #expect(abs(geometry.y - 156.85) < 0.1)
        #expect(abs(geometry.scale - 0.769) < 0.001)
    }

    @Test func theTitleLandsInTheHeroWhenOpen() {
        let geometry = DeckLayout.titleGeometry(open: 1, sheet: 0, metrics: metrics)
        #expect(abs(geometry.x - 22) < 0.05)
        #expect(abs(geometry.y - 226) < 0.05)
        #expect(abs(geometry.scale - 1) < 0.0001)
    }

    @Test func theTitleShrinksIntoTheCompactBarAtFullSheet() {
        let geometry = DeckLayout.titleGeometry(open: 1, sheet: 1, metrics: metrics)
        #expect(abs(geometry.x - 74) < 0.05)
        #expect(abs(geometry.y - 62) < 0.05)
        #expect(abs(geometry.scale - 0.42) < 0.0001)
    }

    @Test func theTitleFollowsTheSheetBetweenTheTwoAnchors() {
        let halfway = DeckLayout.titleGeometry(open: 1, sheet: 0.5, metrics: metrics)
        #expect(abs(halfway.x - 48) < 0.05)
        #expect(abs(halfway.y - 144) < 0.05)
        #expect(abs(halfway.scale - 0.71) < 0.0001)
    }

    @Test func theTitleInterpolatesByOpenProgressToo() {
        let opening = DeckLayout.titleGeometry(open: 0.5, sheet: 0, metrics: metrics)
        #expect(abs(opening.x - 45.35) < 0.1)
        #expect(abs(opening.y - 191.43) < 0.1)
        #expect(abs(opening.scale - 0.8845) < 0.001)
    }

    @Test func titleColourDependsOnlyOnSheetProgress() {
        #expect(DeckLayout.titleColour(card: .summary, sheetProgress: 0) == .cardInk(.summary))
        #expect(DeckLayout.titleColour(card: .garden, sheetProgress: 0.55) == .cardInk(.garden))
        #expect(DeckLayout.titleColour(card: .summary, sheetProgress: 0.56) == .cream)
        #expect(DeckLayout.titleColour(card: .weight, sheetProgress: .nan) == .cardInk(.weight))
    }

    @Test func posterArtFocusMatchesTheDesignAndTracksTheSheet() {
        #expect(InsightsCardArtFocus.offset(card: .summary, sheetProgress: 0) == -289)
        #expect(InsightsCardArtFocus.offset(card: .garden, sheetProgress: 0.5) == -270)
        #expect(InsightsCardArtFocus.offset(card: .macros, sheetProgress: 1) == -255)
        #expect(InsightsCardArtFocus.offset(card: .weight, sheetProgress: 0) == -70)
        #expect(InsightsCardArtFocus.offset(card: .rhythm, sheetProgress: 0.5) == -195)
        #expect(InsightsCardArtFocus.offset(card: .summary, sheetProgress: .nan) == -289)
    }

    @Test func clampsKeepTheProgressInRange() {
        #expect(DeckLayout.clamp01(-2) == 0)
        #expect(DeckLayout.clamp01(2) == 1)
        #expect(DeckLayout.clamp01(0.4) == 0.4)
        #expect(DeckLayout.clamp01(.nan) == 0)
    }

    // MARK: - Gesture resolution

    @Test func pagingGestureIgnoresTheLeftEdgeAndNonBrowsingStates() {
        #expect(DeckPagingGesture.resolve(
            startX: 19,
            translationX: -80,
            velocityX: -1,
            current: 2,
            count: 5,
            phase: .browsing,
            isLockedOut: false
        ) == .none)
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: -80,
            velocityX: -1,
            current: 2,
            count: 5,
            phase: .reading,
            isLockedOut: false
        ) == .none)
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: -80,
            velocityX: -1,
            current: 2,
            count: 5,
            phase: .browsing,
            isLockedOut: true
        ) == .none)
    }

    @Test func pagingGestureSnapsBackOnShortDragAndPagesPastFiftyPoints() {
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: -30,
            velocityX: -0.1,
            current: 2,
            count: 5,
            phase: .browsing,
            isLockedOut: false
        ) == .none)
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: -51,
            velocityX: 0,
            current: 2,
            count: 5,
            phase: .browsing,
            isLockedOut: false
        ) == .target(3))
    }

    @Test func pagingGestureUsesTheFlickVelocityThreshold() {
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: -13,
            velocityX: -0.5,
            current: 2,
            count: 5,
            phase: .browsing,
            isLockedOut: false
        ) == .target(3))
    }

    @Test func pagingGestureRubberBandsAtTheFirstAndLastCards() {
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: 51,
            velocityX: 0,
            current: 0,
            count: 5,
            phase: .browsing,
            isLockedOut: false
        ) == .none)
        #expect(DeckPagingGesture.resolve(
            startX: 40,
            translationX: -51,
            velocityX: 0,
            current: 4,
            count: 5,
            phase: .browsing,
            isLockedOut: false
        ) == .none)
    }

    // MARK: - Open transition

    @Test func openFaceFadesOutAndReturnsDuringTheClosingWindow() {
        #expect(InsightsOpenFace.opacity(progress: 0) == 1)
        #expect(InsightsOpenFace.opacity(progress: 0.125) == 0.5)
        #expect(InsightsOpenFace.opacity(progress: 0.25) == 0)
        #expect(InsightsOpenFace.opacity(progress: 0.7) == 0)
        #expect(InsightsOpenFace.closingOpacity(progress: 0.55) == 0)
        #expect(abs(InsightsOpenFace.closingOpacity(progress: 0.325) - 0.5) < 0.0001)
        #expect(InsightsOpenFace.closingOpacity(progress: 0) == 1)
    }

    @Test func openingNeighbourTransformMovesAwayAndReversesByProgress() {
        let atStart = InsightsOpenNeighbours.transform(offset: 1, step: 292, progress: 0)
        #expect(atStart.translationX == 292)
        #expect(atStart.scale == 0.9)
        #expect(atStart.rotationY == -16)
        #expect(atStart.opacity == 0.62)

        let halfway = InsightsOpenNeighbours.transform(offset: 1, step: 292, progress: 0.5)
        #expect(halfway.translationX == 328.5)
        #expect(abs(halfway.scale - 0.85) < 0.0001)
        #expect(halfway.rotationY == -8)
        #expect(halfway.opacity == 0.31)

        let fullyOpen = InsightsOpenNeighbours.transform(offset: 1, step: 292, progress: 1)
        #expect(fullyOpen.translationX == 365)
        #expect(fullyOpen.scale == 0.8)
        #expect(fullyOpen.rotationY == 0)
        #expect(fullyOpen.opacity == 0)
    }

    @Test @MainActor func openStateTransitionsKeepTheSinglePromotedPosterConsistent() {
        let state = InsightsOpenState()
        #expect(state.phase == .browsing)
        #expect(state.openProgress == 0)

        state.beginOpening()
        #expect(state.phase == .opening)
        #expect(state.openProgress == 0)
        #expect(!state.isSheetContentMounted)
        state.openProgress = 0.5
        state.mountSheetContent()
        state.finishOpening()
        #expect(state.phase == .reading)
        #expect(state.openProgress == 0.5)
        #expect(state.isSheetContentMounted)

        state.markSheetTopSettled()
        state.markAmbientMotionSettled()
        #expect(state.ambientMotionSettled)
        state.markSheetTopUnsettled()
        #expect(!state.ambientMotionSettled)
        #expect(!state.isSheetTopSettled)

        state.beginClosing()
        #expect(state.phase == .closing)
        state.finishClosing()
        #expect(state.phase == .browsing)
        #expect(state.openProgress == 0)
        #expect(!state.isSheetContentMounted)
        #expect(state.sheetDetent == .half)
    }

    @Test func posterScaleAndCornerRadiusSweepMonotonicallyAcrossOpenProgress() {
        let closedScale: CGFloat = 0.769
        var previousScale = closedScale
        var previousRadius: CGFloat = 42
        for step in 0...20 {
            let progress = Double(step) / 20
            let scale = InsightsOpenGeometry.posterScale(closedScale: closedScale, progress: progress)
            let radius = InsightsOpenGeometry.posterCornerRadius(width: 390, progress: progress)
            #expect(scale.isFinite && radius.isFinite)
            #expect(scale >= previousScale)
            #expect(radius <= previousRadius)
            previousScale = scale
            previousRadius = radius
        }
        #expect(InsightsOpenGeometry.posterScale(closedScale: closedScale, progress: 0) == closedScale)
        #expect(InsightsOpenGeometry.posterScale(closedScale: closedScale, progress: 1) == 1)
        #expect(InsightsOpenGeometry.posterCornerRadius(width: 390, progress: 1) == 0)
    }

    @Test func fullSheetGeometryExtendsUnderTheSafeAreaWithoutMovingCompactControlsTwice() {
        #expect(InsightsSafeAreaGeometry.fullSheetTop(safeAreaTopInset: 59) == -59)
        #expect(abs(InsightsSafeAreaGeometry.fullSheetTopFraction(safeAreaTopInset: 59, canvasHeight: 844) + 59.0 / 844) < 0.0001)
        #expect(InsightsSafeAreaGeometry.fullContentTopPadding(safeAreaTopInset: 59) == 82)
        #expect(InsightsSafeAreaGeometry.compactTitleLocalY(safeAreaTopInset: 59) == 15)
        #expect(InsightsSafeAreaGeometry.backButtonLocalY(safeAreaTopInset: 59) == 8)
        let compactTitle = DeckLayout.titleGeometry(
            open: 1,
            sheet: 1,
            metrics: metrics,
            compactTitleY: InsightsSafeAreaGeometry.compactTitleLocalY(safeAreaTopInset: 59)
        )
        #expect(compactTitle.y == 15)
        #expect(InsightsSafeAreaGeometry.fullSheetTop(safeAreaTopInset: .nan) == 0)
        #expect(InsightsSafeAreaGeometry.fullSheetTopFraction(safeAreaTopInset: 59, canvasHeight: 0) == 0)
    }

    @Test func contentMountAndSheetRiseKeepTheirSeparatedSchedule() {
        #expect(InsightsOpenTimeline.posterOpenDuration == 0.85)
        #expect(InsightsOpenTimeline.posterCloseDuration == 0.6)
        #expect(InsightsOpenTimeline.sheetContentMountDelay == .milliseconds(250))
        #expect(InsightsOpenTimeline.sheetLayoutSettleDelay == .milliseconds(34))
        #expect(InsightsOpenTimeline.sheetRiseWaitAfterLayout == .milliseconds(146))
        #expect(
            InsightsOpenTimeline.sheetContentMountDelay
                + InsightsOpenTimeline.sheetLayoutSettleDelay
                + InsightsOpenTimeline.sheetRiseWaitAfterLayout
                == InsightsOpenTimeline.sheetRiseStart
        )
        #expect(InsightsOpenTimeline.ambientSettleDelay == .milliseconds(150))
    }
}



struct InsightsTitleHandoffTests {
    private let canvases = [
        CGSize(width: 390, height: 844),
        CGSize(width: 393, height: 852),
        CGSize(width: 430, height: 932),
        CGSize(width: 375, height: 667)
    ]

    @Test func closedSlotTitleMatchesTheTravellingTitleAcrossCanvasSizes() {
        for canvas in canvases {
            let metrics = DeckMetrics(canvas: canvas)
            let scale = metrics.closedCardScale
            let title = DeckLayout.titleGeometry(open: 0, sheet: 0, metrics: metrics)
            let posterTop = metrics.cardCenter.y - metrics.posterSize.height * scale / 2
            let verticalCorrection = (
                metrics.posterSize.height * scale - metrics.cardHeight
            ) / max(scale * 2, 0.001)
            let slotTitle = CGPoint(
                x: metrics.cardCenter.x - metrics.posterSize.width * scale / 2
                    + 31.0 / 390.0 * metrics.canvas.width * scale,
                y: posterTop + (58.0 / 390.0 * metrics.canvas.width + verticalCorrection) * scale
            )

            #expect(abs(slotTitle.x - title.x) < 0.5)
            #expect(abs(slotTitle.y - title.y) < 0.5)
            #expect(abs(metrics.titleFontSize * scale - metrics.titleFontSize * title.scale) < 0.001)
        }
    }

    @Test func onlyTheSheetTitleAndBackButtonAreAboveThePromotedPoster() {
        #expect(InsightsOpenStackOrder.abovePoster == [.sheet, .title, .backButton])
        #expect(!InsightsOpenStackOrder.abovePoster.contains(.veil))
    }

    @Test func summaryTitleColourUsesItsInkUntilTheSheetPassesTheThreshold() {
        #expect(DeckLayout.titleColour(card: .summary, sheetProgress: 0) == .cardInk(.summary))
        #expect(DeckLayout.titleColour(card: .summary, sheetProgress: 0.55) == .cardInk(.summary))
        #expect(DeckLayout.titleColour(card: .summary, sheetProgress: 0.5501) == .cream)
    }

    @Test func gardenTitleColourUsesItsInkUntilTheSheetPassesTheThreshold() {
        #expect(DeckLayout.titleColour(card: .garden, sheetProgress: 0) == .cardInk(.garden))
        #expect(DeckLayout.titleColour(card: .garden, sheetProgress: 0.55) == .cardInk(.garden))
        #expect(DeckLayout.titleColour(card: .garden, sheetProgress: 0.5501) == .cream)
    }

    @Test func macrosTitleColourUsesItsInkUntilTheSheetPassesTheThreshold() {
        #expect(DeckLayout.titleColour(card: .macros, sheetProgress: 0) == .cardInk(.macros))
        #expect(DeckLayout.titleColour(card: .macros, sheetProgress: 0.55) == .cardInk(.macros))
        #expect(DeckLayout.titleColour(card: .macros, sheetProgress: 0.5501) == .cream)
    }

    @Test func weightTitleColourUsesItsInkUntilTheSheetPassesTheThreshold() {
        #expect(DeckLayout.titleColour(card: .weight, sheetProgress: 0) == .cardInk(.weight))
        #expect(DeckLayout.titleColour(card: .weight, sheetProgress: 0.55) == .cardInk(.weight))
        #expect(DeckLayout.titleColour(card: .weight, sheetProgress: 0.5501) == .cream)
    }

    @Test func rhythmTitleColourUsesItsInkUntilTheSheetPassesTheThreshold() {
        #expect(DeckLayout.titleColour(card: .rhythm, sheetProgress: 0) == .cardInk(.rhythm))
        #expect(DeckLayout.titleColour(card: .rhythm, sheetProgress: 0.55) == .cardInk(.rhythm))
        #expect(DeckLayout.titleColour(card: .rhythm, sheetProgress: 0.5501) == .cream)
    }
}
