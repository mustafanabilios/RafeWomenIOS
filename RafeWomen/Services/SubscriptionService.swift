//
//  SubscriptionService.swift
//  RafeWomen
//
//  Abstraction over subscriptions. The concrete RevenueCat
//  implementation arrives with its own feature; it will use the
//  entitlement `premium`, the offering `default` and the products
//  `calo_weekly_v1`, `calo_monthly_v1` and `calo_annual_v1`, reading
//  all display prices live from the store products. No public or secret
//  key is ever committed or embedded.
//

import Foundation

enum SubscriptionPeriod: String, Codable, Sendable {
    case weekly
    case monthly
    case annual
}

/// One purchasable plan. `displayPrice` always comes from the store
/// product; it is never hardcoded in shipping code.
struct SubscriptionPackage: Equatable, Identifiable, Sendable {
    let productIdentifier: String
    let title: String
    let period: SubscriptionPeriod
    let displayPrice: String

    var id: String { productIdentifier }
}

/// A curated set of packages, mirroring RevenueCat offerings.
struct SubscriptionOffering: Equatable, Sendable {
    let identifier: String
    let packages: [SubscriptionPackage]
}

enum SubscriptionResult: Equatable, Sendable {
    case success
    case cancelled
    case failed(String)
}

protocol SubscriptionServicing {
    /// Whether the `premium` entitlement is currently active.
    var isPremium: Bool { get async }
    func configure() async throws
    func currentOffering() async throws -> SubscriptionOffering
    func purchase(_ package: SubscriptionPackage) async throws -> SubscriptionResult
    func restorePurchases() async throws -> SubscriptionResult
}
