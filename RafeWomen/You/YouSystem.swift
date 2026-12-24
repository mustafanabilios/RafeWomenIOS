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

@MainActor
func signInApple(onID: @escaping (String) -> Void, onError: @escaping (Error) -> Void) {
    AuthService.shared.signInWithApple(onID: onID, onError: onError)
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
    static func fileURL(_ store: RafeOnboardingData, weightStore: WeightStore = .shared) -> URL? {
        let payload = RafeDataExport(
            app: "Rafe",
            exportedAt: .now,
            name: store.name,
            stage: store.stage?.rawValue,
            age: store.age,
            height: store.height,
            weight: YouLogic.currentWeight(store),
            activity: store.activity,
            goal: store.goal,
            clinicianTarget: store.clinicianTarget,
            weights: weightStore.entries.map { ExportWeight(date: $0.date, kg: $0.kg) }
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
        #if DEBUG
        if RafeRehearsal.isOn { return RafeRehearsal.isPremium }
        #endif
        await SubscriptionCenter.shared.configureOnce()
        return SubscriptionCenter.shared.isPremium
    }

    static func restore() async -> Bool {
        let center = SubscriptionCenter.shared
        do {
            let result = try await center.service.restorePurchases()
            _ = try? await ThemePurchaseStore.shared.restorePurchases()
            await center.refresh()
            await Gatekeeper.shared.refresh()
            return result == .success && center.isPremium
        } catch {
            _ = try? await ThemePurchaseStore.shared.restorePurchases()
            await center.refresh()
            await Gatekeeper.shared.refresh()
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
                        .font(.themeSerif(size: 26, weight: .bold))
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
        .onReceive(NotificationCenter.default.publisher(for: .rafePremiumChanged)) { notification in
            isSubscribed = notification.object as? Bool ?? true
        }
    }
}

enum SyncPref {
    private static let key = "rafe.icloud.syncEnabled"
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

@MainActor
enum SyncBridge {
    /// Pauses sync without removing the private iCloud Drive copy.
    static func setEnabled(_ enabled: Bool) {
        RafeCloudSyncEngine.shared.setEnabled(enabled)
    }
}

// SYNC PREFLIGHT · engine:RafeCloudSyncEngine · decision:a · guardPoints:2 (outbound save + inbound apply)
struct AccountSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var syncOn = SyncPref.enabled
    @State private var driveAvailable: Bool?
    @State private var syncEngine = RafeCloudSyncEngine.shared

    private let seasonIcons = ["iphone", "icloud", "lock.shield.fill"]

    var body: some View {
        SheetGrammar(
            question: data.appleID == nil ? "Where should your garden live?" : "Your garden, kept safe.",
            mark: .seasonLoop(icons: seasonIcons, accent: Color.rafeBrand)
        ) { confirm in
            VStack(spacing: 12) {
                if data.appleID == nil {
                    Text("Everything works perfectly on this device alone. Sign in only if you want your garden to travel with you — privately, through iCloud.")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .multilineTextAlignment(.center)
                    Button {
                        signInApple { userID in
                            data.appleID = userID
                            data.persist()
                            RafeCloudSyncEngine.shared.setEnabled(SyncPref.enabled)
                            Task { await RafeCloudSyncEngine.shared.syncNow() }
                            confirm("Connected — your garden travels with you.")
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "apple.logo").font(.system(size: 16, weight: .semibold))
                            Text("Sign in with Apple").font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.rafeStroke))
                    }
                    Text("No account? No problem — local is a first-class home.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.7))
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Color.rafeOat))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Connected with Apple")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.rafeStroke)
                            Text(maskedID)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.rafeSub)
                        }
                        Spacer()
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Color.rafeBrand)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeOat))

                    VStack(alignment: .leading, spacing: 7) {
                        Toggle(isOn: $syncOn) {
                            HStack(spacing: 10) {
                                Image(systemName: syncOn ? "icloud.fill" : "icloud.slash.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(syncOn ? Color.rafeBrand : Color.rafeSub)
                                    .frame(width: 38, height: 38)
                                    .background(Circle().fill(Color.rafeOat))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("iCloud Sync")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(Color.rafeStroke)
                                    Text(syncOn ? "Your garden travels with you, privately."
                                                : "Paused — this device keeps its own copy.")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(Color.rafeSub)
                                }
                            }
                        }
                        .tint(Color.rafeBrand)
                        .onChange(of: syncOn) { _, enabled in
                            SyncPref.enabled = enabled
                            SyncBridge.setEnabled(enabled)
                            RafeFeedback.haptic(.rigid(0.3))
                        }
                        Text(syncStatus)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                            .padding(.leading, 48)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeSurf))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.rafeTrack, lineWidth: 1))

                    Button {
                        data.appleID = nil
                        data.persist()
                        AuthService.shared.signOut()
                        RafeCloudSyncEngine.shared.setEnabled(false)
                        confirm("Signed out. Your local data remains here; your existing iCloud data is unchanged.")
                    } label: {
                        Text("Sign out")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.rafeBerry)
                            .padding(.vertical, 8)
                    }
                }
            }
        }
        .onAppear { syncOn = SyncPref.enabled }
        .task { driveAvailable = await RafeICloudDriveStore.shared.isAvailable }
        .onReceive(NotificationCenter.default.publisher(for: .NSUbiquityIdentityDidChange)) { _ in
            Task { driveAvailable = await RafeICloudDriveStore.shared.isAvailable }
        }
    }

    private var syncStatus: String {
        if syncOn, driveAvailable == false {
            return "Turn on iCloud Drive in Settings → [your name] → iCloud to sync."
        }
        return syncEngine.status
    }

    private var maskedID: String {
        let id = data.appleID ?? ""
        guard id.count > 10 else { return id }
        return String(id.prefix(6)) + "…" + String(id.suffix(4))
    }
}
