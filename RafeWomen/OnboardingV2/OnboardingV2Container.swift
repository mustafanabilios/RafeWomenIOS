import SwiftUI
enum OnboardingStep: Int, CaseIterable {
    case welcome, season, you, rhythm, birth, paywall
    var vineIndex: Int? {
        switch self { case .season: 0; case .you: 1; case .rhythm: 2; case .birth: 3; default: nil }
    }
    var stepLabel: String? { vineIndex.map { "\($0 + 1) / 4" } }
    var title: String {
        switch self {
        case .welcome: "Welcome"; case .season: "Season"
        case .you: "About you"; case .rhythm: "Rhythm & aim"
        case .birth: "Your target"; case .paywall: "Your plan"
        }
    }
}
struct OnboardingV2Container: View {
    @StateObject private var data = RafeOnboardingData()
    var onFinish: () -> Void = {}
    @State private var step: OnboardingStep = .welcome
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            VStack(spacing: 14) {
                if let v = step.vineIndex { header(v) }
                content
                    .id(step)
                    .transition(reduce ? .opacity : .asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading)
                            .combined(with: .opacity).combined(with: .scale(scale: 0.98)),
                        removal: .move(edge: forward ? .leading : .trailing)
                            .combined(with: .opacity).combined(with: .scale(scale: 1.02))))
            }
            .padding(.horizontal, 24)
            .padding(.top, step == .welcome ? 0 : 8)
        }
    }
    @ViewBuilder private func header(_ vine: Int) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button { go(back: true) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color.rafeOat))
                }
                Spacer()
                RafeLogo(size: 30)
                Spacer()
                Text(step.stepLabel ?? "")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.7))
                    .frame(width: 44, alignment: .trailing)
            }
            RafeVine(step: vine)
        }
        .padding(.top, 6)
    }
    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            WelcomeV2View { go(back: false) }
        case .season:
            SeasonV2View(onNext: { go(back: false) }, onBack: { go(back: true) })
                .environmentObject(data)
        case .you:
            YouV2View(onNext: { go(back: false) }, onBack: { go(back: true) })
                .environmentObject(data)
        case .rhythm:
            RhythmV2View(onNext: { go(back: false) }, onBack: { go(back: true) })
                .environmentObject(data)
        case .birth:
            BirthV2View(onNext: { go(back: false) }, onBack: { go(back: true) },
                        onJump: { go(to: $0) })
                .environmentObject(data)
        case .paywall:
            PaywallV2View(onBack: { go(back: true) }, onFinish: { onFinish() })
                .environmentObject(data)
        }
    }
    private func go(to step: OnboardingStep) {
        forward = step.rawValue > self.step.rawValue
        withAnimation(.rafeSpring) { self.step = step }
    }
    private func go(back: Bool) {
        guard let next = back ? OnboardingStep(rawValue: step.rawValue - 1)
                              : OnboardingStep(rawValue: step.rawValue + 1) else { return }
        forward = !back
        withAnimation(.rafeSpring) { step = next }
    }
}