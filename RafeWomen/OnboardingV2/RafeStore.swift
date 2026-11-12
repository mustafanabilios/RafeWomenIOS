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

    func purchase(_ id: String) async {
        guard let product = products[id] else {
            lastError = "This plan is unavailable right now."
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
                } else {
                    lastError = "We couldn’t verify the purchase. Please try again."
                }
            case .userCancelled, .pending:
                break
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
