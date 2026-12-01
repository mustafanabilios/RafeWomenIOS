import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class InsightsOpenState {
    var phase: InsightsDeckPhase = .browsing
    var openProgress: Double = 0
    var sheetTopFraction: CGFloat = DeckMetrics.closedTopFraction
    var sheetDetent: InsightsSheetDetent = .half
    var isSheetContentMounted = false
    var isSheetTopSettled = false
    var ambientMotionSettled = false

    func beginOpening() {
        phase = .opening
        openProgress = 0
        sheetTopFraction = DeckMetrics.closedTopFraction
        sheetDetent = .half
        isSheetContentMounted = false
        isSheetTopSettled = false
        ambientMotionSettled = false
    }

    func finishOpening() {
        guard phase == .opening else { return }
        phase = .reading
    }

    func beginClosing() {
        phase = .closing
        isSheetTopSettled = false
        ambientMotionSettled = false
    }

    func finishClosing() {
        phase = .browsing
        openProgress = 0
        sheetDetent = .half
        isSheetContentMounted = false
        isSheetTopSettled = true
        ambientMotionSettled = false
    }

    func mountSheetContent() {
        isSheetContentMounted = true
    }

    func unmountSheetContent() {
        isSheetContentMounted = false
    }

    func markSheetTopUnsettled() {
        guard isSheetTopSettled else { return }
        isSheetTopSettled = false
        ambientMotionSettled = false
    }

    func markSheetTopSettled() {
        isSheetTopSettled = true
    }

    func markAmbientMotionSettled() {
        ambientMotionSettled = true
    }

    func pauseAmbientMotion() {
        guard ambientMotionSettled else { return }
        ambientMotionSettled = false
    }
}

enum InsightsOpenTimeline {
    static let posterOpenDuration: TimeInterval = 0.85
    static let posterCloseDuration: TimeInterval = 0.6
    static let sheetContentMountDelay: Duration = .milliseconds(250)
    static let sheetRiseStart: Duration = .milliseconds(430)
    static let sheetLayoutSettleDelay: Duration = .milliseconds(34)
    static let sheetRiseWaitAfterLayout: Duration = .milliseconds(146)
    static let ambientSettleDelay: Duration = .milliseconds(150)
}

enum InsightsOpenGeometry {
    static func posterScale(closedScale: CGFloat, progress: Double) -> CGFloat {
        DeckLayout.lerp(closedScale, 1, DeckLayout.clamp01(progress))
    }

    static func posterCornerRadius(width: CGFloat, progress: Double) -> CGFloat {
        42 * max(width, 0) / 390 * CGFloat(1 - DeckLayout.clamp01(progress))
    }
}

enum InsightsSafeAreaGeometry {
    private static func safeTop(_ inset: CGFloat) -> CGFloat {
        inset.isFinite ? max(inset, 0) : 0
    }

    static func fullSheetTop(safeAreaTopInset: CGFloat) -> CGFloat {
        -safeTop(safeAreaTopInset)
    }

    static func fullSheetTopFraction(safeAreaTopInset: CGFloat, canvasHeight: CGFloat) -> CGFloat {
        guard canvasHeight.isFinite, canvasHeight > 0 else { return 0 }
        return fullSheetTop(safeAreaTopInset: safeAreaTopInset) / canvasHeight
    }

    static func fullContentTopPadding(safeAreaTopInset: CGFloat) -> CGFloat {
        safeTop(safeAreaTopInset) + 23
    }

    static func compactTitleScreenY(safeAreaTopInset: CGFloat) -> CGFloat {
        safeTop(safeAreaTopInset) + 15
    }

    /// Deck geometry is safe-area local; convert the intended screen position back to that origin.
    static func compactTitleLocalY(safeAreaTopInset: CGFloat) -> CGFloat {
        compactTitleScreenY(safeAreaTopInset: safeAreaTopInset) - safeTop(safeAreaTopInset)
    }

    static func backButtonScreenY(safeAreaTopInset: CGFloat) -> CGFloat {
        safeTop(safeAreaTopInset) + 8
    }

    static func backButtonLocalY(safeAreaTopInset: CGFloat) -> CGFloat {
        backButtonScreenY(safeAreaTopInset: safeAreaTopInset) - safeTop(safeAreaTopInset)
    }
}
