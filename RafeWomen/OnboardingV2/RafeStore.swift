import Foundation
import StoreKit
import Combine

@MainActor
final class RafeStore: ObservableObject {
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var isSubscribed = false
    @Published private(set) var lastError: String?

    private var updates: Task<Void, Never>?
    private let productIDs: Set<String> = ["rafe.weekly", "rafe.monthly", "rafe.yearly"]

    init() {
        updates = Task { [weak self] in
            for await _ in Transaction.updates {
                await self?.refreshStatus()
                await Gatekeeper.shared.refresh()
            }
        }
        Task {
            await load()
            await refreshStatus()
            await Gatekeeper.shared.refresh()
        }
    }

    deinit {
        updates?.cancel()
    }

    func load() async {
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
            return
        }

        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    lastError = "We couldn’t verify the purchase. Please try again."
                    return
                }
                await transaction.finish()
                lastError = nil
                await refreshStatus()
                await Gatekeeper.shared.refresh()
                if !isSubscribed {
                    lastError = "The subscription isn’t active yet. Please try again."
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            lastError = "Something went wrong. Please try again."
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
            lastError = nil
            await refreshStatus()
            await Gatekeeper.shared.refresh()
            if !isSubscribed {
                lastError = "No active Rafe subscription was found."
            }
        } catch {
            lastError = "Restore failed. Check your Apple ID and try again."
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
