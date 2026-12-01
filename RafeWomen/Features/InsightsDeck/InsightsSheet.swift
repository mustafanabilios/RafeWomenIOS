//
//  InsightsSheet.swift
//  RafeWomen
//
//  The deck's two-detent sheet: drag anywhere at half, and at full only
//  from the top handle zone or by pulling down when the content is at the
//  top. The sheet is moved with a single offset — it is never re-laid out
//  while it moves (RULES B3).
//

import SwiftUI

/// "Swipe up for more" appears on the first openings only.
enum InsightsSheetHint {
    static let key = "rafe.insightsDeck.sheetHintCount.v1"
    static let openingsToShow = 2

    static func shouldShow(defaults: UserDefaults = .standard) -> Bool {
        defaults.integer(forKey: key) < openingsToShow
    }

    /// Counts one opening and answers whether this one shows the hint.
    @discardableResult
    static func takeOpen(defaults: UserDefaults = .standard) -> Bool {
        let shows = shouldShow(defaults: defaults)
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
        return shows
    }
}

struct InsightsSheet: View {
    let card: InsightsCardID
    let content: InsightsSheetContent
    let isContentMounted: Bool
    @Binding var macroExtraGrams: Int
    @Binding var macroRange: MacrosCardRange
    let canvas: CGSize
    let topFraction: CGFloat
    let halfTopFraction: CGFloat
    let fullTopFraction: CGFloat
    let fullContentTopPadding: CGFloat
    let safeAreaTopInset: CGFloat
    let detent: InsightsSheetDetent
    let showsHint: Bool
    let reduceMotion: Bool
    let onDrag: (CGFloat) -> Void
    let onRelease: (InsightsSheetTarget) -> Void
    let onGrabberTap: () -> Void
    let onRetry: () -> Void
    let onOpenLightnessPath: () -> Void
    let onSelectSummaryTile: (SummaryTileModel) -> Void

    @State private var dragStartFraction: CGFloat?
    @State private var isDraggingSheet = false
    @State private var contentAtTop = true

    private var top: CGFloat { topFraction * canvas.height }
    private var halfTop: CGFloat { halfTopFraction * canvas.height }
    private var progressToFull: Double {
        SheetSnapResolver.progressToFull(top: top, halfTop: halfTop)
    }
    private var cornerRadius: CGFloat { 32 * CGFloat(1 - progressToFull) }
    private var isOffscreen: Bool { topFraction > halfTopFraction + 0.2 }
    private var showsHintChrome: Bool { showsHint && detent == .half }
    private var contentTopPadding: CGFloat {
        DeckLayout.lerp(20, fullContentTopPadding, progressToFull)
    }

    private var surface: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: cornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: cornerRadius,
            style: .continuous
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            surface.fill(InsightsDeckPalette.deepMoss)

            if isContentMounted {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: 36)
                        .accessibilityHidden(true)
                    ScrollView(showsIndicators: false) {
                        InsightsSheetBody(
                            content: content,
                            macroExtraGrams: $macroExtraGrams,
                            macroRange: $macroRange,
                            reduceMotion: reduceMotion,
                            onRetry: onRetry,
                            onOpenLightnessPath: onOpenLightnessPath,
                            onSelectSummaryTile: onSelectSummaryTile
                        )
                        .equatable()
                        .padding(.horizontal, 22)
                        .padding(.top, contentTopPadding)
                        .padding(.bottom, 160)
                    }
                    .scrollDisabled(isDraggingSheet)
                    .onScrollGeometryChange(
                        for: CGFloat.self,
                        of: { geometry in
                            geometry.contentOffset.y + geometry.contentInsets.top
                        },
                        action: { _, offset in
                            contentAtTop = offset <= 0.5
                        }
                    )
                }

                tintBand
                headerBand
                hintChrome
            }
            grabber
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .top)
        .clipShape(surface)
        .overlay {
            surface.strokeBorder(InsightsDeckPalette.cream.opacity(0.08), lineWidth: 1)
        }
        .offset(y: top)
        .contentShape(Rectangle())
        .simultaneousGesture(sheetDrag)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Expand")) {
            if detent != .full { onGrabberTap() }
        }
        .accessibilityAction(named: Text("Collapse")) {
            if detent == .full { onGrabberTap() }
        }
        .accessibilityHidden(isOffscreen)
    }

    // MARK: - Pieces

    private var grabber: some View {
        Button(action: onGrabberTap) {
            Capsule()
                .fill(InsightsDeckPalette.cream.opacity(0.32))
                .frame(width: 40, height: 4)
                .frame(width: 100, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .offset(y: safeAreaTopInset * CGFloat(progressToFull))
        .accessibilityLabel(Text(detent == .full ? "Collapse this card" : "Expand this card"))
        .accessibilityHint(Text("Moves the sheet between half and full height"))
    }

    private var tintBand: some View {
        LinearGradient(
            colors: [InsightsDeckPalette.sheetTint(for: card), .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 200)
        .frame(maxWidth: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var headerBand: some View {
        LinearGradient(
            stops: [
                .init(color: InsightsDeckPalette.nightPine, location: 0),
                .init(color: InsightsDeckPalette.nightPine, location: 0.52),
                .init(color: InsightsDeckPalette.nightPine.opacity(0), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 116)
        .frame(maxWidth: .infinity, alignment: .top)
        .opacity(progressToFull)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var hintChrome: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    InsightsDeckPalette.nightPine.opacity(0),
                    InsightsDeckPalette.nightPine.opacity(0.78),
                    InsightsDeckPalette.nightPine
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 106)

            if showsHintChrome {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Swipe up for more")
                        .font(.rafeSans(12.5, .semibold))
                }
                .foregroundStyle(InsightsDeckPalette.cream)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(InsightsDeckPalette.cream.opacity(0.10)))
                .overlay(Capsule().strokeBorder(InsightsDeckPalette.cream.opacity(0.18), lineWidth: 1))
                .padding(.top, 36)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .offset(y: 420)
        .opacity(showsHintChrome ? 1 - progressToFull : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Dragging

    private var sheetDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard canDrag(value) else { return }
                if dragStartFraction == nil {
                    dragStartFraction = topFraction
                    isDraggingSheet = true
                }
                guard let start = dragStartFraction else { return }
                var next = start * canvas.height + value.translation.height
                if next < 0 { next *= 0.2 }
                let height = max(canvas.height, 1)
                let fraction = min(max(next / height, fullTopFraction), DeckMetrics.closedTopFraction)
                onDrag(fraction)
            }
            .onEnded { value in
                let start = dragStartFraction
                let wasDragging = isDraggingSheet
                dragStartFraction = nil
                isDraggingSheet = false
                guard wasDragging, let start else { return }
                // Resolve from the drag itself, not from a prop that may
                // still be one frame behind.
                let endTop = start * canvas.height + value.translation.height
                let velocity = value.velocity.height / 1000
                onRelease(SheetSnapResolver.resolve(
                    startDetent: detent,
                    top: endTop,
                    velocity: velocity,
                    halfTop: halfTop
                ))
            }
    }

    /// At half the sheet takes the drag while the content is at its top, so
    /// the first swipe expands instead of half-scrolling. At full only the
    /// top zone and a pull-down from the top of the content move it.
    private func canDrag(_ value: DragGesture.Value) -> Bool {
        guard detent == .full else { return contentAtTop }
        if value.startLocation.y < DeckMetrics.handleZoneHeight { return true }
        return contentAtTop && value.translation.height > 0
    }
}

// MARK: - Mock body (P2 content, kept until every card is real)

struct InsightsPlaceholderSheetBody: View {
    let content: InsightsDeckCardContent
    @AppStorage(WeightNumberVisibility.key) private var hideWeightNumbers = false

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text(content.eyebrow.uppercased())
                    .font(.rafeSans(10, .semibold))
                    .tracking(2)
                    .foregroundStyle(InsightsDeckPalette.mintGlow)
                Text(content.headline)
                    .font(.rafeSerif(23, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(content.stats) { stat in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(WeightNumberVisibility.display(
                            stat.value,
                            label: stat.label,
                            hidden: hideWeightNumbers
                        ))
                            .font(.rafeSerif(20, .semibold))
                            .foregroundStyle(InsightsDeckPalette.cream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(stat.label)
                            .font(.rafeSans(11, .medium))
                            .foregroundStyle(InsightsDeckPalette.softSage)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        InsightsDeckPalette.cream.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .accessibilityElement(children: .combine)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(content.notes, id: \.self) { note in
                    Text(note)
                        .font(.rafeSans(13.5, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
