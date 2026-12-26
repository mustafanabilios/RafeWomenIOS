import SwiftUI

/// The first page while she answers, on an open iPhone Duo and on iPad: her
/// season's flower. Pick another season and it blooms again in that color.
/// A companion only: everything she needs is on the page beside it.
struct OnboardingGardenPage: View {
    let season: RafeOnboardingData.Stage?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var bloomToken = 0

    private var plate: WelcomeStage {
        switch season {
        case .cycle?: return .cycle
        case .pregnant?: return .pregnancy
        case .breast?: return .nursing
        case .normal?, nil: return .normal
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            BloomingPlate(stage: plate, bloomToken: bloomToken, reduce: reduceMotion)
                .frame(maxWidth: 300, maxHeight: 340)
            VStack(spacing: 6) {
                Text(season?.title ?? "Every season of you")
                    .font(.rafeSerif(26, .semibold))
                    .foregroundStyle(Color.rafeInk)
                Text(plate.whisper)
                    .font(.rafeSerif(16, .regular).italic())
                    .foregroundStyle(Color.rafeSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 300)
            .id(plate)
            .transition(.opacity)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // Gone before the page's edge, so it never ends in a line at the fold.
            EllipticalGradient(
                colors: [plate.palette.wash.opacity(scheme == .dark ? 0.16 : 0.55), .clear],
                center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: plate)
        .onChange(of: season) { _, _ in bloomToken += 1 }
    }
}
