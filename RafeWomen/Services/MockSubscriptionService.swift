//
//  MockSubscriptionService.swift
//  RafeWomen
//
//  Offline stand-in for the RevenueCat-backed service. It mirrors the
//  planned configuration — entitlement `premium`, offering `default`,
//  products `calo_weekly_v1`, `calo_monthly_v1`, `calo_annual_v1` — so
//  the paywall feature can be built against the same shape. The display
//  prices here are clearly-labelled mock values; the real service reads
//  prices live from store products and never hardcodes them.
//

import Foundation

final class MockSubscriptionService: SubscriptionServicing {

    private(set) var isPremium = false

    /// Mirrors the RevenueCat offering `default` planned for launch.
    private let mockOffering = SubscriptionOffering(
        identifier: "default",
        packages: [
            SubscriptionPackage(
                productIdentifier: "calo_weekly_v1",
                title: "Weekly",
                period: .weekly,
                displayPrice: "Mock price — set in RevenueCat"
            ),
            SubscriptionPackage(
                productIdentifier: "calo_monthly_v1",
                title: "Monthly",
                period: .monthly,
                displayPrice: "Mock price — set in RevenueCat"
            ),
            SubscriptionPackage(
                productIdentifier: "calo_annual_v1",
                title: "Annual",
                period: .annual,
                displayPrice: "Mock price — set in RevenueCat"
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
