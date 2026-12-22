//
//  InsightsCardDetail.swift
//  RafeWomen
//
//  The opened-card controls: the travelling title, back control and sheet.
//  The deck promotes its existing poster slot rather than drawing a second one.
//

import SwiftUI

struct InsightsCardArtInputs {
    let gardenTendedDays: Int
    let gardenColours: [Color]
    let macroOrbScales: [Double]
    let weightTrendPoints: [WeightRecord]
    let rhythmArtStyle: RhythmCardArtStyle

    static func placeholder(for card: InsightsCardID, stage: LifeStage) -> InsightsCardArtInputs {
        InsightsCardArtInputs(
            gardenTendedDays: GardenCardBuilder.minimumTendedDays,
            gardenColours: [],
            macroOrbScales: [],
            weightTrendPoints: [],
            rhythmArtStyle: .forStage(stage)
        )
    }
}

struct InsightsCardDetailPresentation {
    let sheetContent: InsightsSheetContent
}

struct InsightsCardDetail: View {
    let card: InsightsCardID
    let title: String
    let presentation: InsightsCardDetailPresentation
    @Binding var macroExtraGrams: Int
    @Binding var macroRange: MacrosCardRange
    let metrics: DeckMetrics
    let safeAreaTopInset: CGFloat
    let reduceMotion: Bool
    let showsSheetHint: Bool
    let state: InsightsOpenState
    let onClose: () -> Void
    let onSheetDrag: (CGFloat) -> Void
    let onSheetRelease: (InsightsSheetTarget) -> Void
    let onGrabberTap: () -> Void
    let onRetry: () -> Void
    let onOpenLightnessPath: () -> Void
    let onSelectSummaryTile: (SummaryTileModel) -> Void

    @AccessibilityFocusState private var titleFocused: Bool

    private var openProgress: Double { DeckLayout.clamp01(state.openProgress) }
    private var sheetProgress: Double {
        SheetSnapResolver.progressToFull(
            top: state.sheetTopFraction * metrics.canvas.height,
            halfTop: metrics.halfTop
        )
    }
    private var sheetVisibility: Double {
        let closed = Double(DeckMetrics.closedTopFraction)
        let half = Double(DeckMetrics.halfTopFraction)
        let distance = closed - half
        guard distance > 0 else { return 0 }
        return DeckLayout.clamp01((closed - Double(state.sheetTopFraction)) / distance)
    }
    private var titleGeometry: DeckTitleGeometry {
        DeckLayout.titleGeometry(
            open: openProgress,
            sheet: sheetProgress,
            metrics: metrics,
            compactTitleY: InsightsSafeAreaGeometry.compactTitleLocalY(safeAreaTopInset: safeAreaTopInset)
        )
    }
    private var titleInk: Color {
        switch DeckLayout.titleColour(card: card, sheetProgress: sheetProgress) {
        case .cream: InsightsDeckPalette.ink
        case .cardInk(_): InsightsDeckPalette.ink(for: card)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            sheet
            titleLayer
            backButton
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                titleFocused = true
            }
        }
    }

    private var titleLayer: some View {
        Text(title)
            .font(.rafeSerif(metrics.titleFontSize, .semibold))
            .tracking(metrics.titleFontSize * -0.025)
            .foregroundStyle(titleInk)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .scaleEffect(CGFloat(titleGeometry.scale), anchor: .topLeading)
            .offset(x: titleGeometry.x, y: titleGeometry.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
    }

    private var backButton: some View {
        Button(action: onClose) {
            Image(systemName: "chevron.backward")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(InsightsDeckPalette.ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(InsightsDeckPalette.raised.opacity(0.92)))
                .overlay(Circle().strokeBorder(InsightsDeckPalette.ink.opacity(0.10), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.rafePress)
        .padding(.leading, 12)
        .padding(.top, InsightsSafeAreaGeometry.backButtonLocalY(safeAreaTopInset: safeAreaTopInset))
        .opacity(sheetVisibility)
        .allowsHitTesting(sheetVisibility > 0.05)
        .accessibilityHidden(sheetVisibility <= 0.05)
        .accessibilityLabel(Text("Back to the deck"))
    }

    private var sheet: some View {
        InsightsSheet(
            card: card,
            content: presentation.sheetContent,
            isContentMounted: state.isSheetContentMounted,
            macroExtraGrams: $macroExtraGrams,
            macroRange: $macroRange,
            canvas: metrics.canvas,
            topFraction: state.sheetTopFraction,
            halfTopFraction: DeckMetrics.halfTopFraction,
            fullTopFraction: InsightsSafeAreaGeometry.fullSheetTopFraction(
                safeAreaTopInset: safeAreaTopInset,
                canvasHeight: metrics.canvas.height
            ),
            fullContentTopPadding: InsightsSafeAreaGeometry.fullContentTopPadding(
                safeAreaTopInset: safeAreaTopInset
            ),
            safeAreaTopInset: safeAreaTopInset,
            detent: state.sheetDetent,
            showsHint: showsSheetHint,
            reduceMotion: reduceMotion,
            onDrag: onSheetDrag,
            onRelease: onSheetRelease,
            onGrabberTap: onGrabberTap,
            onRetry: onRetry,
            onOpenLightnessPath: onOpenLightnessPath,
            onSelectSummaryTile: onSelectSummaryTile
        )
    }
}

/// The face details remain identical while a card travels between its closed
/// and open poses. The title is deliberately separate because it travels.
struct InsightsCardFaceLayer: View {
    let card: InsightsCardID
    let copy: InsightsCardFaceCopy
    let size: CGSize
    let cornerRadius: CGFloat

    var body: some View {
        let scale = size.width / 390
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return ZStack(alignment: .topLeading) {
            GeometryReader { geometry in
                let scrimColour = InsightsDeckPalette.faceScrimColour(for: card)
                let stops = InsightsDeckPalette.faceScrimStops.map { stop in
                    Gradient.Stop(color: scrimColour.opacity(stop.alpha), location: stop.location)
                }
                LinearGradient(
                    gradient: Gradient(stops: stops),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: geometry.size.width, height: 340 * scale)
                .position(
                    x: geometry.size.width / 2,
                    y: geometry.size.height - 170 * scale
                )
            }
            .accessibilityHidden(true)

            shape.strokeBorder(InsightsDeckPalette.cream.opacity(0.16), lineWidth: 1.4 * scale)

            Text(copy.kicker)
                .font(.rafeSans(15 * scale, .bold))
                .tracking(15 * scale * 0.16)
                .foregroundStyle(InsightsDeckPalette.ink(for: card))
                .padding(.leading, 31 * scale)
                .padding(.top, 34 * scale)

            HStack(alignment: .bottom, spacing: 18 * scale) {
                VStack(alignment: .leading, spacing: 8 * scale) {
                    Text(copy.headline)
                        .font(.rafeSerif(30 * scale, .medium))
                        .italic()
                        .foregroundStyle(InsightsDeckPalette.ink(for: card))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(copy.subtitle)
                        .font(.rafeSans(17 * scale, .semibold))
                        .foregroundStyle(InsightsDeckPalette.ink(for: card))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                Image(systemName: "arrow.forward")
                    .font(.system(size: 26 * scale, weight: .regular))
                    .foregroundStyle(InsightsDeckPalette.inverseInk(for: card))
                    .frame(width: 57 * scale, height: 57 * scale)
                    .background(InsightsDeckPalette.ink(for: card), in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 31 * scale)
            .padding(.bottom, 147 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
