import SwiftUI
struct LaunchCurtain: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var gone = false
    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            if reduce {
                RafeLogoStatic(variant: .full, size: 140)
            } else {
                RafeLogoAnimated(size: 140, autoPlay: .short)
            }
        }
        .opacity(gone ? 0 : 1)
        .allowsHitTesting(!gone)
        .contentShape(Rectangle())
        .onTapGesture { lift() }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduce ? 0.4 : 1.6)) { lift() }
        }
        .accessibilityHidden(true)
    }
    private func lift() {
        guard !gone else { return }
        withAnimation(.rafeFade) { gone = true }
    }
}
extension View {
    /// Place ONCE on the outermost root container (covers onboarding + root tabs).
    func launchCurtain() -> some View { overlay { LaunchCurtain() } }
}
