import SwiftUI

struct ThemePurchaseCapsule: View {
    let title: String
    var isBusy = false
    var font: Font = .system(size: 12, weight: .semibold, design: .rounded)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Theme.onPrimary)
                }
                Text(isBusy ? "Please wait…" : title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .font(font)
            .foregroundStyle(Theme.onPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Capsule())
        }
        .buttonStyle(ThemePurchaseCapsuleStyle())
        .disabled(isBusy)
        .accessibilityLabel(isBusy ? "Purchase in progress" : title)
    }
}

private struct ThemePurchaseCapsuleStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Capsule().fill(configuration.isPressed ? Theme.brandPressed : Theme.primaryFill))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
