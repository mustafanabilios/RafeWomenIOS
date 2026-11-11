//
//  RevenueCatSubscriptionService.swift
//  RafeWomen
//
//  The real SubscriptionServicing implementation, backed by RevenueCat:
//  entitlement `premium`, offering `default`, products `rafe.weekly`,
//  `rafe.monthly` and `rafe.yearly`. All display prices are read
//  live from the store products. The public Apple API key lives in the
//  Keychain via ApiKeyManager — never in code or Info.plist.
//

import Foundation
import RevenueCat

final class RevenueCatSubscriptionService: SubscriptionServicing {

    enum ServiceError: LocalizedError {
        case missingAPIKey
        case noCurrentOffering
        case unknownPackage

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "Rafe Premium isn't connected yet — add the RevenueCat public key in the app's secure key card."
            case .noCurrentOffering:
                return "No plans are available right now. Check your connection and try again shortly."
            case .unknownPackage:
                return "That plan is no longer available. Please try again."
            }
        }
    }

    private let entitlementIdentifier = "premium"
    private let offeringIdentifier = "default"
    private var packagesByID: [String: Package] = [:]
    private static var isConfigured = false

    func configure() async throws {
        guard !Self.isConfigured else { return }
        guard let apiKey = ApiKeyManager.shared.get(key: "REVENUECAT_API_KEY"),
              !apiKey.isEmpty else {
            throw ServiceError.missingAPIKey
        }
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: apiKey)
        Self.isConfigured = true
    }

    var isPremium: Bool {
        get async {
            let status = await resolvedPremiumStatus()
            return status.isPremium
        }
    }

    func resolvedPremiumStatus() async -> (isPremium: Bool, isResolved: Bool) {
        guard Self.isConfigured else { return (false, false) }
        do {
            let info = try await Purchases.shared.customerInfo()
            return (info.entitlements[entitlementIdentifier]?.isActive == true, true)
        } catch {
            return (false, false)
        }
    }

    func currentOffering() async throws -> SubscriptionOffering {
        // Idempotent: safe even when configure() has already run.
        try await configure()
        let offerings = try await Purchases.shared.offerings()
        // Prefer the curated offering named `default`; fall back to
        // whatever RevenueCat currently marks as current.
        guard let chosen = offerings.offering(identifier: offeringIdentifier) ?? offerings.current else {
            throw ServiceError.noCurrentOffering
        }

        var packages: [SubscriptionPackage] = []
        packagesByID.removeAll(keepingCapacity: true)
        for rcPackage in chosen.availablePackages {
            let identifier = rcPackage.storeProduct.productIdentifier
            packagesByID[identifier] = rcPackage
            packages.append(SubscriptionPackage(
                productIdentifier: identifier,
                title: Self.title(for: rcPackage),
                period: Self.period(for: rcPackage),
                displayPrice: rcPackage.storeProduct.localizedPriceString
            ))
        }
        return SubscriptionOffering(identifier: chosen.identifier, packages: packages)
    }

    func purchase(_ package: SubscriptionPackage) async throws -> SubscriptionResult {
        guard let rcPackage = packagesByID[package.productIdentifier] else {
            throw ServiceError.unknownPackage
        }
        let result = try await Purchases.shared.purchase(package: rcPackage)
        if result.userCancelled { return .cancelled }
        if result.customerInfo.entitlements[entitlementIdentifier]?.isActive == true {
            return .success
        }
        return .failed("The purchase completed but premium isn't active yet. Try restoring your purchases.")
    }

    func restorePurchases() async throws -> SubscriptionResult {
        let info = try await Purchases.shared.restorePurchases()
        if info.entitlements[entitlementIdentifier]?.isActive == true {
            return .success
        }
        return .failed("No active subscription was found for this Apple ID.")
    }

    // MARK: - Package mapping

    private static func title(for package: Package) -> String {
        switch period(for: package) {
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .annual: return "Annual"
        }
    }

    private static func period(for package: Package) -> SubscriptionPeriod {
        switch package.packageType {
        case .weekly: return .weekly
        case .monthly: return .monthly
        case .annual: return .annual
        default:
            // Derive from the store product's subscription period when
            // the package type is unknown or custom.
            if let period = package.storeProduct.subscriptionPeriod {
                switch (period.unit, period.value) {
                case (.day, 7): return .weekly
                case (.month, 1): return .monthly
                case (.year, 1): return .annual
                default: break
                }
            }
            return .monthly
        }
    }
}
