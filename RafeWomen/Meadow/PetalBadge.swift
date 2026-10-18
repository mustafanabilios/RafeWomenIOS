import SwiftUI

struct PetalBadge: View {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visiblePetals: Int { min(max(count, 0), 6) }

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.accent)
                .frame(width: 15, height: 15)
            ForEach(0..<visiblePetals, id: \.self) { index in
                Ellipse()
                    .fill(Theme.petal)
                    .frame(width: 3.4, height: 6)
                    .offset(y: -3.4)
                    .rotationEffect(.degrees(Double(index) * 360 / Double(max(visiblePetals, 1))))
            }
            Circle()
                .fill(Theme.surface)
                .frame(width: 3.4, height: 3.4)
        }
        .frame(width: 15, height: 15)
        .scaleEffect(count > 0 ? 1 : 0.65)
        .opacity(count > 0 ? 1 : 0)
        .animation(reduceMotion ? nil : MeadowMotion.spring, value: count)
        .accessibilityHidden(true)
    }
}
