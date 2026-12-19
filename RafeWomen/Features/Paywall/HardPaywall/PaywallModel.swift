//
//  PaywallModel.swift
//  RafeWomen
//
//  The paywall A/B test (PostHog flag `paywall-model`).
//
//  • control = Rafe as it always was: free to use, Pro offered later.
//  • test    = hard paywall: after onboarding she sees her plan, then the
//              plans page, and the app opens only with the yearly trial or
//              the monthly plan.
//
//  Only fresh installs take part: the model is decided once, when she
//  reaches the end of onboarding, and saved so it never changes. Everyone
//  who finished onboarding before this build has no saved model and stays
//  on control for good. If PostHog's flags haven't arrived by then, she
//  gets control and is not counted.
//

import Foundation
import StoreKit
import UserNotifications

enum PaywallModel: String, CaseIterable {
    case control
    case test

    /// Her real assignment, saved at the end of onboarding.
    static let assignedKey = "rafe.ab.paywallModel"
    /// A forced model for checking both on TestFlight (Diagnostics). It
    /// changes what onboarding shows, never who is locked out of the app.
    static let overrideKey = "rafe.ab.paywallModel.override"

    static var assigned: PaywallModel? { assigned(in: .standard) }
    static var forced: PaywallModel? { forced(in: .standard) }

    static func assigned(in defaults: UserDefaults) -> PaywallModel? {
        defaults.string(forKey: assignedKey).flatMap(PaywallModel.init(rawValue:))
    }

    static func forced(in defaults: UserDefaults) -> PaywallModel? {
        defaults.string(forKey: overrideKey).flatMap(PaywallModel.init(rawValue:))
    }

    /// The model for the end of onboarding. The first call decides it and
    /// saves it; reading the flag is what counts her into the experiment.
    /// `flag` is PostHog's answer (injected in tests).
    @MainActor
    static func resolveAtOnboardingEnd(
        defaults: UserDefaults = .standard,
        flag: () -> String? = { RafeAnalytics.variant(.paywallModel) }
    ) -> PaywallModel {
        if let forced = forced(in: defaults) { return forced }
        if let assigned = assigned(in: defaults) { return assigned }
        var model = PaywallModel.control
        var counted = false
        if let value = flag(),
           let variant = PaywallModel(rawValue: value) {
            model = variant
            counted = true
        }
        defaults.set(model.rawValue, forKey: assignedKey)
        RafeAnalytics.register(["paywall_model": model.rawValue])
        RafeAnalytics.capture("paywall_model_assigned", [
            "model": model.rawValue,
            "counted": counted,
        ])
        return model
    }

    /// True when the app itself needs an active plan. Only her saved
    /// assignment counts, so the Diagnostics override can't lock anyone out.
    static var locksApp: Bool { locksApp(in: .standard) }

    static func locksApp(in defaults: UserDefaults) -> Bool {
        assigned(in: defaults) == .test
    }
}

/// The two plans the hard paywall offers. The yearly trial is its own
/// product (same subscription group as the others) so the 3-day free trial
/// never reaches the control group's plans.
enum HardPaywallProducts {
    static let yearlyTrial = "rafe.yearly.trial"
    static let monthly = "rafe.monthly"
}

// MARK: - Trial

/// Her current free trial, if she is in one.
struct RafeTrial: Equatable {
    let productID: String
    let endsAt: Date
    let willRenew: Bool

    /// Whole days left, counting today: 3, 2, 1.
    var daysLeft: Int {
        let hours = endsAt.timeIntervalSinceNow / 3600
        return max(1, Int((hours / 24).rounded(.up)))
    }
}

/// One look at her subscription, for the trial card, the reminder and the
/// daily `subscription_state` event.
struct RafeSubscriptionSnapshot: Equatable {
    var active = false
    var productID: String?
    var trial: RafeTrial?

    var paidActive: Bool { active && trial == nil }

    @MainActor
    static func load() async -> RafeSubscriptionSnapshot {
        var snapshot = RafeSubscriptionSnapshot()
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  SubscriptionCenter.storeKitProductIDs.contains(transaction.productID),
                  transaction.productType == .autoRenewable,
                  transaction.revocationDate == nil,
                  let expiration = transaction.expirationDate,
                  expiration > .now else { continue }
            snapshot.active = true
            snapshot.productID = transaction.productID
            if transaction.offer?.type == .introductory,
               transaction.offer?.paymentMode == .freeTrial {
                let willRenew = await willAutoRenew(transaction)
                snapshot.trial = RafeTrial(
                    productID: transaction.productID,
                    endsAt: expiration,
                    willRenew: willRenew
                )
            }
            break
        }
        return snapshot
    }

    private static func willAutoRenew(_ transaction: Transaction) async -> Bool {
        guard let group = transaction.subscriptionGroupID,
              let statuses = try? await Product.SubscriptionInfo.status(for: group) else { return true }
        for status in statuses {
            guard case .verified(let info) = status.renewalInfo,
                  info.currentProductID == transaction.productID
                    || info.originalTransactionID == transaction.originalID else { continue }
            return info.willAutoRenew
        }
        return true
    }
}

/// Keeps the "your trial ends tomorrow" reminder in step with her trial,
/// and sends one `subscription_state` event a day (how trial to paid is
/// read in PostHog).
@MainActor
enum RafeSubscriptionPulse {
    private static let lastStateDayKey = "rafe.ab.subscriptionStateDay"

    static func refresh() async {
        let snapshot = await RafeSubscriptionSnapshot.load()
        await TrialReminder.sync(snapshot.trial)
        sendDailyState(snapshot)
    }

    private static func sendDailyState(_ snapshot: RafeSubscriptionSnapshot) {
        let today = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        let defaults = UserDefaults.standard
        guard defaults.double(forKey: lastStateDayKey) != today, RafeAnalytics.isStarted else { return }
        defaults.set(today, forKey: lastStateDayKey)
        RafeAnalytics.capture("subscription_state", [
            "active": snapshot.active,
            "paid_active": snapshot.paidActive,
            "in_trial": snapshot.trial != nil,
            "will_renew": snapshot.trial?.willRenew ?? snapshot.active,
            "product": snapshot.productID ?? "none",
        ])
    }
}

/// The reminder the hard paywall promises: one day before the trial ends,
/// only while it will renew, and only if notifications are allowed.
enum TrialReminder {
    static let identifier = "rafe.trial.reminder"

    static func sync(_ trial: RafeTrial?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let trial, trial.willRenew else { return }
        let fireAt = trial.endsAt.addingTimeInterval(-24 * 3600)
        guard fireAt > Date().addingTimeInterval(60) else { return }
        switch await ReminderScheduler.authorizationStatus() {
        case .authorized, .provisional, .ephemeral: break
        default: return
        }
        let content = UNMutableNotificationContent()
        content.title = "Your free trial ends tomorrow"
        content.body = "Your yearly plan starts tomorrow. Keep growing your garden, or cancel in Settings. No surprises."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        )
        try? await center.add(request)
    }
}
