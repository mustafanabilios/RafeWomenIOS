//
//  ReturningUser.swift
//  RafeWomen
//
//  "Welcome back to the Rafe family": knowing that someone already used
//  Rafe with this iCloud account, and bringing her data home on a fresh
//  install.
//
//  • ReturningUser — a tiny iCloud key-value marker ("this iCloud account
//    finished Rafe setup before") plus a local "she already chose" flag.
//  • ReturningUserDetector — answers "returning or new?" from the marker or
//    from sync files other installs left in iCloud Drive. Event-driven only
//    (key-value change notification, one NSMetadataQuery). No timers, no
//    polling; the only wait is one bounded sleep used as a timeout.
//  • RafeRestoreFlow — one restore pass where the iCloud copy wins.
//

import Foundation
import Observation
import SwiftData

enum ReturningUser {
    private static let cloudKey = "rafe.returningUser.v1"
    private static let choiceKey = "rafe.returningUser.choiceMade.v1"

    /// The iCloud account finished Rafe setup on some install before.
    static var hasCloudMarker: Bool {
        let store = NSUbiquitousKeyValueStore.default
        store.synchronize()
        return store.dictionary(forKey: cloudKey) != nil
    }

    /// Called after a successful sync on an onboarded install. Writes only
    /// when the value would change, so it never churns iCloud.
    static func markOnboardedInCloud(appleUserID: String?) {
        if !choiceMade { choiceMade = true }
        let store = NSUbiquitousKeyValueStore.default
        if let existing = store.dictionary(forKey: cloudKey),
           existing["appleUserID"] as? String == appleUserID { return }
        var value: [String: Any] = ["onboardedAt": Date().timeIntervalSince1970]
        if let appleUserID { value["appleUserID"] = appleUserID }
        store.set(value, forKey: cloudKey)
        store.synchronize()
    }

    /// The person erased her iCloud copy: nothing is waiting to come back.
    static func clearCloudMarker() {
        let store = NSUbiquitousKeyValueStore.default
        store.removeObject(forKey: cloudKey)
        store.synchronize()
    }

    /// This install already answered "Welcome back" (or is already set up),
    /// so it is never offered again here.
    static var choiceMade: Bool {
        get { UserDefaults.standard.bool(forKey: choiceKey) }
        set { UserDefaults.standard.set(newValue, forKey: choiceKey) }
    }
}

@MainActor
@Observable
final class ReturningUserDetector {
    enum Answer: Equatable { case unknown, returning, new }

    private(set) var answer: Answer = .unknown

    @ObservationIgnored private var started = false
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var timeouts: [Task<Void, Never>] = []
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var ownFileName = ""

    func start() {
        guard !started else { return }
        started = true
        if ReturningUser.choiceMade { settle(.new); return }
        if ReturningUser.hasCloudMarker { settle(.returning); return }

        // The key-value store's first download after an install arrives as
        // a change notification.
        tokens.append(NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                if ReturningUser.hasCloudMarker { self?.settle(.returning) }
            }
        })

        Task { @MainActor [weak self] in
            let store = RafeICloudDriveStore.shared
            guard await store.isAvailable else {
                // No iCloud Drive: nothing to restore from files. The
                // key-value marker can still turn this into "returning".
                self?.settleIfUnknown(.new)
                return
            }
            if await store.hasRemoteSyncFiles() {
                self?.settle(.returning)
                return
            }
            let deviceID = await store.myDeviceID()
            self?.startQuery(ownFileName: "\(deviceID).json")
        }
    }

    /// Waits until the answer is known or `timeout` passes, whichever is
    /// first. True only for a returning user.
    func waitForAnswer(timeout: Duration) async -> Bool {
        if answer == .unknown {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                waiters.append(continuation)
                timeouts.append(Task { @MainActor [weak self] in
                    try? await Task.sleep(for: timeout)
                    guard !Task.isCancelled else { return }
                    self?.resumeWaiters()
                })
            }
        }
        return answer == .returning
    }

    func stop() {
        query?.stop()
        query = nil
        for token in tokens { NotificationCenter.default.removeObserver(token) }
        tokens.removeAll()
        resumeWaiters()
    }

    // MARK: - Private

    /// On a fresh install the folder listing can be empty until iCloud has
    /// fetched the container's file list; the metadata query reports the
    /// old files the moment they are known.
    private func startQuery(ownFileName: String) {
        guard query == nil, answer != .returning else { return }
        self.ownFileName = ownFileName
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE %@", NSMetadataItemFSNameKey, "*.json")
        self.query = query
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            tokens.append(NotificationCenter.default.addObserver(
                forName: name,
                object: query,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in self?.inspectQuery() }
            })
        }
        _ = query.start()
    }

    private func inspectQuery() {
        guard let query else { return }
        query.disableUpdates()
        let found = query.results.contains { result in
            guard let item = result as? NSMetadataItem,
                  let name = item.value(forAttribute: NSMetadataItemFSNameKey) as? String,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String else { return false }
            let folder = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
            return RafeICloudDriveStore.isSyncFolder(folder) && name != ownFileName
        }
        query.enableUpdates()
        if found { settle(.returning) }
    }

    private func settle(_ value: Answer) {
        if answer != value { answer = value }
        if value == .returning {
            query?.stop()
            query = nil
            for token in tokens { NotificationCenter.default.removeObserver(token) }
            tokens.removeAll()
        }
        resumeWaiters()
    }

    private func settleIfUnknown(_ value: Answer) {
        if answer == .unknown { settle(value) }
    }

    private func resumeWaiters() {
        let pending = waiters
        waiters.removeAll()
        for task in timeouts { task.cancel() }
        timeouts.removeAll()
        for waiter in pending { waiter.resume() }
    }
}

/// "Continue with previous settings": one sync pass where iCloud wins.
@MainActor
enum RafeRestoreFlow {
    enum Outcome { case restored, notYet, iCloudOff }

    static func run(container: ModelContainer, data: RafeOnboardingData) async -> Outcome {
        guard await RafeICloudDriveStore.shared.isAvailable else { return .iCloudOff }
        SyncPref.enabled = true
        let engine = RafeCloudSyncEngine.shared
        engine.start(container: container, settingsData: data)
        // readAllFiles already bounds its own download wait (10 s).
        await engine.restoreFromCloud()

        let context = ModelContext(container)
        let profiles = (try? context.fetch(FetchDescriptor<WomanProfile>())) ?? []
        guard profiles.contains(where: \.isOnboardingComplete) else { return .notYet }
        ReturningUser.choiceMade = true
        return .restored
    }
}
