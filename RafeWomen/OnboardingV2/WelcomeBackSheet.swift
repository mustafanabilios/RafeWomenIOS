import SwiftUI

struct WelcomeBackSheet: View {
    let isWorking: Bool
    let progressMessage: String?
    let errorMessage: String?
    let onRestore: () -> Void
    let onStartAgain: () -> Void
    let onNotNow: () -> Void

    @State private var confirmsStartAgain = false

    var body: some View {
        RafeSheetCard(
            eyebrow: Text("YOUR GARDEN IS HERE"),
            title: Text("Welcome back"),
            onClose: onNotNow,
            icon: { RafeSheetSymbol(systemName: "icloud.and.arrow.down") }
        ) {
            VStack(spacing: 12) {
                RafeSheetMessage(Text("Your Rafe garden is saved in iCloud. Bring it back to this device, or start again with a clean slate."))

                if isWorking, let progressMessage {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(Color.rafeBrand)
                        Text(progressMessage)
                            .font(.themeSans(size: 12, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(progressMessage)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.themeSans(size: 12, weight: .medium))
                        .foregroundStyle(Color.rafeBerry)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .accessibilityAddTraits(.updatesFrequently)
                }

                Text("Starting again permanently deletes Rafe data stored in iCloud.")
                    .font(.themeSans(size: 11, weight: .regular))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        } actions: {
            Button(action: onRestore) {
                Text(isWorking ? (progressMessage ?? "Working…") : "Restore my garden")
            }
            .buttonStyle(RafeSheetPrimaryButtonStyle())
            .disabled(isWorking)

            Button {
                confirmsStartAgain = true
            } label: {
                Text("Start again")
            }
            .buttonStyle(RafeSheetSecondaryButtonStyle())
            .disabled(isWorking)

            Button("Not now", action: onNotNow)
                .font(.themeSans(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
                .frame(maxWidth: .infinity, minHeight: 40)
                .disabled(isWorking)
        }
        .confirmationDialog(
            "Delete your iCloud garden?",
            isPresented: $confirmsStartAgain,
            titleVisibility: .visible
        ) {
            Button("Delete iCloud data and start again", role: .destructive, action: onStartAgain)
            Button("Keep my garden", role: .cancel) {}
        } message: {
            Text("This permanently removes your Rafe data from iCloud. Your local data is not deleted.")
        }
    }
}
