import SwiftUI
import AuthenticationServices
import StoreKit
import UIKit

// APPLE PREFLIGHT · service:[AuthService] · capability:[ok] · legacyKey:[UserDefaults rafe.apple.session.v1 → AppleSession.appleUserID] · callSites:[2: WelcomeV2View, ProfileLegacyView]

/// Shared adapter for every Apple sign-in entry point. The existing AuthService
/// retains its authorization controller and owns legacy Apple session storage.
@MainActor
func signInApple(onID: @escaping (String) -> Void) {
    AuthService.shared.signInWithApple(onID: onID)
}

private struct ExportWeight: Codable {
    let date: Date
    let kg: Double
}

private struct RafeDataExport: Codable {
    let app: String
    let exportedAt: Date
    let name: String
    let stage: String?
    let age: Double
    let height: Double
    let weight: Double
    let activity: Int
    let goal: Int?
    let clinicianTarget: Int?
    let weights: [ExportWeight]
}

enum ExportKit {
    static func fileURL(_ store: RafeOnboardingData) -> URL? {
        let payload = RafeDataExport(
            app: "Rafe",
            exportedAt: .now,
            name: store.name,
            stage: store.stage?.rawValue,
            age: store.age,
            height: store.height,
            weight: store.weight,
            activity: store.activity,
            goal: store.goal,
            clinicianTarget: store.clinicianTarget,
            weights: store.weights.map { ExportWeight(date: $0.date, kg: $0.kg) }
        )
        // Meals are omitted: the existing meals store is a SwiftData @Model, not a Codable export model.
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("rafe-data-\(Int(Date().timeIntervalSince1970)).json")
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(payload).write(to: url)
            return url
        } catch {
            return nil
        }
    }
}

struct ExportShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

@MainActor
enum PremiumStatus {
    static func isSubscribed() async -> Bool {
        await SubscriptionCenter.shared.configure()
        return SubscriptionCenter.shared.isPremium
    }

    static func restore() async -> Bool {
        let center = SubscriptionCenter.shared
        do {
            let result = try await center.service.restorePurchases()
            await center.refresh()
            return result == .success && center.isPremium
        } catch {
            await center.refresh()
            return center.isPremium
        }
    }
}

struct PremiumGate: View {
    var onClose: () -> Void
    @State private var isSubscribed: Bool? = nil
    @State private var isRestoring = false

    var body: some View {
        Group {
            if isSubscribed == nil {
                ProgressView()
                    .tint(Color.rafeBrand)
                    .padding(.top, 60)
            } else if isSubscribed == true {
                VStack(spacing: 12) {
                    Text("You’re in 🌿")
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.top, 40)
                    Text("Thank you for supporting Rafe’s gentle mission.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                    Button {
                        isRestoring = true
                        Task {
                            isSubscribed = await PremiumStatus.restore()
                            isRestoring = false
                        }
                    } label: {
                        Text(isRestoring ? "Restoring…" : "Restore purchases")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.rafeBrand)
                    }
                    Text("Manage or cancel anytime in Settings → Subscriptions.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.8))
                    Spacer()
                }
                .padding(.horizontal, 26)
            } else {
                PaywallV2View(onBack: onClose, onFinish: onClose)
            }
        }
        .task { isSubscribed = await PremiumStatus.isSubscribed() }
    }
}

struct AccountSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            Text("Account")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            if data.appleID == nil {
                Text("Sign in with Apple to keep settings, meals and preferences in sync across your devices through iCloud.")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                Button {
                    signInApple { userID in
                        data.appleID = userID
                        data.persist()
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Sign in with Apple")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black))
                }
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.icloud")
                        .font(.system(size: 20))
                        .foregroundStyle(Color.rafeBrand)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Synced via iCloud")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Text("Your garden travels with you, privately.")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                    }
                    Spacer()
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
                Button("Sign out") {
                    data.appleID = nil
                    data.persist()
                    dismiss()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeBerry)
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
    }
}
