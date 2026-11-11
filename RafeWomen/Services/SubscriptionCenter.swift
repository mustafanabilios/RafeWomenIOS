//
//  SubscriptionCenter.swift
//  RafeWomen
//
//  The app's single source of premium state. It uses RevenueCat when its
//  key is configured and otherwise falls back to StoreKit 2 with
//  `rafe.weekly`, `rafe.monthly` and `rafe.yearly`. Earned Pro gifts are
//  tracked separately from StoreKit transactions.
//

import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class SubscriptionCenter {

    static let shared = SubscriptionCenter()
    static let storeKitProductIDs: Set<String> = ["rafe.weekly", "rafe.monthly", "rafe.yearly"]

    let service: SubscriptionServicing

    private(set) var isPremium = false
    private(set) var paidSubscriptionActive = false
    private(set) var hasResolvedPaidSubscriptionStatus = false

    private var servicePremium = false
    private var giftObserver: NSObjectProtocol?
    private var transactionUpdates: Task<Void, Never>?

    private init() {
        service = ApiKeyManager.shared.has(key: "REVENUECAT_API_KEY")
            ? RevenueCatSubscriptionService()
            : StoreKitSubscriptionService()
        giftObserver = NotificationCenter.default.addObserver(
            forName: .rafeProGiftChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshEffectivePremium() }
        }
        transactionUpdates = Task { [weak self] in
            for await update in Transaction.updates {
                guard !Task.isCancelled,
                      case .verified(let transaction) = update,
                      Self.storeKitProductIDs.contains(transaction.productID),
                      transaction.productType == .autoRenewable else { continue }
                await transaction.finish()
                await self?.refresh()
                await Gatekeeper.shared.refresh()
            }
        }
    }

    /// Configures the underlying service once and refreshes premium state.
    /// Safe to call repeatedly.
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
        let serviceIsPremium: Bool
        let serviceStatusResolved: Bool
        if let revenueCat = service as? RevenueCatSubscriptionService {
            let status = await revenueCat.resolvedPremiumStatus()
            serviceIsPremium = status.isPremium
            serviceStatusResolved = status.isResolved
        } else {
            serviceIsPremium = await service.isPremium
            serviceStatusResolved = true
        }

        let storeKitSubscriptionIsActive = await hasActiveStoreKitSubscription()
        if serviceStatusResolved {
            servicePremium = serviceIsPremium || storeKitSubscriptionIsActive
            paidSubscriptionActive = storeKitSubscriptionIsActive
                || ((service is RevenueCatSubscriptionService) && serviceIsPremium)
            hasResolvedPaidSubscriptionStatus = true
        } else {
            servicePremium = servicePremium || storeKitSubscriptionIsActive
            paidSubscriptionActive = paidSubscriptionActive || storeKitSubscriptionIsActive
        }
        ProGiftStore.shared.paidSubscriptionStatusDidUpdate(
            paidSubscriptionActive,
            statusResolved: hasResolvedPaidSubscriptionStatus
        )
        refreshEffectivePremium()
    }

    func refreshEffectivePremium() {
        let updated = servicePremium || paidSubscriptionActive || ProGiftStore.shared.isActive
        guard updated != isPremium else { return }
        isPremium = updated
        NotificationCenter.default.post(name: .rafePremiumChanged, object: isPremium)
    }

    private func hasActiveStoreKitSubscription() async -> Bool {
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  Self.storeKitProductIDs.contains(transaction.productID),
                  transaction.productType == .autoRenewable,
                  transaction.revocationDate == nil,
                  let expirationDate = transaction.expirationDate,
                  expirationDate > .now else { continue }
            return true
        }
        return false
    }
}
