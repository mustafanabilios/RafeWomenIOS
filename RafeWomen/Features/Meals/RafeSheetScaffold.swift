import SwiftUI

struct RafeSheetScaffold<Header: View, Card: View, Actions: View>: View {
    @ObservedObject private var kb = KeyboardMetrics.shared
    @Environment(\.rafeStage) private var stage
    /// Where this sheet ends in the window. Measured only where a sheet can
    /// float (iPad, an open Duo); on a phone it always ends at the bottom.
    @State private var sheetBottom: CGFloat = 0
    private let follow = Animation.interactiveSpring(response: 0.22, dampingFraction: 0.86)
    @ViewBuilder var header: Header
    @ViewBuilder var card: Card
    @ViewBuilder var actions: Actions

    /// How far the keyboard reaches into this sheet, above the strip at the
    /// bottom (the home indicator) that the sheet already stays clear of.
    private var lift: CGFloat {
        guard floats, let top = kb.top, sheetBottom > 0 else {
            return max(kb.height - stage.insets.bottom, 0)
        }
        let reach = min(max(sheetBottom - top, 0), kb.height)
        let endsAtTheBottom = sheetBottom >= stage.window.height - 1
        return max(reach - (endsAtTheBottom ? stage.insets.bottom : 0), 0)
    }
    private var floats: Bool { stage.window.width >= 600 }
    /// The bar is the whole width of the sheet, except beside the Duo's
    /// column, where its shadow would draw a box around it.
    private var castsShadow: Bool { kb.height > 0 && stage.systemColumn == nil }

    var body: some View {
        let measures = floats
        return VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 8)
            ScrollView(.vertical, showsIndicators: false) {
                card
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            actions
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(
                    LinearGradient(colors: [Color.rafeLinen.opacity(0), Color.rafeLinen],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .bottom)
                )
                .shadow(color: Color.rafeInk.opacity(castsShadow ? 0.12 : 0),
                        radius: 8, y: 4)
        }
        .padding(.bottom, lift)
        .animation(follow, value: lift)
        // Never asks for more than the room it has. Without this the page was
        // taller than the space above the keyboard, so it was centered over it
        // and the title and the close button slid out at the top.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(.keyboard)
        .onGeometryChange(for: CGFloat.self) { proxy in
            measures ? (proxy.frame(in: .global).maxY + proxy.safeAreaInsets.bottom).rounded() : 0
        } action: { sheetBottom = $0 }
        .modifier(KeyboardTapDismiss())
    }
}
