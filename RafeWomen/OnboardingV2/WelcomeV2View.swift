import SwiftUI
import AuthenticationServices

struct WelcomeV2View: View {
    var onNext: () -> Void
    var onRestore: () async -> RafeRestoreFlow.Outcome
    var onStartAgain: () async throws -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.openURL) private var openURL
    @State private var signInEcho: String? = nil
    @State private var hasAdvanced = false
    @State private var returningUserDetector = ReturningUserDetector()
    @State private var showsWelcomeBack = false
    @State private var hasPresentedWelcomeBack = false
    @State private var isReturningActionBusy = false
    @State private var welcomeBackProgress: String?
    @State private var welcomeBackError: String?

    private enum ReturningAction {
        case restore
        case startAgain
    }

    /// The ONE source of truth for the life stage is `RafeOnboardingData.stage`;
    /// the page's four pills map onto it. Nothing is written until a pill is tapped.
    private var stageBinding: Binding<WelcomeStage> {
        Binding(
            get: {
                switch data.stage {
                case .some(.normal): return .normal
                case .some(.pregnant): return .pregnancy
                case .some(.breast): return .nursing
                case .some(.cycle), .none: return .cycle
                }
            },
            set: { newValue in
                switch newValue {
                case .cycle: data.stage = .cycle
                case .pregnancy: data.stage = .pregnant
                case .nursing: data.stage = .breast
                case .normal: data.stage = .normal
                }
            }
        )
    }

    var body: some View {
        WelcomeFirstPageView(
            selected: stageBinding,
            signInEcho: signInEcho,
            onContinue: { _ in advance() },
            onApple: startAppleSignIn,
            onPrivacy: { openURL(RafeLegal.privacyURL) }
        )
        .animation(.easeOut(duration: 0.3), value: signInEcho)
        .task {
            returningUserDetector.start()
            _ = await returningUserDetector.waitForAnswer(timeout: .seconds(1.5))
            presentWelcomeBackIfNeeded()
        }
        .onChange(of: returningUserDetector.answer) { _, answer in
            if answer == .returning { presentWelcomeBackIfNeeded() }
        }
        .onDisappear { returningUserDetector.stop() }
        .rafeSheet(
            isPresented: $showsWelcomeBack,
            allowsSwipeDismiss: !isReturningActionBusy,
            onDismiss: welcomeBackDismissed
        ) {
            WelcomeBackSheet(
                isWorking: isReturningActionBusy,
                progressMessage: welcomeBackProgress,
                errorMessage: welcomeBackError,
                onRestore: { beginReturningAction(.restore) },
                onStartAgain: { beginReturningAction(.startAgain) },
                onNotNow: { showsWelcomeBack = false }
            )
        }
    }

    private func startAppleSignIn() {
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
    }

    private func presentWelcomeBackIfNeeded() {
        guard returningUserDetector.answer == .returning,
              !ReturningUser.choiceMade,
              !hasPresentedWelcomeBack else { return }
        hasPresentedWelcomeBack = true
        showsWelcomeBack = true
    }

    private func welcomeBackDismissed() {
        guard !isReturningActionBusy else { return }
        ReturningUser.choiceMade = true
    }

    private func beginReturningAction(_ action: ReturningAction) {
        guard !isReturningActionBusy else { return }
        isReturningActionBusy = true
        welcomeBackError = nil

        if let session = AuthService.shared.session {
            data.appleID = session.appleUserID
            data.persist()
            Task { @MainActor in await performReturningAction(action) }
            return
        }

        welcomeBackProgress = "Connecting with Apple…"
        signInApple(
            onID: { userID in
                Task { @MainActor in
                    data.appleID = userID
                    data.persist()
                    welcomeBackProgress = nil
                    await performReturningAction(action)
                }
            },
            onError: { error in
                Task { @MainActor in
                    isReturningActionBusy = false
                    welcomeBackProgress = nil
                    if let appleError = error as? ASAuthorizationError,
                       appleError.code == .canceled { return }
                    welcomeBackError = "Apple sign-in didn’t finish. Your iCloud garden is unchanged."
                }
            }
        )
    }

    @MainActor
    private func performReturningAction(_ action: ReturningAction) async {
        isReturningActionBusy = true
        welcomeBackError = nil

        switch action {
        case .restore:
            welcomeBackProgress = "Bringing your garden back…"
            switch await onRestore() {
            case .restored:
                ReturningUser.choiceMade = true
                showsWelcomeBack = false
            case .notYet:
                welcomeBackError = "I couldn’t find a complete garden in iCloud yet. Your iCloud data is safe; try again in a moment."
            case .iCloudOff:
                welcomeBackError = "Turn on iCloud Drive in Settings, then try restoring again."
            }
        case .startAgain:
            welcomeBackProgress = "Removing the old iCloud garden…"
            do {
                try await onStartAgain()
                ReturningUser.choiceMade = true
                showsWelcomeBack = false
            } catch {
                welcomeBackError = "I couldn’t delete the iCloud garden. Nothing was changed; please try again."
            }
        }

        isReturningActionBusy = false
        welcomeBackProgress = nil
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
            .buttonStyle(.rafePress)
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
