import SwiftUI

extension Notification.Name {
    static let rafeMealLogged = Notification.Name("rafe.mealLogged")
}

enum BloomRitual {
    private static let key = "rafe.bloom.lastShown"

    static var todayKey: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: .now)
    }

    static func shouldShow() -> Bool {
        UserDefaults.standard.string(forKey: key) != todayKey
    }

    static func markShown() {
        UserDefaults.standard.set(todayKey, forKey: key)
    }
}

struct BloomCeremony: View {
    let day: MeadowDay
    var onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0
    @State private var done = false
    @State private var didFinish = false

    var body: some View {
        ZStack {
            Theme.background.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 16) {
                Spacer()
                ZStack {
                    seedHalf(left: true)
                    seedHalf(left: false)

                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: 3, height: 46)
                        .scaleEffect(x: 1, y: phase >= 2 ? 1 : 0.01, anchor: .bottom)
                        .offset(y: 26)

                    ForEach(0..<day.petals, id: \.self) { index in
                        Ellipse()
                            .fill(phase >= 4 ? day.color : Theme.track)
                            .frame(width: 26, height: 44)
                            .offset(y: -30)
                            .rotationEffect(.degrees(phase >= 3 ? Double(index) * 360 / Double(day.petals) : 0))
                            .scaleEffect(phase >= 3 ? 1 : 0.12, anchor: .bottom)
                            .opacity(phase >= 3 ? 0.92 : 0)
                            .animation(reduceMotion ? nil : MeadowMotion.grow.delay(Double(index) * MeadowMotion.bloomPetalStagger), value: phase)
                    }

                    Circle()
                        .fill(Theme.surface)
                        .overlay(Circle().strokeBorder(day.color, lineWidth: 2))
                        .frame(width: 16, height: 16)
                        .opacity(phase >= 3 ? 1 : 0)

                    Circle()
                        .fill(Theme.aquaMist)
                        .frame(width: 7, height: 7)
                        .offset(x: 16, y: -14)
                        .scaleEffect(phase >= 5 ? 1 : 0.2)
                        .opacity(phase >= 5 && day.water ? 1 : 0)
                }
                .frame(width: 160, height: 160)

                Text(caption)
                    .font(.themeSerif(size: 17, weight: .semibold).italic())
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .id(phase)
                    .transition(.opacity)

                if done {
                    Button(action: complete) {
                        Text("Into the meadow").lineLimit(1).minimumScaleFactor(0.8)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.onPrimary)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(Theme.primaryFill))
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .contentShape(Rectangle())
        .onTapGesture { skipToFinal() }
        .task { await runCeremony() }
        .onChange(of: reduceMotion) { _, enabled in
            if enabled { skipToFinal() }
        }
        .accessibilityAddTraits(.isModal)
    }

    private var caption: String {
        switch phase {
        case 0: return "A seed, from yesterday…"
        case 1: return "A little crack of possibility…"
        case 2: return "The stem reaches…"
        case 3: return "One petal for each meal logged."
        case 4: return "A bloom, shaped by your day."
        default: return day.water ? "And a dewdrop — you watered." : "Yesterday bloomed."
        }
    }

    private func seedHalf(left: Bool) -> some View {
        Circle()
            .fill(Theme.petal)
            .frame(width: 26, height: 26)
            .mask(Circle().offset(x: left ? -7 : 7).frame(width: 13, height: 26))
            .offset(x: phase >= 1 ? (left ? -16 : 16) : 0, y: phase >= 1 ? 8 : 0)
            .rotationEffect(.degrees(phase >= 1 ? (left ? -18 : 18) : 0))
            .opacity(phase >= 2 ? 0 : 1)
    }

    @MainActor
    private func runCeremony() async {
        guard !didFinish else { return }
        BloomRitual.markShown()
        if reduceMotion {
            phase = 5
            done = true
            RafeFeedback.celebrate(.bloom, key: "meadowBloom")
            return
        }

        let steps: [(Double, Int)] = [
            (MeadowMotion.bloomCrack, 1),
            (MeadowMotion.bloomStem, 2),
            (MeadowMotion.bloomPetalStagger * 2, 3),
            (MeadowMotion.bloomWash, 4),
            (MeadowMotion.bloomTotal - MeadowMotion.bloomWash, 5)
        ]
        for (delay, nextPhase) in steps {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, !didFinish, !done else { return }
            withAnimation(MeadowMotion.spring) { phase = nextPhase }
            if nextPhase == 3 { RafeFeedback.celebrate(.bloom, key: "meadowBloom") }
        }
        done = true
    }

    private func skipToFinal() {
        guard !done else { return }
        withAnimation(reduceMotion ? nil : MeadowMotion.slow) {
            phase = 5
            done = true
        }
        BloomRitual.markShown()
    }

    private func complete() {
        guard !didFinish else { return }
        didFinish = true
        BloomRitual.markShown()
        onDone()
    }
}
