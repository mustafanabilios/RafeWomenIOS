import Foundation
import Combine

@MainActor
final class ProGiftStore: ObservableObject {
    static let shared = ProGiftStore()

    private struct Ledger: Codable, Equatable {
        var earnedAt: Date? = nil
        var startedAt: Date? = nil
        var announcementDismissed = false
    }

    private static let cloudKey = "rafe.proGift.ledger.v1"
    private let defaults: UserDefaults
    private let keyPrefix: String
    private let cloudStore: NSUbiquitousKeyValueStore?
    private let clock: () -> Date
    private var ledger: Ledger
    private var cloudObserver: NSObjectProtocol?
    private var expiryTask: Task<Void, Never>?

    @Published private(set) var revision = 0

    init(defaults: UserDefaults = .standard,
         keyPrefix: String = "rafe.proGift",
         cloudStore: NSUbiquitousKeyValueStore? = .default,
         clock: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.cloudStore = cloudStore
        self.clock = clock
        cloudStore?.synchronize()
        let local = defaults.data(forKey: "\(keyPrefix).ledger")
            .flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
        let remote = cloudStore?.data(forKey: Self.cloudKey)
            .flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
        ledger = Self.merge(local, remote)
        persist(notify: false)
        scheduleExpiryNotification()
        if let cloudStore {
            cloudObserver = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: cloudStore,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.mergeCloudLedger() }
            }
        }
    }

    deinit {
        expiryTask?.cancel()
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
    }

    var isEarned: Bool { ledger.earnedAt != nil }
    var isPending: Bool { isEarned && ledger.startedAt == nil }
    var startsAt: Date? { ledger.startedAt }
    var expirationDate: Date? { ledger.startedAt?.addingTimeInterval(30 * 24 * 60 * 60) }
    var isActive: Bool { expirationDate.map { $0 > clock() } ?? false }
    var isExpired: Bool { expirationDate.map { $0 <= clock() } ?? false }
    var announcementPending: Bool { isEarned && ledger.startedAt != nil && !ledger.announcementDismissed }

    func evaluate(mealCount: Int, paidSubscriptionActive: Bool, statusResolved: Bool) {
        guard mealCount >= 500 else { return }
        var changed = false
        if ledger.earnedAt == nil {
            ledger.earnedAt = clock()
            changed = true
        }
        if statusResolved, ledger.startedAt == nil, !paidSubscriptionActive {
            ledger.startedAt = clock()
            changed = true
        }
        guard changed else { return }
        persist()
    }

    func paidSubscriptionStatusDidUpdate(_ isActive: Bool, statusResolved: Bool) {
        guard statusResolved, isEarned, ledger.startedAt == nil, !isActive else { return }
        ledger.startedAt = clock()
        persist()
    }

    func acknowledgeAnnouncement() {
        guard announcementPending else { return }
        ledger.announcementDismissed = true
        persist()
    }

    func refreshExpiry() {
        revision &+= 1
        NotificationCenter.default.post(name: .rafeProGiftChanged, object: nil)
    }

    private func persist(notify: Bool = true) {
        let data = try? JSONEncoder().encode(ledger)
        defaults.set(data, forKey: "\(keyPrefix).ledger")
        cloudStore?.set(data, forKey: Self.cloudKey)
        cloudStore?.synchronize()
        scheduleExpiryNotification()
        if notify {
            revision &+= 1
            NotificationCenter.default.post(name: .rafeProGiftChanged, object: nil)
        }
    }

    private func mergeCloudLedger() {
        guard let remote = cloudStore?.data(forKey: Self.cloudKey)
            .flatMap({ try? JSONDecoder().decode(Ledger.self, from: $0) }) else { return }
        let merged = Self.merge(ledger, remote)
        guard merged != ledger else { return }
        ledger = merged
        persist()
    }

    private func scheduleExpiryNotification() {
        expiryTask?.cancel()
        guard let expirationDate else { return }
        let delay = max(0, expirationDate.timeIntervalSince(clock()))
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.refreshExpiry()
        }
    }

    private static func merge(_ lhs: Ledger, _ rhs: Ledger) -> Ledger {
        let earnedAt = [lhs.earnedAt, rhs.earnedAt].compactMap { $0 }.min()
        let startedAt = [lhs.startedAt, rhs.startedAt].compactMap { $0 }.min()
        return Ledger(
            earnedAt: earnedAt,
            startedAt: startedAt,
            announcementDismissed: lhs.announcementDismissed || rhs.announcementDismissed
        )
    }
}

extension Notification.Name {
    static let rafeProGiftChanged = Notification.Name("rafeProGiftChanged")
}
