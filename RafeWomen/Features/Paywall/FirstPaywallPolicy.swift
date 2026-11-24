//
//  FirstPaywallPolicy.swift
//  RafeWomen
//
//  When Rafe may first mention Pro, and how.
//
//  • Never during the first session. A session is one launch; it also ends
//    when Rafe comes back after 30+ minutes in the background.
//  • Only after she has logged 3 meals (pantry templates don't count).
//  • As a calm Rafe bottom sheet (DesignSystem/RafeSheet.swift), never a
//    full-screen cover. The full plans page opens only when she taps
//    "See Rafe Pro".
//
//  Performance: no timers and no continuous rendering. The only motion is
//  the system sheet presentation.
//

import SwiftUI
import UIKit

// MARK: - Session

@MainActor
enum RafeSession {
    private static let launchCountKey = "rafe.session.launchCount"
    /// Coming back after this long in the background starts a new session.
    private static let newSessionAfter: TimeInterval = 30 * 60

    /// True for the whole first launch after a fresh install.
    private(set) static var isFirstSession = false
    private static var didBegin = false
    private static var backgroundedAt: Date?

    /// Call once, from the App's init.
    static func begin() {
        guard !didBegin else { return }
        didBegin = true
        let defaults = UserDefaults.standard
        var count = defaults.integer(forKey: launchCountKey)
        // People who had Rafe before this counter existed are not new.
        if count == 0, isExistingInstall(defaults) { count = 1 }
        count += 1
        defaults.set(count, forKey: launchCountKey)
        isFirstSession = count == 1
    }

    static func noteBackgrounded() {
        backgroundedAt = .now
    }

    static func noteActive() {
        defer { backgroundedAt = nil }
        guard isFirstSession, let backgroundedAt,
              Date().timeIntervalSince(backgroundedAt) >= newSessionAfter else { return }
        isFirstSession = false
    }

    private static func isExistingInstall(_ defaults: UserDefaults) -> Bool {
        let seenWhatsNew = !(defaults.string(forKey: "rafe.whatsNew.lastSeenCatalogID") ?? "").isEmpty
        return seenWhatsNew
            || defaults.bool(forKey: "rafe.paywall.firstBloomShown")
            || defaults.bool(forKey: "rafe.seed.ceremonyPlanted")
    }
}

// MARK: - Policy

enum FirstPaywallPolicy {
    /// Meals she logs before Rafe first mentions Pro.
    static let mealsBeforeFirstAsk = 3
    /// The same key PaywallCoordinator writes, so nobody is asked twice.
    static let shownKey = "rafe.paywall.firstBloomShown"

    @MainActor
    static func isDue(loggedMeals: Int) -> Bool {
        !RafeSession.isFirstSession
            && loggedMeals >= mealsBeforeFirstAsk
            && !UserDefaults.standard.bool(forKey: shownKey)
    }
}

// MARK: - Presentation check

@MainActor
enum RafePresentation {
    /// True when nothing is presented over the root (no sheet, cover or
    /// alert), so a new sheet will really appear and won't stack on top of
    /// another one.
    static var isClear: Bool {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        guard let root = window?.rootViewController else { return false }
        return root.presentedViewController == nil
    }
}

// MARK: - The soft ask

/// The first, gentle mention of Pro. She has just seen Rafe work three
/// times, so the sheet celebrates that first and offers Pro second.
struct PaywallSoftAskSheet: View {
    let mealCount: Int
    var onSeePro: () -> Void
    var onLater: () -> Void

    private static let highlights: [ProFeature] = [.unlimitedAnalyses, .talkToLog, .fullHistory]

    var body: some View {
        RafeSheetCard(
            eyebrow: Text("\(max(mealCount, FirstPaywallPolicy.mealsBeforeFirstAsk)) plates logged"),
            title: Text("Rafe is starting to learn your rhythm"),
            icon: { RafeSheetSymbol(systemName: "leaf") }
        ) {
            VStack(spacing: 14) {
                RafeSheetMessage(Text("Rafe stays free to use. If you'd like more room to grow, Pro adds:"))
                VStack(spacing: 8) {
                    ForEach(Self.highlights) { feature in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.rafeBrand)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feature.title)
                                    .font(.themeSans(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.rafeStroke)
                                Text(feature.whisper)
                                    .font(.themeSans(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.rafeSub)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.rafeOat)
                        )
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        } actions: {
            Button("See Rafe Pro", action: onSeePro)
                .buttonStyle(RafeSheetPrimaryButtonStyle())
            Button("Not now", action: onLater)
                .buttonStyle(RafeSheetSecondaryButtonStyle())
        }
        .onAppear { RafeFeedback.haptic(.soft(0.6)) }
    }
}
