import SwiftUI

struct BloomPermissionCard: View {
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            flower
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)

            Text("Shall Rafe wake you with yesterday’s bloom?")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)

            Text("One gentle note each morning, at the time you choose. Nothing else, ever.")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button {
                    Task {
                        _ = await BloomNotifications.requestPermission()
                        onDone()
                    }
                } label: {
                    Text("Yes, every morning")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Theme.primaryFill))
                }

                Button {
                    BloomNotifications.markAsked()
                    onDone()
                } label: {
                    Text("Not now")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Theme.surfaceInset))
                }
            }
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(Theme.hairline, lineWidth: 1))
        .padding(.horizontal, 24)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var flower: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                Ellipse()
                    .fill(Theme.petal)
                    .frame(width: 12, height: 20)
                    .offset(y: -8)
                    .rotationEffect(.degrees(Double(index) * 72))
            }
            Circle().fill(Theme.surface).frame(width: 9, height: 9)
        }
    }
}
