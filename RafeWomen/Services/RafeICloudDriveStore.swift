import Foundation
import OSLog

struct DriveSyncEntry: Codable, Sendable, Equatable {
    var kind: String
    var id: String
    var payload: Data?
    var modifiedAt: Date
    var deleted: Bool

    var key: String { "\(kind)|\(id)" }
}

struct DriveSyncFile: Codable, Sendable {
    var version: Int = 1
    var deviceID: String
    var updatedAt: Date
    var entries: [String: DriveSyncEntry]
}

enum DriveStoreError: LocalizedError, Sendable {
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "iCloud Drive is unavailable. Sign in to iCloud and enable iCloud Drive."
        }
    }
}

/// File-backed sync storage for this device's private iCloud Drive container.
/// File coordination and all filesystem access run on one private serial queue.
final class RafeICloudDriveStore: @unchecked Sendable {
    static let shared = RafeICloudDriveStore()

    private static let containerIdentifier = "iCloud.com.mustafanabil.rafe"
    private static let deviceIDDefaultsKey = "rafe.driveSync.deviceID.v1"
    private static let logger = Logger(subsystem: "com.mustafanabil.rafe", category: "iCloudDriveStore")

    private let ioQueue = DispatchQueue(label: "com.mustafanabil.rafe.icloud-drive-store", qos: .utility)
    private var cachedContainerURL: URL?

    // Monitoring state is confined to the main thread because NSMetadataQuery
    // requires a run loop there.
    private var metadataQuery: NSMetadataQuery?
    private var metadataObserverTokens: [NSObjectProtocol] = []
    private var identityObserverToken: NSObjectProtocol?
    private var changeHandler: (@Sendable () -> Void)?
    private var metadataDebounce: DispatchWorkItem?
    private var metadataSnapshot: [String: String] = [:]
    private var monitoredDirectoryPath: String?
    private var monitoredDeviceID: String?
    private var monitoringGeneration: UInt64 = 0

    private struct SyncFileCandidate {
        var fileURL: URL
        var placeholderURL: URL?
    }

    private init() {}

    func containerURL() async -> URL? {
        await withCheckedContinuation { continuation in
            ioQueue.async { [self] in
                continuation.resume(returning: containerURLOnQueue())
            }
        }
    }

    var isAvailable: Bool {
        get async { await containerURL() != nil }
    }

    /// The stable identifier used for this device's sync filename and JSON record.
    func myDeviceID() async -> String {
        await withCheckedContinuation { continuation in
            ioQueue.async { [self] in
                continuation.resume(returning: deviceIDOnQueue())
            }
        }
    }

    func readAllFiles() async throws -> [DriveSyncFile] {
        try await withCheckedThrowingContinuation { continuation in
            ioQueue.async { [self] in
                do {
                    // "Sync" plus any "Sync 2"-style twin iCloud can create when a
                    // fresh install makes the folder before the old one arrives.
                    var candidates: [SyncFileCandidate] = []
                    for directory in try syncDirectoriesOnQueue() {
                        candidates += try fileCandidates(in: directory)
                    }
                    requestDownloadsAndWait(for: candidates)

                    let decoder = JSONDecoder()
                    decoder.dateDecodingStrategy = .secondsSince1970
                    var files: [DriveSyncFile] = []
                    for candidate in candidates where isCurrent(candidate) {
                        do {
                            files.append(try coordinatedRead(candidate.fileURL, using: decoder))
                        } catch {
                            Self.logger.error(
                                "Skipping unreadable iCloud sync file \(candidate.fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)"
                            )
                        }
                    }
                    continuation.resume(returning: files)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func writeMyFile(_ file: DriveSyncFile) async throws {
        try await withCheckedThrowingContinuation { continuation in
            ioQueue.async { [self] in
                do {
                    let directory = try syncDirectoryOnQueue()
                    let localDeviceID = deviceIDOnQueue()
                    var localFile = file
                    localFile.deviceID = localDeviceID

                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.sortedKeys]
                    encoder.dateEncodingStrategy = .secondsSince1970
                    let data = try encoder.encode(localFile)
                    let destination = directory.appendingPathComponent("\(localDeviceID).json", isDirectory: false)
                    try coordinatedWrite(data, to: destination)
                    continuation.resume(returning: ())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func deleteMyFile() async throws {
        try await withCheckedThrowingContinuation { continuation in
            ioQueue.async { [self] in
                do {
                    let directory = try syncDirectoryOnQueue()
                    let deviceID = deviceIDOnQueue()
                    let destination = directory.appendingPathComponent("\(deviceID).json", isDirectory: false)
                    let placeholder = directory.appendingPathComponent(".\(deviceID).json.icloud", isDirectory: false)
                    for url in [destination, placeholder] where FileManager.default.fileExists(atPath: url.path) {
                        try coordinatedDelete(at: url)
                    }
                    continuation.resume(returning: ())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func deleteAllFiles() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ioQueue.async { [self] in
                do {
                    try deleteAllFilesOnQueue()
                    continuation.resume(returning: ())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func deleteAllFilesOnQueue() throws {
        var firstError: Error?
        for directory in try syncDirectoriesOnQueue() {
            let urls = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            )
            for url in urls {
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
                if values?.isDirectory == true { continue }
                do {
                    try coordinatedDelete(at: url)
                } catch {
                    if firstError == nil { firstError = error }
                }
            }
        }
        if let firstError { throw firstError }
    }

    /// True when another install (this phone before a reinstall, or another
    /// device) already left a sync file in iCloud. Reads the folder listing
    /// only; nothing is downloaded or written.
    func hasRemoteSyncFiles() async -> Bool {
        await withCheckedContinuation { continuation in
            ioQueue.async { [self] in
                let ownName = "\(deviceIDOnQueue()).json"
                guard let directories = try? syncDirectoriesOnQueue() else {
                    continuation.resume(returning: false)
                    return
                }
                var found = false
                for directory in directories where !found {
                    let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
                    found = names.contains { name in
                        let logical = name.hasPrefix(".") && name.hasSuffix(".icloud")
                            ? String(name.dropFirst().dropLast(".icloud".count))
                            : name
                        return logical.hasSuffix(".json") && logical != ownName
                    }
                }
                continuation.resume(returning: found)
            }
        }
    }

    /// "Sync", or a "Sync 2"-style twin of it.
    static func isSyncFolder(_ name: String) -> Bool {
        name == "Sync" || name.hasPrefix("Sync ")
    }

    func startMonitoring(onChange: @escaping @Sendable () -> Void) {
        if Thread.isMainThread {
            startMonitoringOnMain(onChange: onChange)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.startMonitoringOnMain(onChange: onChange)
            }
        }
    }

    func stopMonitoring() {
        if Thread.isMainThread {
            stopMonitoringOnMain()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.stopMonitoringOnMain()
            }
        }
    }

    private func containerURLOnQueue() -> URL? {
        guard FileManager.default.ubiquityIdentityToken != nil else {
            cachedContainerURL = nil
            return nil
        }
        if let cachedContainerURL { return cachedContainerURL }
        guard let container = FileManager.default.url(forUbiquityContainerIdentifier: Self.containerIdentifier) else {
            cachedContainerURL = nil
            return nil
        }

        let syncDirectory = container.appendingPathComponent("Sync", isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: syncDirectory,
                withIntermediateDirectories: true,
                attributes: nil
            )
            cachedContainerURL = container
            return container
        } catch {
            Self.logger.error("Could not create the iCloud sync directory: \(error.localizedDescription, privacy: .public)")
            cachedContainerURL = nil
            return nil
        }
    }

    private func syncDirectoryOnQueue() throws -> URL {
        guard let container = containerURLOnQueue() else { throw DriveStoreError.unavailable }
        return container.appendingPathComponent("Sync", isDirectory: true)
    }

    /// The canonical "Sync" folder first, then any "Sync 2"-style twins.
    /// Writes always go to "Sync"; reads and deletes cover all of them.
    private func syncDirectoriesOnQueue() throws -> [URL] {
        let primary = try syncDirectoryOnQueue()
        let container = primary.deletingLastPathComponent()
        let siblings = (try? FileManager.default.contentsOfDirectory(
            at: container,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        )) ?? []
        let twins = siblings.filter { url in
            url.lastPathComponent.hasPrefix("Sync ")
                && (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        }
        return [primary] + twins.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func deviceIDOnQueue() -> String {
        if let stored = UserDefaults.standard.string(forKey: Self.deviceIDDefaultsKey),
           UUID(uuidString: stored) != nil {
            return stored
        }
        let identifier = UUID().uuidString.lowercased()
        UserDefaults.standard.set(identifier, forKey: Self.deviceIDDefaultsKey)
        return identifier
    }

    private func fileCandidates(in directory: URL) throws -> [SyncFileCandidate] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .ubiquitousItemDownloadingStatusKey],
            options: []
        )
        var candidates: [String: SyncFileCandidate] = [:]
        for url in urls {
            let name = url.lastPathComponent
            if name.hasSuffix(".json") {
                candidates[name] = SyncFileCandidate(fileURL: url, placeholderURL: nil)
            } else if name.hasPrefix("."), name.hasSuffix(".json.icloud") {
                let logicalName = String(name.dropFirst().dropLast(".icloud".count))
                guard logicalName.hasSuffix(".json"), candidates[logicalName] == nil else { continue }
                let fileURL = directory.appendingPathComponent(logicalName, isDirectory: false)
                candidates[logicalName] = SyncFileCandidate(fileURL: fileURL, placeholderURL: url)
            }
        }
        return candidates.values.sorted { $0.fileURL.lastPathComponent < $1.fileURL.lastPathComponent }
    }

    private func requestDownloadsAndWait(for candidates: [SyncFileCandidate]) {
        for candidate in candidates where !isCurrent(candidate) {
            do {
                try FileManager.default.startDownloadingUbiquitousItem(at: candidate.fileURL)
            } catch {
                if let placeholderURL = candidate.placeholderURL {
                    do {
                        try FileManager.default.startDownloadingUbiquitousItem(at: placeholderURL)
                    } catch {
                        Self.logger.error("Could not request iCloud download for \(candidate.fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    }
                } else {
                    Self.logger.error("Could not request iCloud download for \(candidate.fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && candidates.contains(where: { !isCurrent($0) }) {
            Thread.sleep(forTimeInterval: 0.25)
        }
    }

    private func isCurrent(_ candidate: SyncFileCandidate) -> Bool {
        guard FileManager.default.fileExists(atPath: candidate.fileURL.path),
              let values = try? candidate.fileURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]) else {
            return false
        }
        return values.ubiquitousItemDownloadingStatus == .current
    }

    private func coordinatedRead(_ url: URL, using decoder: JSONDecoder) throws -> DriveSyncFile {
        var coordinationError: NSError?
        var readError: Error?
        var decodedFile: DriveSyncFile?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            do {
                let data = try Data(contentsOf: coordinatedURL)
                decodedFile = try decoder.decode(DriveSyncFile.self, from: data)
            } catch {
                readError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let readError { throw readError }
        guard let decodedFile else { throw DriveStoreError.unavailable }
        return decodedFile
    }

    private func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { coordinatedURL in
            do {
                try data.write(to: coordinatedURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }
    }

    private func coordinatedDelete(at url: URL) throws {
        var coordinationError: NSError?
        var deletionError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { coordinatedURL in
            do {
                guard FileManager.default.fileExists(atPath: coordinatedURL.path) else { return }
                try FileManager.default.removeItem(at: coordinatedURL)
            } catch {
                deletionError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let deletionError { throw deletionError }
    }

    private func startMonitoringOnMain(onChange: @escaping @Sendable () -> Void) {
        monitoringGeneration &+= 1
        let generation = monitoringGeneration
        stopMetadataQueryOnMain()
        changeHandler = onChange
        installIdentityObserverOnMain()

        Task { [weak self] in
            guard let self,
                  let container = await self.containerURL() else { return }
            let deviceID = await self.myDeviceID()
            let syncDirectory = container.appendingPathComponent("Sync", isDirectory: true)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.monitoringGeneration == generation,
                      self.changeHandler != nil else { return }
                self.beginMetadataQueryOnMain(in: syncDirectory, deviceID: deviceID)
            }
        }
    }

    private func installIdentityObserverOnMain() {
        guard identityObserverToken == nil else { return }
        identityObserverToken = NotificationCenter.default.addObserver(
            forName: .NSUbiquityIdentityDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.identityDidChangeOnMain()
        }
    }

    private func identityDidChangeOnMain() {
        let handler = changeHandler
        monitoringGeneration &+= 1
        stopMetadataQueryOnMain()
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.cachedContainerURL = nil
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                handler?()
                if let handler { self.startMonitoringOnMain(onChange: handler) }
            }
        }
    }

    private func beginMetadataQueryOnMain(in directory: URL, deviceID: String) {
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        // Every "*.json" in this app's container; `metadataSnapshot` keeps
        // only the files inside "Sync" or a "Sync 2"-style twin.
        query.predicate = NSPredicate(
            format: "%K LIKE %@",
            NSMetadataItemFSNameKey,
            "*.json"
        )
        monitoredDirectoryPath = directory.path
        monitoredDeviceID = deviceID
        metadataQuery = query

        let center = NotificationCenter.default
        metadataObserverTokens.append(center.addObserver(
            forName: .NSMetadataQueryDidFinishGathering,
            object: query,
            queue: .main
        ) { [weak self] notification in
            self?.metadataQueryDidFinishGathering(notification)
        })
        metadataObserverTokens.append(center.addObserver(
            forName: .NSMetadataQueryDidUpdate,
            object: query,
            queue: .main
        ) { [weak self] notification in
            self?.metadataQueryDidUpdate(notification)
        })
        _ = query.start()
    }

    private func metadataQueryDidFinishGathering(_ notification: Notification) {
        guard let query = notification.object as? NSMetadataQuery,
              query === metadataQuery,
              let directoryPath = monitoredDirectoryPath,
              let deviceID = monitoredDeviceID else { return }
        query.disableUpdates()
        let snapshot = metadataSnapshot(from: query, directoryPath: directoryPath)
        query.enableUpdates()
        metadataSnapshot = snapshot
        let ownName = "\(deviceID).json"
        if snapshot.keys.contains(where: { $0 != ownName }) {
            debounceChangeOnMain()
        }
    }

    private func metadataQueryDidUpdate(_ notification: Notification) {
        guard let query = notification.object as? NSMetadataQuery,
              query === metadataQuery,
              let directoryPath = monitoredDirectoryPath,
              let deviceID = monitoredDeviceID else { return }
        query.disableUpdates()
        let snapshot = metadataSnapshot(from: query, directoryPath: directoryPath)
        query.enableUpdates()
        let ownName = "\(deviceID).json"
        let changedRemoteFile = snapshot.contains { name, value in
            name != ownName && metadataSnapshot[name] != value
        }
        let removedRemoteFile = metadataSnapshot.keys.contains { name in
            name != ownName && snapshot[name] == nil
        }
        metadataSnapshot = snapshot
        if changedRemoteFile || removedRemoteFile {
            debounceChangeOnMain()
        }
    }

    private func metadataSnapshot(from query: NSMetadataQuery, directoryPath: String) -> [String: String] {
        var snapshot: [String: String] = [:]
        for result in query.results {
            guard let item = result as? NSMetadataItem,
                  let name = item.value(forAttribute: NSMetadataItemFSNameKey) as? String,
                  name.hasSuffix(".json"),
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String else { continue }
            let folder = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
            guard Self.isSyncFolder(folder) else { continue }
            let changeDate = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
            let size = item.value(forAttribute: NSMetadataItemFSSizeKey) as? NSNumber
            // The download status is part of the value: a file that finishes
            // downloading after a sync skipped it triggers one more sync.
            let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String ?? ""
            let key = folder == "Sync" ? name : "\(folder)/\(name)"
            snapshot[key] = "\(changeDate?.timeIntervalSince1970 ?? -1)|\(size?.int64Value ?? -1)|\(status)"
        }
        return snapshot
    }

    private func debounceChangeOnMain() {
        metadataDebounce?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.metadataDebounce = nil
            self.changeHandler?()
        }
        metadataDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func stopMetadataQueryOnMain() {
        metadataDebounce?.cancel()
        metadataDebounce = nil
        if let metadataQuery { metadataQuery.stop() }
        metadataQuery = nil
        for token in metadataObserverTokens {
            NotificationCenter.default.removeObserver(token)
        }
        metadataObserverTokens.removeAll()
        metadataSnapshot.removeAll()
        monitoredDirectoryPath = nil
        monitoredDeviceID = nil
    }

    private func stopMonitoringOnMain() {
        monitoringGeneration &+= 1
        stopMetadataQueryOnMain()
        if let identityObserverToken {
            NotificationCenter.default.removeObserver(identityObserverToken)
            self.identityObserverToken = nil
        }
        changeHandler = nil
    }
}
