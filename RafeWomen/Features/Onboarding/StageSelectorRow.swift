import SwiftUI
import UIKit

private struct SelMetrics: Equatable {
    var minX: CGFloat = 0
    var contentWidth: CGFloat = 0
}
private struct SelMetricsKey: PreferenceKey {
    static var defaultValue: SelMetrics = .init()
    static func reduce(value: inout SelMetrics, nextValue: () -> SelMetrics) {
        value = nextValue()
    }
}

/// Horizontal stage selector with honest edge fades.
/// When the pills fit, they sit centered with no scroll view and no fades.
/// When they do not, they scroll, and a fade shows only on a side that hides content.
struct StageSelectorRow: View {
    let stages: [WelcomeStage]
    @Binding var selection: WelcomeStage
    var pageInset: CGFloat = 24

    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.layoutDirection) private var layout
    @Environment(\.colorScheme) private var scheme
    @State private var metrics: SelMetrics = .init()
    @State private var viewport: CGFloat = 0

    private var bg: Color { Color.rafeLinen }   // the page background token, light + dark

    private var isRTL: Bool { layout == .rightToLeft }
    private var overflow: CGFloat { max(0, metrics.contentWidth - viewport) }
    /// Hidden distance on the physical left / right of the viewport.
    private var hiddenLeft: CGFloat { max(0, -metrics.minX) }
    private var hiddenRight: CGFloat { max(0, overflow - hiddenLeft) }
    private var canLeading: Bool { (isRTL ? hiddenRight : hiddenLeft) > 6 }
    private var canTrailing: Bool { (isRTL ? hiddenLeft : hiddenRight) > 6 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            fittingRow
            closeRow
            scrollingRow
        }
        .frame(height: 46)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Life stage"))
    }

    // MARK: Fits: plain centered row, no scroll view, no fades

    private var fittingRow: some View {
        HStack(spacing: 7) {
            ForEach(stages) { pill($0) }
        }
        .padding(.horizontal, pageInset)
        .frame(maxHeight: .infinity)
    }

    /// The same words, a little closer together: all four seasons in view on
    /// a page that is a few points too narrow.
    private var closeRow: some View {
        HStack(spacing: 5) {
            ForEach(stages) { pill($0, isClose: true) }
        }
        .padding(.horizontal, min(pageInset, 18))
        .frame(maxHeight: .infinity)
    }

    // MARK: Does not fit: scroll with fades

    private var scrollingRow: some View {
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(stages) { stage in
                            pill(stage).id(stage.id)
                        }
                    }
                    .padding(.horizontal, pageInset)
                    .frame(maxHeight: .infinity)
                    .background(
                        GeometryReader { g in
                            Color.clear.preference(
                                key: SelMetricsKey.self,
                                value: SelMetrics(minX: g.frame(in: .named("stageSel")).minX,
                                                  contentWidth: g.size.width))
                        }
                    )
                }
                .coordinateSpace(name: "stageSel")
                .onPreferenceChange(SelMetricsKey.self) { metrics = $0 }
                .onAppear {
                    viewport = proxy.size.width
                    DispatchQueue.main.async { reveal(reader, animated: false) }
                }
                .onChange(of: proxy.size.width) { _, w in viewport = w }
                .onChange(of: selection) { _, _ in reveal(reader, animated: !reduce) }
                .overlay(fade(show: canLeading, edge: .leading), alignment: .leading)
                .overlay(fade(show: canTrailing, edge: .trailing), alignment: .trailing)
            }
        }
    }

    // MARK: Pill (the page's existing look)

    /// Accent tints read on light paper; in dark mode text falls back to the primary ink.
    private func accentText(_ s: WelcomeStage) -> Color {
        scheme == .dark ? Color.rafeInk : s.palette.accent
    }

    private func pill(_ s: WelcomeStage, isClose: Bool = false) -> some View {
        let on = s == selection
        return Button { selection = s } label: {
            HStack(spacing: isClose ? 5 : 6) {
                StageGlyph(stage: s, color: on ? accentText(s) : Color.rafeSub)
                    .frame(width: 13, height: 13)
                Text(s.title).font(.rafeSans(11, .bold))
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(on ? accentText(s) : Color.rafeSub)
            .padding(.horizontal, isClose ? 9 : 13)
            .frame(minHeight: 44)
            .background(Capsule().fill(on ? s.palette.accent.opacity(0.14) : Color.rafeSurf.opacity(0.7)))
            .overlay(Capsule().strokeBorder(on ? s.palette.accent : Color.rafeHairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(s.title)
        .accessibilityHint("Shows a \(s.dailyKcal) kilocalorie estimate")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func reveal(_ reader: ScrollViewProxy, animated: Bool) {
        let action = { reader.scrollTo(selection.id, anchor: .center) }
        if animated { withAnimation(.spring(response: 0.45, dampingFraction: 0.85), action) }
        else { action() }
    }

    @ViewBuilder
    private func fade(show: Bool, edge: HorizontalEdge) -> some View {
        // Gradient points are physical; the overlay alignment is logical (mirrors in RTL).
        let inward: UnitPoint = edge == .leading ? .trailing : .leading
        let outward: UnitPoint = edge == .leading ? .leading : .trailing
        let start = isRTL ? inward : outward
        let end = isRTL ? outward : inward
        LinearGradient(colors: [bg, bg.opacity(0)], startPoint: start, endPoint: end)
            .frame(width: 32)
            .opacity(show ? 1 : 0)
            .animation(.easeOut(duration: 0.2), value: show)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Previews

private struct SelectorPreview: View {
    @State var selection: WelcomeStage
    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            StageSelectorRow(stages: WelcomeStage.allCases, selection: $selection, pageInset: 28)
        }
    }
}

#Preview("390 · Normal · light") {
    SelectorPreview(selection: .normal).frame(width: 390, height: 120)
}
#Preview("390 · Cycle · dark") {
    SelectorPreview(selection: .cycle).frame(width: 390, height: 120)
        .preferredColorScheme(.dark)
}
#Preview("430 · fits, no fades") {
    SelectorPreview(selection: .normal).frame(width: 430, height: 120)
}
#Preview("AX3 · scroll + fades") {
    SelectorPreview(selection: .pregnancy).frame(width: 390, height: 120)
        .dynamicTypeSize(.accessibility3)
}
#Preview("RTL · Normal") {
    SelectorPreview(selection: .normal).frame(width: 390, height: 120)
        .environment(\.layoutDirection, .rightToLeft)
}
#Preview("Reduce Motion") {
    SelectorPreview(selection: .nursing).frame(width: 390, height: 120)
        .transaction { $0.disablesAnimations = true }
}
