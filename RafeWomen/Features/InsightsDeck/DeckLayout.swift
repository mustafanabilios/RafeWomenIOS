//
//  DeckLayout.swift
//  RafeWomen
//
//  Pure geometry for the Insights Deck (docs/InsightsDeck/SPEC.md).
//  Every number is a fraction of the container, so the composition holds
//  on every phone and in both orientations. No views, no dates, no state.
//

import CoreGraphics

enum DeckTitleColour: Equatable {
    case cream
    case cardInk(InsightsCardID)
}

enum InsightsOpenStackOrder {
    enum Layer: Equatable {
        case sheet
        case title
        case backButton
        case veil
    }

    static let abovePoster: [Layer] = [.sheet, .title, .backButton]
}

/// The deck's fixed geometry, derived from the 390 x 844 design canvas.
struct DeckMetrics: Equatable {

    // Closed card window: x 45, y 112, w 300, h 560 (radius 32).
    static let windowX: CGFloat = 0.115                 //  45 / 390
    static let windowY: CGFloat = 0.133                 // 112 / 844
    static let windowWidth: CGFloat = 0.769             // 300 / 390
    static let windowHeight: CGFloat = 0.663            // 560 / 844
    static let cornerRadius: CGFloat = 32
    /// Deck step: 292 / 390.
    static let stepFraction: CGFloat = 0.7487
    /// Half detent: top at 318 / 844.
    static let halfTopFraction: CGFloat = 0.3768
    /// The closed sheet rests just past the bottom edge.
    static let closedTopFraction: CGFloat = 1.06
    /// The travelling title is 62 pt on a 390 pt canvas.
    static let titleFontFraction: CGFloat = 0.159
    /// The full-detent drag zone at the top of the sheet, in points.
    static let handleZoneHeight: CGFloat = 104

    /// The header's bottom edge on a tall phone, where the card stands clear
    /// of it by itself.
    static let headerBottom: CGFloat = 64
    /// Where the header's two lines really end, and a little air. A card that
    /// has to fit the page stops here, so it never covers the second line.
    static let headerClearance: CGFloat = 82
    /// The page dots under the card, when no bar floats over the page.
    static let dotsRoom: CGFloat = 44

    let canvas: CGSize
    /// True where the tabs stand on the side (an iPhone Duo, an open book),
    /// so the card can use the whole height of the page.
    let bottomIsFree: Bool

    init(canvas: CGSize, bottomIsFree: Bool = false) {
        self.canvas = CGSize(width: max(canvas.width, 1), height: max(canvas.height, 1))
        self.bottomIsFree = bottomIsFree
    }

    /// Where the closed card's middle sits.
    private var centerY: CGFloat {
        guard bottomIsFree else { return canvas.height * (Self.windowY + Self.windowHeight / 2) }
        let middle = (Self.headerClearance + canvas.height - Self.dotsRoom) / 2
        // On an iPad held upright the card stays up beside its story.
        let underHeader = Self.headerClearance + 16 + naturalCardHeight / 2
        return max(min(middle, underHeader), 1)
    }
    /// The line the closed card may not cross.
    private var ceiling: CGFloat {
        let standsClear = !bottomIsFree && centerY - naturalCardHeight / 2 >= Self.headerBottom
        return standsClear ? Self.headerBottom : Self.headerClearance
    }
    /// The card as it is really drawn: the 390 x 728 poster at card width.
    private var naturalCardHeight: CGFloat {
        canvas.width * Self.windowWidth * 728 / 390
    }
    /// 1 on every tall phone. On a page that is short for its width the
    /// closed card shrinks to stay under the header.
    var fit: CGFloat {
        let room = max((centerY - ceiling) * 2, 1)
        return min(1, room / max(naturalCardHeight, 1))
    }

    var cardWidth: CGFloat { canvas.width * Self.windowWidth * fit }
    var cardHeight: CGFloat {
        bottomIsFree ? naturalCardHeight * fit : canvas.height * Self.windowHeight
    }
    var cardCornerRadius: CGFloat { Self.cornerRadius }
    /// The 390 × 728 artwork canvas is scaled into the closed card window by width.
    var closedCardScale: CGFloat { cardWidth / max(canvas.width, 1) }
    var posterSize: CGSize {
        CGSize(width: canvas.width, height: canvas.width * 728 / 390)
    }
    var step: CGFloat { max(canvas.width * Self.stepFraction * fit, 1) }
    var windowOrigin: CGPoint {
        CGPoint(x: cardCenter.x - cardWidth / 2, y: cardCenter.y - cardHeight / 2)
    }
    var cardCenter: CGPoint {
        CGPoint(x: canvas.width * (Self.windowX + Self.windowWidth / 2), y: centerY)
    }
    /// The page dots, just under the card.
    var dotsTop: CGFloat {
        bottomIsFree
            ? centerY + naturalCardHeight * fit / 2 + 14
            : windowOrigin.y + cardHeight + 18
    }
    var halfTop: CGFloat { canvas.height * Self.halfTopFraction }
    var titleFontSize: CGFloat { canvas.width * Self.titleFontFraction }
    /// The scale that grows the closed window into a full-bleed poster.
    var coverScale: CGFloat {
        max(canvas.width / max(cardWidth, 1), canvas.height / max(cardHeight, 1))
    }
}

struct DeckCardTransform: Equatable {
    var scale: Double
    var rotationY: Double
    var opacity: Double
    var zIndex: Double
}

struct DeckParallax: Equatable {
    var back: CGFloat
    var front: CGFloat
}

/// The travelling title's anchor: its top-leading corner, in canvas points,
/// plus the scale it shrinks to on the way into the compact bar.
struct DeckTitleGeometry: Equatable {
    var x: CGFloat
    var y: CGFloat
    var scale: Double
}

enum DeckLayout {

    static let neighbourScaleDrop: Double = 0.1        // per step, capped at 2
    static let rotationPerStep: Double = 16            // degrees
    static let maxRotation: Double = 32
    static let opacityDropPerStep: Double = 0.38
    /// Neighbours beyond this many steps are invisible and not rendered.
    static let hiddenBeyond: Double = 2.2
    static let backParallax: CGFloat = 26
    static let frontParallax: CGFloat = 40

    static let pageDistance: CGFloat = 50              // pt
    static let flickDistance: CGFloat = 12             // pt
    static let flickVelocity: CGFloat = 0.45           // pt per millisecond
    static let edgeResistance: CGFloat = 0.35
    static let rubberBandAtEnds: CGFloat = 0.35

    // Title anchors. The face anchor is an offset inside the card window,
    // the other two are positions on the 390 x 844 canvas.
    static let faceOffset = CGPoint(x: 31, y: 58)
    static let heroAnchor = CGPoint(x: 22, y: 226)
    static let compactAnchor = CGPoint(x: 74, y: 62)
    static let compactScale: Double = 0.42
    static let creamTitleThreshold: Double = 0.55

    // MARK: - Cards

    /// `offset` is measured in deck steps: 0 is the centred card, 1 the
    /// next one, and fractional values come from a live drag.
    static func cardTransform(offset d: Double) -> DeckCardTransform {
        guard d.isFinite else {
            return DeckCardTransform(scale: 1, rotationY: 0, opacity: 0, zIndex: 0)
        }
        let magnitude = min(abs(d), 2)
        let scale = 1 - neighbourScaleDrop * magnitude
        let rotation = min(max(-d * rotationPerStep, -maxRotation), maxRotation)
        let opacity = abs(d) >= hiddenBeyond ? 0 : 1 - opacityDropPerStep * magnitude
        return DeckCardTransform(scale: scale, rotationY: rotation, opacity: opacity, zIndex: -magnitude)
    }

    static func parallax(offset d: Double) -> DeckParallax {
        guard d.isFinite else { return DeckParallax(back: 0, front: 0) }
        let clamped = min(max(d, -3), 3)
        return DeckParallax(
            back: -CGFloat(clamped) * backParallax,
            front: CGFloat(clamped) * frontParallax
        )
    }

    /// Which card the finger is dragging toward. `velocity` is pt per ms,
    /// positive to the right.
    static func pagingTarget(dx: CGFloat, velocity: CGFloat, current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let clampedCurrent = min(max(current, 0), count - 1)
        if dx < -pageDistance || (dx < -flickDistance && velocity < -flickVelocity) {
            return min(clampedCurrent + 1, count - 1)
        }
        if dx > pageDistance || (dx > flickDistance && velocity > flickVelocity) {
            return max(clampedCurrent - 1, 0)
        }
        return clampedCurrent
    }

    /// The first and last cards only give 35 % of the drag, so the deck
    /// feels like it ends rather than snapping.
    static func resistedOffset(_ dx: CGFloat, current: Int, count: Int) -> CGFloat {
        guard count > 0, dx.isFinite else { return dx }
        if current <= 0 && dx > 0 { return dx * rubberBandAtEnds }
        if current >= count - 1 && dx < 0 { return dx * rubberBandAtEnds }
        return dx
    }

    static func dragFraction(translation: CGFloat, step: CGFloat) -> Double {
        guard step > 0, translation.isFinite else { return 0 }
        return Double(translation / step)
    }

    // MARK: - Travelling title

    /// Interpolates the title from the card face (closed) through the hero
    /// (open, half sheet) into the compact bar (full sheet).
    ///
    /// - Parameters:
    ///   - open: 0 closed, 1 fully open.
    ///   - sheet: 0 at the half detent, 1 at full — this is what makes the
    ///     title follow the finger while the sheet is dragged.
    static func titleGeometry(
        open: Double,
        sheet: Double,
        metrics: DeckMetrics,
        compactTitleY: CGFloat? = nil
    ) -> DeckTitleGeometry {
        let openT = clamp01(open)
        let sheetT = clamp01(sheet)
        let canvas = metrics.canvas
        let closedScale = Double(metrics.closedCardScale)
        let faceX = metrics.windowOrigin.x
            + canvas.width * CGFloat(faceOffset.x) / 390 * metrics.closedCardScale
        let faceY = metrics.windowOrigin.y
            + canvas.width * CGFloat(faceOffset.y) / 390 * metrics.closedCardScale
        let heroX = canvas.width * CGFloat(heroAnchor.x) / 390
        let heroY = canvas.height * CGFloat(heroAnchor.y) / 844
        let compactX = canvas.width * CGFloat(compactAnchor.x) / 390
        let compactY = compactTitleY ?? canvas.height * CGFloat(compactAnchor.y) / 844

        let heroStageX = lerp(faceX, heroX, openT)
        let heroStageY = lerp(faceY, heroY, openT)
        let heroStageScale = lerp(closedScale, 1, openT)
        return DeckTitleGeometry(
            x: lerp(heroStageX, compactX, sheetT),
            y: lerp(heroStageY, compactY, sheetT),
            scale: lerp(heroStageScale, compactScale, sheetT)
        )
    }

    static func titleColour(card: InsightsCardID, sheetProgress: Double) -> DeckTitleColour {
        clamp01(sheetProgress) > creamTitleThreshold ? .cream : .cardInk(card)
    }

    // MARK: - Helpers

    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(t)
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}


/// The art focal point follows the source design's per-card crop while the sheet moves.
enum InsightsCardArtFocus {
    static func offset(card: InsightsCardID, sheetProgress: Double) -> CGFloat {
        let focus: CGFloat
        switch card {
        case .summary: focus = -289
        case .garden: focus = -245
        case .macros: focus = -205
        case .weight: focus = -70
        case .rhythm: focus = -170
        }
        return focus - 50 * CGFloat(DeckLayout.clamp01(sheetProgress))
    }
}



enum InsightsDeckPhase: Equatable {
    case browsing
    case opening
    case reading
    case closing
}

enum DeckPagingGesture {
    enum PagingResult: Equatable {
        case none
        case target(Int)
    }

    /// The edge exclusion and resistance are resolved before the existing
    /// paging thresholds. `velocityX` is measured in points per millisecond.
    static func resolve(
        startX: CGFloat,
        translationX: CGFloat,
        velocityX: CGFloat,
        current: Int,
        count: Int,
        phase: InsightsDeckPhase,
        isLockedOut: Bool
    ) -> PagingResult {
        guard phase == .browsing,
              !isLockedOut,
              startX.isFinite,
              startX >= 20,
              translationX.isFinite,
              velocityX.isFinite,
              count > 0 else { return .none }

        let clampedCurrent = min(max(current, 0), count - 1)
        let resisted = DeckLayout.resistedOffset(
            translationX,
            current: clampedCurrent,
            count: count
        )
        let target = DeckLayout.pagingTarget(
            dx: resisted,
            velocity: velocityX,
            current: clampedCurrent,
            count: count
        )
        return target == clampedCurrent ? .none : .target(target)
    }
}

enum InsightsOpenFace {
    static func opacity(progress: Double) -> Double {
        1 - DeckLayout.clamp01(DeckLayout.clamp01(progress) / 0.25)
    }

    static func closingOpacity(progress: Double) -> Double {
        DeckLayout.clamp01((0.55 - DeckLayout.clamp01(progress)) / 0.45)
    }
}

struct InsightsOpenNeighbourTransform: Equatable {
    let translationX: CGFloat
    let scale: Double
    let rotationY: Double
    let opacity: Double
}

enum InsightsOpenNeighbours {
    static func transform(offset: Double, step: CGFloat, progress: Double) -> InsightsOpenNeighbourTransform {
        let safeOffset = offset.isFinite ? offset : 0
        let safeStep = step.isFinite ? max(step, 0) : 0
        let progress = DeckLayout.clamp01(progress)
        let base = DeckLayout.cardTransform(offset: safeOffset)
        let startX = CGFloat(safeOffset) * safeStep
        return InsightsOpenNeighbourTransform(
            translationX: DeckLayout.lerp(startX, startX * 1.25, progress),
            scale: DeckLayout.lerp(base.scale, 0.8, progress),
            rotationY: DeckLayout.lerp(base.rotationY, 0, progress),
            opacity: DeckLayout.lerp(base.opacity, 0, progress)
        )
    }
}
