import SwiftUI

enum ButterflyRitual {
    private static let key = "rafe.butterfly.lastShownWeek"

    private static var currentWeekKey: String {
        let calendar = Calendar(identifier: .iso8601)
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: .now)
        return "\(parts.yearForWeekOfYear ?? 0)-\(parts.weekOfYear ?? 0)"
    }

    static func shouldShow() -> Bool {
        UserDefaults.standard.string(forKey: key) != currentWeekKey
    }

    static func markShown() {
        UserDefaults.standard.set(currentWeekKey, forKey: key)
    }
}

struct ButterflyVisitor: View {
    let target: CGPoint
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = CGPoint(x: -30, y: 210)
    @State private var resting = false
    @State private var wingsOpen = false
    @State private var gone = false
    @State private var hasFinished = false

    var body: some View {
        butterfly
            .position(position)
            .opacity(gone ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task { await visit() }
    }

    private var butterfly: some View {
        ZStack {
            Ellipse()
                .fill(Theme.petal)
                .frame(width: 10, height: 14)
                .offset(x: -5)
                .scaleEffect(x: wingsOpen ? 0.45 : 1, y: 1, anchor: .trailing)
            Ellipse()
                .fill(Theme.butter)
                .frame(width: 10, height: 14)
                .offset(x: 5)
                .scaleEffect(x: wingsOpen ? 0.45 : 1, y: 1, anchor: .leading)
            Capsule()
                .fill(Theme.textPrimary)
                .frame(width: 2, height: 10)
        }
        .frame(width: 22, height: 16)
        .scaleEffect(resting ? 0.92 : 1)
        .animation(MeadowMotion.spring, value: resting)
        .animation(MeadowMotion.spring, value: wingsOpen)
    }

    @MainActor
    private func visit() async {
        ButterflyRitual.markShown()
        guard !reduceMotion else {
            finish()
            return
        }
        withAnimation(MeadowMotion.butterflyWingAnimation) {
            wingsOpen = true
        }
        withAnimation(MeadowMotion.butterflyFlightAnimation) {
            position = target
        }
        try? await Task.sleep(for: .seconds(MeadowMotion.butterflyFlight))
        guard !Task.isCancelled else { return }
        withAnimation(MeadowMotion.spring) { resting = true }

        try? await Task.sleep(for: .seconds(MeadowMotion.butterflyRest))
        guard !Task.isCancelled else { return }
        withAnimation(MeadowMotion.butterflyDepartureAnimation) {
            position = CGPoint(x: target.x + 70, y: -40)
            resting = false
            wingsOpen = false
        }
        try? await Task.sleep(for: .seconds(MeadowMotion.butterflyDeparture))
        guard !Task.isCancelled else { return }
        gone = true
        finish()
    }

    private func finish() {
        guard !hasFinished else { return }
        hasFinished = true
        ButterflyRitual.markShown()
        onFinish()
    }
}
