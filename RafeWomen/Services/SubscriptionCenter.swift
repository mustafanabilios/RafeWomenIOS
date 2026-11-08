//
//  SubscriptionCenter.swift
//  RafeWomen
//
//  The app's single source of premium state. It picks the RevenueCat
//  service when the public key is configured in the Keychain and falls
//  back to StoreKit 2 otherwise (products `rafe.weekly`, `rafe.monthly`,
//  `rafe.yearly` — the same ones the onboarding paywall sells).
//

import Foundation
import Observation

@MainActor
@Observable
final class SubscriptionCenter {

    static let shared = SubscriptionCenter()

    let service: SubscriptionServicing

    private(set) var isPremium = false

    private init() {
        service = ApiKeyManager.shared.has(key: "REVENUECAT_API_KEY")
            ? RevenueCatSubscriptionService()
            : StoreKitSubscriptionService()
    }

    /// Configures the underlying service once and refreshes premium
    /// state. Safe to call repeatedly.
    func configure() async {
        do {
            try await service.configure()
        } catch {
            // Missing or invalid key: the paywall explains what to do.
            // The free experience stays fully available either way.
        }
        await refresh()
    }

    func refresh() async {
        isPremium = await service.isPremium
    }
}
