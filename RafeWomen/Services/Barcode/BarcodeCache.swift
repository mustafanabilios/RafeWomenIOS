//
//  BarcodeCache.swift
//  RafeWomen
//
//  The pipeline's storage layer, fully isolated from the app's SwiftData
//  container: an in-memory L1 dictionary in front of a JSON file store
//  under Application Support. Positive TTL 30 days with stale-while-
//  revalidate past 7 days; negative ("not found") TTL 24 hours; transient
//  failures are never cached. Every entry records source, fetchedAt and
//  a schema version.
//

import Foundation

struct BarcodeCacheSchema: Codable, Sendable {
    static let version = 1
    var schemaVersion: Int = BarcodeCacheSchema.version
    var entries: [String: BarcodeCacheEntry] = [:]
}

struct BarcodeCacheEntry: Codable, Sendable {
    enum Kind: String, Codable, Sendable {
        case product
        case notFound
    }

    var kind: Kind
    var product: BarcodeProduct?
    var source: BarcodeSourceID?
    var fetchedAt: Date
}

actor BarcodeCache {

    enum Snapshot: Sendable {
        case fresh(BarcodeProduct)
        case stale(BarcodeProduct) // older than 7 days: return, refresh
        case notFound
    }

    static let positiveTTL: TimeInterval = 30 * 24 * 3600
    static let staleAfter: TimeInterval = 7 * 24 * 3600
    static let negativeTTL: TimeInterval = 24 * 3600

    private var l1: [String: BarcodeCacheEntry] = [:]
    private var fileStore: BarcodeCacheSchema
    private let fileURL: URL
    private let clock: () -> Date
    private var hasLoadedStore = false

    init(directory: URL? = nil, clock: @escaping () -> Date = { Date() }) {
        self.clock = clock
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BarcodeCache", isDirectory: true)
        self.fileURL = base.appendingPathComponent("snapshot-v\(BarcodeCacheSchema.version).json")
        self.fileStore = BarcodeCacheSchema()
    }

    private func loadFromDiskIfNeeded() {
        guard !hasLoadedStore else { return }
        hasLoadedStore = true
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: fileURL),
           let schema = try? JSONDecoder().decode(BarcodeCacheSchema.self, from: data),
           schema.schemaVersion == BarcodeCacheSchema.version {
            fileStore = schema
        }
        l1 = fileStore.entries
    }

    // MARK: - Reads

    func snapshot(for gtin: String) -> Snapshot? {
        loadFromDiskIfNeeded()
        guard let entry = l1[gtin] ?? fileStore.entries[gtin] else { return nil }
        let now = clock().timeIntervalSince1970
        let age = now - entry.fetchedAt.timeIntervalSince1970
        switch entry.kind {
        case .notFound:
            return age < Self.negativeTTL ? .notFound : nil
        case .product:
            guard let product = entry.product else { return nil }
            if age < Self.staleAfter { return .fresh(product) }
            if age < Self.positiveTTL { return .stale(product) }
            return nil
        }
    }

    // MARK: - Writes

    /// - Parameter gtin: the code that was asked for. The library answers short
    ///   codes under another spelling, and then the next scan would miss it.
    func store(_ product: BarcodeProduct, for gtin: String? = nil) {
        loadFromDiskIfNeeded()
        let entry = BarcodeCacheEntry(
            kind: .product,
            product: product,
            source: product.source,
            fetchedAt: clock()
        )
        write(entry, for: gtin ?? product.gtin)
    }

    func storeNotFound(for gtin: String) {
        loadFromDiskIfNeeded()
        let entry = BarcodeCacheEntry(kind: .notFound, product: nil, source: nil, fetchedAt: clock())
        write(entry, for: gtin)
    }

    /// Drops one entry — used when the user teaches Rafe a product herself.
    func remove(_ gtin: String) {
        loadFromDiskIfNeeded()
        l1[gtin] = nil
        fileStore.entries[gtin] = nil
        persist()
    }

    /// Clears both layers and the on-disk snapshot.
    func removeAll() {
        hasLoadedStore = true
        l1.removeAll()
        fileStore = BarcodeCacheSchema()
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func write(_ entry: BarcodeCacheEntry, for gtin: String) {
        l1[gtin] = entry
        fileStore.entries[gtin] = entry
        persist()
    }

    /// Best-effort disk write; the cache is disposable by design.
    private func persist() {
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(fileStore) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
