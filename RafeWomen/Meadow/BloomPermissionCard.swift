import SwiftUI

struct BloomPermissionCard: View {
    var onDone: () -> Void

    /// Presented with `.rafeSheet` from InsightsV2View — a bottom sheet,
    /// never a centered card over a scrim (see DesignSystem/RafeSheet.swift).
    var body: some View {
        RafeSheetCard(
            title: Text("Shall Rafe wake you with yesterday’s bloom?"),
            icon: {
                flower
                    .frame(width: 40, height: 40)
                    .frame(maxWidth: .infinity)
                    .frame(height: RafeSheetMetrics.markHeight)
                    .accessibilityHidden(true)
            }
        ) {
            RafeSheetMessage(Text("One gentle note each morning, at the time you choose. Nothing else, ever."))
        } actions: {
            Button {
                Task {
                    _ = await BloomNotifications.requestPermission()
                    onDone()
                }
            } label: {
                Text("Yes, every morning")
            }
            .buttonStyle(RafeSheetPrimaryButtonStyle())

            Button {
                BloomNotifications.markAsked()
                onDone()
            } label: {
                Text("Not now")
            }
            .buttonStyle(RafeSheetSecondaryButtonStyle())
        }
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
