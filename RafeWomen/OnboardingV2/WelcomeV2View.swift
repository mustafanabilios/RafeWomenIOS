import SwiftUI
import AuthenticationServices

struct WelcomeV2View: View {
    var onNext: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var signInEcho: String? = nil
    @State private var hasAdvanced = false

    var body: some View {
        ZStack {
            Color.rafeLinen

            // Static, low-cost decoration avoids continuous blur and
            // particle animations on the first screen after launch.
            Circle()
                .fill(Color.rafeAccent.opacity(0.16))
                .frame(width: 260, height: 260)
                .offset(x: -150, y: -300)
            Circle()
                .fill(Color.rafeBrand.opacity(0.10))
                .frame(width: 280, height: 280)
                .offset(x: 150, y: 300)

            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                WelcomeLogoOrbit()
                    .padding(.bottom, 8)
                HStack(spacing: 1) {
                    ForEach(Array("Rafe".enumerated()), id: \.offset) { _, character in
                        Text(String(character))
                            .font(.system(size: 58, weight: .heavy, design: .serif))
                            .foregroundStyle(Color.rafeStroke)
                    }
                }
                Text("W O M E N")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(6)
                    .foregroundStyle(Color.rafeSub)
                Text("Your calm nutrition companion —\nthrough every season of you.")
                    .font(.themeSerif(size: 19, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                    .padding(.top, 16)

                Button(action: advance) {
                    Text("Get Started")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Capsule().fill(Color.rafeBrand))
                }
                .padding(.top, 30)

                Button {
                    signInEcho = nil
                    signInApple(
                        onID: { userID in
                            Task { @MainActor in
                                data.appleID = userID
                                data.persist()
                                advance()
                            }
                        },
                        onError: { error in
                            Task { @MainActor in
                                if let appleError = error as? ASAuthorizationError,
                                   appleError.code == .canceled { return }
                                signInEcho = "the gate didn't open — try again when you're ready."
                            }
                        }
                    )
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo")
                        Text("Sign in with Apple")
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Capsule().fill(Color.black))
                }
                .buttonStyle(.plain)
                .clipShape(Capsule())
                .padding(.top, 12)

                if let signInEcho {
                    Text(signInEcho)
                        .font(.themeSerif(size: 12, weight: .medium).italic())
                        .foregroundStyle(Color.rafeSub)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                        .transition(.opacity)
                }

                Text("Your garden stays on this device unless you turn on iCloud sync. Meal estimates use an AI service; see the Privacy Policy.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 9)
                Spacer()
            }
        }
    }

    private func advance() {
        guard !hasAdvanced else { return }
        hasAdvanced = true
        onNext()
    }
}

private struct WelcomeLogoOrbit: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOrbiting = false
    @State private var firstPlay = !UserDefaults.standard.bool(forKey: "rafe.logo.welcomePlayed")
    @State private var replayID = UUID()

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.rafeBrand.opacity(0.20), lineWidth: 1)
                .frame(width: 104, height: 104)
            Circle()
                .stroke(
                    Color.rafeAccent.opacity(0.55),
                    style: StrokeStyle(lineWidth: 1, dash: [2, 6])
                )
                .frame(width: 88, height: 88)

            ZStack {
                Circle()
                    .fill(Color.rafeAccent)
                    .frame(width: 8, height: 8)
                    .offset(y: -52)
                Circle()
                    .fill(Color.rafeBrand.opacity(0.55))
                    .frame(width: 5, height: 5)
                    .offset(y: 52)
            }
            .frame(width: 108, height: 108)
            .rotationEffect(.degrees(isOrbiting ? 360 : 0))

            Button { replayID = UUID() } label: {
                RafeLogoAnimated(size: 110, autoPlay: firstPlay ? .full : .short)
                    .id(replayID)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Replay Rafe logo animation")
            .onAppear {
                if firstPlay { UserDefaults.standard.set(true, forKey: "rafe.logo.welcomePlayed") }
            }
        }
        .frame(width: 112, height: 112)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 16).repeatForever(autoreverses: false)) {
                isOrbiting = true
            }
        }
    }
}
