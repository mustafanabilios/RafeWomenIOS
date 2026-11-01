import SwiftUI

private extension Color {
    static var rafeInk: Color { rafeStroke }
}

struct RafeSheetScaffold<Header: View, Card: View, Actions: View>: View {
    @ObservedObject private var kb = KeyboardMetrics.shared
    private let follow = Animation.interactiveSpring(response: 0.22, dampingFraction: 0.86)
    @ViewBuilder var header: Header
    @ViewBuilder var card: Card
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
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
                .shadow(color: Color.rafeInk.opacity(kb.height > 0 ? 0.12 : 0),
                        radius: 8, y: 4)
        }
        .padding(.bottom, kb.height)
        .animation(follow, value: kb.height)
        .ignoresSafeArea(.keyboard)
        .modifier(KeyboardTapDismiss())
    }
}
