//
//  MockSubscriptionService.swift
//  RafeWomen
//
//  Offline stand-in for the RevenueCat-backed service. It mirrors the
//  configured entitlement `premium`, offering `default`, and subscription
//  products `rafe.weekly`, `rafe.monthly`, `rafe.yearly` — so
//  the paywall feature can be built against the same shape. It deliberately
//  provides no display price; real prices come from StoreKit or RevenueCat.
//

import Foundation

final class MockSubscriptionService: SubscriptionServicing {

    private(set) var isPremium = false

    /// Mirrors the RevenueCat offering `default` planned for launch.
    private let mockOffering = SubscriptionOffering(
        identifier: "default",
        packages: [
            SubscriptionPackage(
                productIdentifier: "rafe.weekly",
                title: "Weekly",
                period: .weekly,
                displayPrice: ""
            ),
            SubscriptionPackage(
                productIdentifier: "rafe.monthly",
                title: "Monthly",
                period: .monthly,
                displayPrice: ""
            ),
            SubscriptionPackage(
                productIdentifier: "rafe.yearly",
                title: "Annual",
                period: .annual,
                displayPrice: ""
            )
        ]
    )

    func configure() async throws {
        // No store connection is needed for the mock.
    }

    func currentOffering() async throws -> SubscriptionOffering {
        mockOffering
    }

    func purchase(_ package: SubscriptionPackage) async throws -> SubscriptionResult {
        // The mock grants premium immediately so gated features can be
        // exercised during development.
        isPremium = true
        return .success
    }

    func restorePurchases() async throws -> SubscriptionResult {
        .success
    }
}
