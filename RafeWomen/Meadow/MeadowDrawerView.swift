import SwiftUI

/// Temporary peek surface; the deeper chart experience is introduced in Part 4.
struct MeadowDrawerView: View {
    let days: [MeadowDay]
    let target: Int

    var body: some View {
        VStack(spacing: 14) {
            Capsule()
                .fill(Theme.track)
                .frame(width: 38, height: 5)
                .padding(.top, 12)

            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Theme.accent)
                .padding(.top, 28)

            Text("A closer look is growing")
                .font(.homeSerif(.title2, .semibold))
                .foregroundStyle(Theme.textPrimary)

            Text("Your last \(days.count) days are gathered here. Deeper patterns will bloom in a future update.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 34)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface.ignoresSafeArea())
        .accessibilityElement(children: .combine)
    }
}
