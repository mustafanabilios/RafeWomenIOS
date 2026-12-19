import Foundation
import StoreKit
import Combine

@MainActor
final class RafeStore: ObservableObject {
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var isSubscribed = false
    @Published private(set) var isLoading = true
    @Published private(set) var lastError: String?

    private let productIDs = SubscriptionCenter.storeKitProductIDs

    init() {
        Task {
            await load()
            await refreshStatus()
            await Gatekeeper.shared.refresh()
        }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loadedProducts = try await Product.products(for: Array(productIDs))
            products = Dictionary(uniqueKeysWithValues: loadedProducts.map { ($0.id, $0) })
            lastError = nil
        } catch {
            lastError = "Couldn’t load plans. Please try again."
        }
    }

    /// `source` names the screen, for the purchase event.
    func purchase(_ id: String, source: String = "onboarding_plans") async {
        guard let product = products[id] else {
            lastError = "This plan is unavailable right now."
            RafePurchaseEvents.send(productID: id, result: "unavailable", source: source)
            await refreshStatus()
            await Gatekeeper.shared.refresh()
            return
        }

        var completedPurchase = false
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    lastError = nil
                    completedPurchase = true
                    RafePurchaseEvents.send(
                        product: product,
                        result: "success",
                        source: source,
                        trial: transaction.offer?.paymentMode == .freeTrial
                    )
                } else {
                    lastError = "We couldn’t verify the purchase. Please try again."
                    RafePurchaseEvents.send(productID: id, result: "unverified", source: source)
                }
            case .userCancelled:
                RafePurchaseEvents.send(productID: id, result: "cancelled", source: source)
            case .pending:
                RafePurchaseEvents.send(productID: id, result: "pending", source: source)
            @unknown default:
                break
            }
            await refreshStatus()
            await Gatekeeper.shared.refresh()
            if completedPurchase && !isSubscribed {
                lastError = "The subscription isn’t active yet. Please try again."
            }
        } catch {
            lastError = "Something went wrong. Please try again."
            RafePurchaseEvents.send(productID: id, result: "failed", source: source)
            await refreshStatus()
            await Gatekeeper.shared.refresh()
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
            await ThemePurchaseStore.shared.refreshEntitlements()
            lastError = nil
            await refreshStatus()
            await Gatekeeper.shared.refresh()
            if !isSubscribed {
                lastError = "No active Rafe subscription was found."
            }
        } catch {
            lastError = "Restore failed. Check your Apple ID and try again."
            await refreshStatus()
            await Gatekeeper.shared.refresh()
        }
    }

    private func refreshStatus() async {
        var hasActiveSubscription = false
        for await verification in Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification,
                  productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if let expirationDate = transaction.expirationDate, expirationDate <= .now {
                continue
            }
            hasActiveSubscription = true
            break
        }
        isSubscribed = hasActiveSubscription
    }
}

/// One `subscription_purchase` event per purchase attempt, from every
/// paywall, so both paywall models are measured the same way. No health
/// data: only the plan, the result and which screen.
enum RafePurchaseEvents {
    static func send(product: Product, result: String, source: String, trial: Bool) {
        let properties: [String: Any] = [
            "product": product.id,
            "result": result,
            "source": source,
            "trial": trial,
            "revenue": trial ? 0 : NSDecimalNumber(decimal: product.price).doubleValue,
            "list_price": NSDecimalNumber(decimal: product.price).doubleValue,
            "currency": product.priceFormatStyle.currencyCode,
        ]
        RafeAnalytics.capture("subscription_purchase", properties)
    }

    static func send(productID: String, result: String, source: String) {
        RafeAnalytics.capture("subscription_purchase", [
            "product": productID,
            "result": result,
            "source": source,
            "trial": false,
        ])
    }
}
