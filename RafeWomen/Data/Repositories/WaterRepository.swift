//
//  WaterRepository.swift
//  RafeWomen
//
//  Persistence for hydration entries: quick adds, undo of the latest
//  entry, and a full wipe used by "Delete all local data".
//

import Foundation
import SwiftData

struct WaterRepository {

    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    // MARK: - Queries

    /// All water logs for one calendar day, newest first.
    func logs(on date: Date) throws -> [WaterLog] {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: date)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? date
        let descriptor = FetchDescriptor<WaterLog>(
            predicate: #Predicate { log in
                log.loggedAt >= dayStart && log.loggedAt < dayEnd
            },
            sortBy: [SortDescriptor(\.loggedAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    /// Total millilitres logged for one calendar day.
    func totalMilliliters(on date: Date) -> Double {
        guard let logs = try? logs(on: date) else { return 0 }
        return logs.reduce(0) { total, log in
            let amount = log.amountMilliliters
            guard amount.isFinite, amount > 0 else { return total }
            let next = total + amount
            return next.isFinite ? next : total
        }
    }

    // MARK: - Mutations

    @discardableResult
    func add(_ milliliters: Double, on date: Date = .now) throws -> WaterLog {
        let log = WaterLog(amountMilliliters: milliliters, loggedAt: date)
        modelContext.insert(log)
        try modelContext.save()
        return log
    }

    /// Removes the entry created by the latest add when undo is requested.
    @discardableResult
    func delete(id: UUID, on date: Date = .now) throws -> Bool {
        guard let entry = try logs(on: date).first(where: { $0.id == id }) else { return false }
        modelContext.delete(entry)
        try modelContext.save()
        return true
    }

    /// Removes the most recent entry of the given day for existing callers.
    func deleteLatest(on date: Date = .now) throws {
        guard let latest = try logs(on: date).first else { return }
        modelContext.delete(latest)
        try modelContext.save()
    }

    /// Removes every water log on this device.
    func deleteAllWaterLogs() throws {
        try modelContext.delete(model: WaterLog.self)
        try modelContext.save()
    }
}
