import SwiftUI
struct LaunchCurtain: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var gone = false
    var body: some View {
        Group {
            if !gone {
                ZStack {
                    // Keep the curtain visually present without intercepting taps on
                    // the onboarding controls underneath it.
                    Color.rafeLinen
                        .ignoresSafeArea()
                        .allowsHitTesting(false)

                    Button(action: lift) {
                        Group {
                            if reduce {
                                RafeLogoStatic(variant: .full, size: 140)
                            } else {
                                RafeLogoAnimated(size: 140, autoPlay: .short)
                            }
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(.rafePress)
                    .accessibilityLabel("Skip logo intro")
                }
                .transition(.opacity)
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + (reduce ? 0.4 : 1.6)) {
                        lift()
                    }
                }
            }
        }
    }
    private func lift() {
        guard !gone else { return }
        withAnimation(.rafeFade) { gone = true }
        // Let anything waiting on the splash (e.g. What's New) present after the fade.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            LaunchCurtainState.hasLifted = true
            NotificationCenter.default.post(name: .rafeLaunchCurtainLifted, object: nil)
        }
    }
}

enum LaunchCurtainState {
    /// True once the launch splash has finished fading out this session.
    static var hasLifted = false
}

extension Notification.Name {
    static let rafeLaunchCurtainLifted = Notification.Name("rafe.launchCurtainLifted")
}

extension View {
    /// Place ONCE on the outermost root container (covers onboarding + root tabs).
    func launchCurtain() -> some View { overlay { LaunchCurtain() } }
}
