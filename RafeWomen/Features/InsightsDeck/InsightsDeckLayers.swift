import SwiftUI

struct InsightsOpenStateBoundary<Content: View>: View {
    let state: InsightsOpenState
    private let content: (InsightsOpenState) -> Content

    init(state: InsightsOpenState, @ViewBuilder content: @escaping (InsightsOpenState) -> Content) {
        self.state = state
        self.content = content
    }

    var body: some View {
        content(state)
    }
}

struct OpenedCardLayer<Content: View>: View {
    let card: InsightsCardID
    let openedCard: InsightsCardID?
    let offset: Double
    let step: CGFloat
    let metrics: DeckMetrics
    let baseTransform: DeckCardTransform
    let dealScale: CGFloat
    let dealOpacity: Double
    let isCurrent: Bool
    let isLocked: Bool
    let isLockedOut: Bool
    let rendersArt: Bool
    let reduceMotion: Bool
    let isVisible: Bool
    let sceneIsActive: Bool
    let isLowPowerModeEnabled: Bool
    let introIsShowing: Bool
    let state: InsightsOpenState
    private let content: (Double, Bool, Bool, CGFloat) -> Content

    init(
        card: InsightsCardID,
        openedCard: InsightsCardID?,
        offset: Double,
        step: CGFloat,
        metrics: DeckMetrics,
        baseTransform: DeckCardTransform,
        dealScale: CGFloat,
        dealOpacity: Double,
        isCurrent: Bool,
        isLocked: Bool,
        isLockedOut: Bool,
        rendersArt: Bool,
        reduceMotion: Bool,
        isVisible: Bool,
        sceneIsActive: Bool,
        isLowPowerModeEnabled: Bool,
        introIsShowing: Bool,
        state: InsightsOpenState,
        @ViewBuilder content: @escaping (Double, Bool, Bool, CGFloat) -> Content
    ) {
        self.card = card
        self.openedCard = openedCard
        self.offset = offset
        self.step = step
        self.metrics = metrics
        self.baseTransform = baseTransform
        self.dealScale = dealScale
        self.dealOpacity = dealOpacity
        self.isCurrent = isCurrent
        self.isLocked = isLocked
        self.isLockedOut = isLockedOut
        self.rendersArt = rendersArt
        self.reduceMotion = reduceMotion
        self.isVisible = isVisible
        self.sceneIsActive = sceneIsActive
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.introIsShowing = introIsShowing
        self.state = state
        self.content = content
    }

    var body: some View {
        let isPromoted = openedCard == card
        let progress = isPromoted ? DeckLayout.clamp01(state.openProgress) : 0
        let isClosing = isPromoted && state.phase == .closing
        let neighbour = openedCard != nil && !isPromoted
            ? InsightsOpenNeighbours.transform(offset: offset, step: step, progress: state.openProgress)
            : nil
        let baseScale = metrics.closedCardScale * CGFloat(reduceMotion ? 1 : baseTransform.scale) * dealScale
        let scale = isPromoted
            ? InsightsOpenGeometry.posterScale(closedScale: baseScale, progress: progress)
            : metrics.closedCardScale * CGFloat(reduceMotion ? 1 : (neighbour?.scale ?? baseTransform.scale)) * dealScale
        let x = isPromoted
            ? DeckLayout.lerp(metrics.cardCenter.x, metrics.canvas.width / 2, progress)
            : metrics.cardCenter.x
        let y = isPromoted
            ? DeckLayout.lerp(metrics.cardCenter.y, metrics.posterSize.height / 2, progress)
            : metrics.cardCenter.y
        let rotation = reduceMotion
            ? 0
            : (isPromoted
                ? DeckLayout.lerp(baseTransform.rotationY, 0, progress)
                : neighbour?.rotationY ?? baseTransform.rotationY)
        let opacity = (isPromoted
            ? 1
            : (openedCard == nil ? baseTransform.opacity : (neighbour?.opacity ?? 0))) * dealOpacity
        let sheetProgress = isPromoted
            ? SheetSnapResolver.progressToFull(
                top: state.sheetTopFraction * metrics.canvas.height,
                halfTop: metrics.halfTop
            )
            : 0
        let artOffset = isPromoted
            ? CGFloat(progress) * InsightsCardArtFocus.offset(card: card, sheetProgress: sheetProgress)
            : 0
        let cornerRadius = InsightsOpenGeometry.posterCornerRadius(
            width: metrics.posterSize.width,
            progress: progress
        )
        let faceOpacity = isClosing
            ? InsightsOpenFace.closingOpacity(progress: progress)
            : InsightsOpenFace.opacity(progress: progress)
        let artIsActive = canAnimateArt(progress: progress)

        return ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(InsightsDeckPalette.nightPine.opacity(0.001))
                .frame(width: metrics.posterSize.width, height: metrics.posterSize.height)
                .shadow(
                    color: InsightsDeckPalette.nightPine.opacity(0.65),
                    radius: 24 * metrics.posterSize.width / 390,
                    y: 18 * metrics.posterSize.width / 390
                )
                .opacity(isPromoted ? faceOpacity : opacity)

            content(progress, isClosing, artIsActive, cornerRadius)
                .frame(width: metrics.posterSize.width, height: metrics.posterSize.height)
                .opacity(opacity)
        }
        .frame(width: metrics.posterSize.width, height: metrics.posterSize.height)
        .scaleEffect(scale)
        .rotation3DEffect(
            .degrees(rotation),
            axis: (x: 0, y: 1, z: 0),
            anchor: .center,
            perspective: 0.43
        )
        .position(x: x, y: y)
        .offset(
            x: isPromoted ? 0 : (neighbour?.translationX ?? CGFloat(offset) * step),
            y: artOffset
        )
        .zIndex(isPromoted ? 100 : baseTransform.zIndex)
        .allowsHitTesting(state.phase == .browsing && !isLockedOut)
        .accessibilityHidden(state.phase != .browsing || abs(offset) > 0.5)
    }

    private func canAnimateArt(progress: Double) -> Bool {
        guard isCurrent, !isLocked, isVisible, sceneIsActive,
              !reduceMotion, !isLowPowerModeEnabled, !introIsShowing else { return false }
        switch state.phase {
        case .browsing:
            return true
        case .opening, .closing:
            return false
        case .reading:
            guard state.ambientMotionSettled, state.isSheetTopSettled else { return false }
            return state.sheetTopFraction > DeckMetrics.halfTopFraction * 0.6
        }
    }
}
