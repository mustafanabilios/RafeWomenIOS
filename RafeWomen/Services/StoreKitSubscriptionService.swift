//
//  StoreKitSubscriptionService.swift
//  RafeWomen
//
//  StoreKit 2 implementation of SubscriptionServicing, used when no
//  RevenueCat key is present. It sells the same App Store products as the
//  onboarding paywall (RafeStore): `rafe.weekly`, `rafe.monthly` and
//  `rafe.yearly`. Prices are read live from the store products.
//

import Foundation
import StoreKit

final class StoreKitSubscriptionService: SubscriptionServicing {

    enum ServiceError: LocalizedError {
        case noProducts
        case unknownPackage

        var errorDescription: String? {
            switch self {
            case .noProducts:
                return "No plans are available right now. Check your connection and try again shortly."
            case .unknownPackage:
                return "That plan is no longer available. Please try again."
            }
        }
    }

    static let productIDs: [String] = ["rafe.weekly", "rafe.monthly", "rafe.yearly"]
    private var productsByID: [String: Product] = [:]

    func configure() async throws {
        // StoreKit 2 needs no configuration.
    }

    var isPremium: Bool {
        get async {
            for await verification in Transaction.currentEntitlements {
                guard case .verified(let transaction) = verification,
                      Self.productIDs.contains(transaction.productID),
                      transaction.revocationDate == nil else { continue }
                if let expirationDate = transaction.expirationDate, expirationDate <= Date() {
                    continue
                }
                return true
            }
            return false
        }
    }

    func currentOffering() async throws -> SubscriptionOffering {
        let loaded = try await Product.products(for: Self.productIDs)
        guard !loaded.isEmpty else { throw ServiceError.noProducts }
        productsByID = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
        let packages = loaded.map { product in
            SubscriptionPackage(
                productIdentifier: product.id,
                title: Self.title(for: product.id),
                period: Self.period(for: product.id),
                displayPrice: product.displayPrice
            )
        }
        return SubscriptionOffering(identifier: "default", packages: packages)
    }

    func purchase(_ package: SubscriptionPackage) async throws -> SubscriptionResult {
        if productsByID[package.productIdentifier] == nil {
            _ = try? await currentOffering()
        }
        guard let product = productsByID[package.productIdentifier] else {
            throw ServiceError.unknownPackage
        }
        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                return .failed("We couldn’t verify the purchase. Please try again.")
            }
            await transaction.finish()
            return await isPremium
                ? .success
                : .failed("The subscription isn’t active yet. Please try again.")
        case .userCancelled:
            return .cancelled
        case .pending:
            return .failed("Your purchase is pending approval.")
        @unknown default:
            return .failed("Something went wrong. Please try again.")
        }
    }

    func restorePurchases() async throws -> SubscriptionResult {
        try await AppStore.sync()
        return await isPremium
            ? .success
            : .failed("No active Rafe subscription was found.")
    }

    private static func period(for id: String) -> SubscriptionPeriod {
        switch id {
        case "rafe.weekly": return .weekly
        case "rafe.yearly": return .annual
        default: return .monthly
        }
    }

    private static func title(for id: String) -> String {
        switch period(for: id) {
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .annual: return "Yearly"
        }
    }
}
