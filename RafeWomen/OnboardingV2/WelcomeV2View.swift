import SwiftUI
struct WelcomeV2View: View {
    var onNext: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false
    @State private var breathe = false
    @State private var drift = false
    @State private var fall = false

    var body: some View {
        ZStack {
            aurora
            petals
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                RafeLogo(size: 110)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown ? 1 : 0.92)
                HStack(spacing: 1) {
                    ForEach(Array("Rafe".enumerated()), id: \.offset) { i, ch in
                        Text(String(ch))
                            .font(.system(size: 58, weight: .heavy, design: .serif))
                            .foregroundStyle(Color.rafeStroke)
                            .opacity(shown ? 1 : 0)
                            .offset(y: shown ? 0 : 18)
                            .animation(.rafeSpring.delay(0.5 + Double(i) * 0.1), value: shown)
                    }
                }
                Text("W O M E N")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(6)
                    .foregroundStyle(Color.rafeSub)
                    .opacity(shown ? 1 : 0)
                    .animation(.rafeFade.delay(0.9), value: shown)
                Text("Your calm nutrition companion —\nthrough every season of you.")
                    .font(.system(size: 19, weight: .medium, design: .serif).italic())
                    .foregroundStyle(Color.rafeSub)
                    .padding(.top, 16)
                    .opacity(shown ? 1 : 0)
                    .animation(.rafeFade.delay(1.1), value: shown)
                Button(action: onNext) {
                    Text("Get Started").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity).padding(.vertical, 18)
                        .background(Capsule().fill(Color.rafeBrand))
                        .scaleEffect(breathe ? 1.02 : 1)
                }
                .padding(.top, 30)
                .opacity(shown ? 1 : 0)
                .animation(.rafeSpring.delay(1.3), value: shown)
                Button {} label: {
                    Text(" Sign in with Apple · optional")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Capsule().fill(Color.rafeOat))
                }
                .padding(.top, 12)
                .opacity(shown ? 1 : 0)
                .animation(.rafeFade.delay(1.6), value: shown)
                Text("Everything stays on your device unless you choose to sync.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub.opacity(0.7))
                    .frame(maxWidth: .infinity).padding(.top, 9)
                    .opacity(shown ? 1 : 0)
                    .animation(.rafeFade.delay(1.7), value: shown)
                Spacer()
            }
        }
        .onAppear {
            withAnimation(.rafeFade.delay(0.15)) { shown = true }
            guard !reduce else { return }
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true).delay(2.2)) { breathe = true }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { drift = true }
            withAnimation(.linear(duration: 11).repeatForever(autoreverses: false)) { fall = true }
        }
    }
    private var aurora: some View {
        ZStack {
            Circle().fill(Color.rafeAccent.opacity(0.30)).frame(width: 300, height: 260)
                .blur(radius: 60).offset(x: drift ? -130 : -160, y: drift ? -260 : -290)
            Circle().fill(Color.rafeBrand.opacity(0.14)).frame(width: 320, height: 280)
                .blur(radius: 60).offset(x: drift ? 140 : 110, y: drift ? 300 : 270)
        }
    }
    private var petals: some View {
        ForEach(0..<4) { i in
            VineLeaf()
                .fill(i % 2 == 0 ? Color.rafeAccent : Color.rafeBrand)
                .frame(width: 14, height: 14)
                .opacity(0.4)
                .offset(x: -140 + CGFloat(i) * 95, y: fall ? 430 : -430)
                .rotationEffect(.degrees(fall ? 300 : 0))
        }
    }
}