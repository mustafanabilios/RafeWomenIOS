import SwiftUI

/// A start step: her question, with the way on always in sight below it.
///
/// Where everything fits, this is the plain column it always was. Where it
/// doesn't (a closed iPhone Duo, a small iPhone, the keyboard up), the
/// question scrolls and fades out above the button, so nothing is ever cut
/// off and Continue never leaves the screen.
struct OnboardingStepPage<Content: View, Footer: View>: View {
    private let alignment: HorizontalAlignment
    private let revealsGrowth: Bool
    private let content: Content
    private let footer: Footer

    @Environment(\.rafeStage) private var stage
    @State private var isTall = false
    @State private var hidesMore = false
    @State private var hidesAbove = false

    /// - Parameter revealsGrowth: When an answer opens something below it,
    ///   bring that into view.
    init(
        alignment: HorizontalAlignment = .leading,
        revealsGrowth: Bool = false,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.alignment = alignment
        self.revealsGrowth = revealsGrowth
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            GeometryReader { room in
                ScrollView(.vertical, showsIndicators: false) {
                    AtLeastTheRoom(height: room.size.height) {
                        VStack(alignment: alignment, spacing: 0) { content }
                            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .top))
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(revealsGrowth ? UnitPoint.bottom : nil, for: .sizeChanges)
                .scrollClipDisabled(!isTall)
                .onScrollGeometryChange(for: [Bool].self) { scroll in
                    let extra = scroll.contentSize.height - scroll.containerSize.height
                    return [extra > 1, extra - scroll.contentOffset.y > 6, extra > 1 && scroll.contentOffset.y > 6]
                } action: { _, now in
                    isTall = now[0]
                    hidesMore = now[1]
                    hidesAbove = now[2]
                }
            }
            .overlay(alignment: .bottom) { fade(to: .bottom, shows: hidesMore) }
            .overlay(alignment: .top) { fade(to: .top, shows: hidesAbove) }
            footer
        }
        .frame(maxHeight: stage.isVeryTall ? 760 : .infinity)
        .frame(maxHeight: .infinity)
    }

    /// There is more this way.
    private func fade(to edge: UnitPoint, shows: Bool) -> some View {
        LinearGradient(
            colors: [Color.rafeLinen.opacity(0), Color.rafeLinen],
            startPoint: edge == .bottom ? .top : .bottom, endPoint: edge
        )
        .frame(height: 30)
        .opacity(shows ? 1 : 0)
        .animation(.rafeFade, value: shows)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Gives a page the full height of the room, or its own height when that is
/// taller. Cards still stretch and spacers still push where there is space,
/// and text is never squeezed where there isn't.
struct AtLeastTheRoom: Layout {
    let height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let own = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: proposal.width ?? own.width, height: max(own.height, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}
