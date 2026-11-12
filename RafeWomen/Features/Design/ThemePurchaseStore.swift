import Foundation
import StoreKit
import Combine

enum ThemeProductCatalog {
    static let paidThemes: [RafeThemeID] = [.pearlPeony, .ivoryOnyx, .velvetVerdigris]
    static let productIDs: [String] = paidThemes.compactMap(productID(for:))

    static func productID(for theme: RafeThemeID) -> String? {
        switch theme {
        case .pearlPeony: "rafe.theme.pearlpeony"
        case .ivoryOnyx: "rafe.theme.ivoryonyx"
        case .velvetVerdigris: "rafe.theme.velvetverdigris"
        case .meadowLinen, .lavenderDusk: nil
        }
    }

    static func theme(for productID: String) -> RafeThemeID? {
        paidThemes.first { self.productID(for: $0) == productID }
    }

    static func requiredMeals(for theme: RafeThemeID) -> Int? {
        switch theme {
        case .pearlPeony: 90
        case .ivoryOnyx: 180
        case .velvetVerdigris: 800
        case .meadowLinen, .lavenderDusk: nil
        }
    }
}

/// An in-memory snapshot populated only from verified, non-revoked StoreKit transactions.
/// It is deliberately never persisted: a local flag is not proof of purchase.
final class ThemeOwnershipSnapshot: @unchecked Sendable {
    static let shared = ThemeOwnershipSnapshot()

    private let lock = NSLock()
    private var verifiedProductIDs: Set<String> = []

    private init() {}

    func owns(_ theme: RafeThemeID) -> Bool {
        guard let productID = ThemeProductCatalog.productID(for: theme) else { return theme == .meadowLinen }
        lock.lock()
        defer { lock.unlock() }
        return verifiedProductIDs.contains(productID)
    }

    func replace(with productIDs: Set<String>) {
        lock.lock()
        verifiedProductIDs = productIDs
        lock.unlock()
    }
}

enum ThemePurchaseResult: Equatable {
    case purchased
    case cancelled
    case pending
    case unavailable
    case unverified
    case failed
}

@MainActor
final class ThemePurchaseStore: ObservableObject {
    static let shared = ThemePurchaseStore()

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var purchasedThemeIDs: Set<RafeThemeID> = []
    @Published private(set) var isBusy = false

    private var updates: Task<Void, Never>?

    private init() {
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update,
                   ThemeProductCatalog.theme(for: transaction.productID) != nil,
                   transaction.productType == .nonConsumable {
                    await transaction.finish()
                }
                if case .verified(let transaction) = update,
                   SubscriptionCenter.storeKitProductIDs.contains(transaction.productID) {
                    await SubscriptionCenter.shared.refresh()
                    await Gatekeeper.shared.refresh()
                }
                await self?.refreshEntitlements()
            }
        }
        Task { await prepare() }
    }

    deinit {
        updates?.cancel()
    }

    func prepare() async {
        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: ThemeProductCatalog.productIDs)
            products = Dictionary(uniqueKeysWithValues: loaded
                .filter { $0.type == .nonConsumable }
                .map { ($0.id, $0) })
        } catch {
            products = [:]
        }
    }

    func price(for theme: RafeThemeID) -> String {
        guard let productID = ThemeProductCatalog.productID(for: theme) else { return "" }
        return products[productID]?.displayPrice ?? ""
    }

    func owns(_ theme: RafeThemeID) -> Bool {
        purchasedThemeIDs.contains(theme)
    }

    func purchase(_ theme: RafeThemeID) async -> ThemePurchaseResult {
        guard let productID = ThemeProductCatalog.productID(for: theme) else { return .unavailable }
        isBusy = true
        defer { isBusy = false }
        if products[productID] == nil { await loadProducts() }
        guard let product = products[productID], product.type == .nonConsumable else { return .unavailable }

        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification,
                      transaction.productID == productID,
                      transaction.productType == .nonConsumable,
                      transaction.revocationDate == nil else { return .unverified }
                purchasedThemeIDs.insert(theme)
                ThemeOwnershipSnapshot.shared.replace(with: Set(purchasedThemeIDs.compactMap(ThemeProductCatalog.productID(for:))))
                NotificationCenter.default.post(name: .rafeThemePurchasesChanged, object: nil)
                await transaction.finish()
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    func restorePurchases() async throws -> Bool {
        isBusy = true
        defer { isBusy = false }
        try await AppStore.sync()
        await refreshEntitlements()
        return !purchasedThemeIDs.isEmpty
    }

    func refreshEntitlements() async {
        var ownedProductIDs = Set<String>()
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  ThemeProductCatalog.theme(for: transaction.productID) != nil,
                  transaction.productType == .nonConsumable,
                  transaction.revocationDate == nil else { continue }
            ownedProductIDs.insert(transaction.productID)
        }
        purchasedThemeIDs = Set(ownedProductIDs.compactMap(ThemeProductCatalog.theme(for:)))
        ThemeOwnershipSnapshot.shared.replace(with: ownedProductIDs)
        NotificationCenter.default.post(name: .rafeThemePurchasesChanged, object: nil)
    }
}

extension Notification.Name {
    static let rafeThemePurchasesChanged = Notification.Name("rafeThemePurchasesChanged")
}
