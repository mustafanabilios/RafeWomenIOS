//
//  DailyTargetRepository.swift
//  RafeWomen
//
//  Repository layer around SwiftData for daily targets. Each calendar
//  day keeps at most one target; recalculating a day overwrites that
//  day's record while past days keep the version that produced them.
//

import Foundation
import SwiftData

struct DailyTargetRepository {

    let modelContext: ModelContext

    // MARK: - Fetch

    /// The stored target for the given calendar day, if any.
    func target(on date: Date, calendar: Calendar = .current) throws -> DailyTarget? {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
            return nil
        }
        let descriptor = FetchDescriptor<DailyTargetRecord>(
            predicate: #Predicate<DailyTargetRecord> { record in
                record.date >= start && record.date < end
            }
        )
        return try modelContext.fetch(descriptor).first?.asTarget
    }

    /// The most recent stored target.
    func latestTarget() throws -> DailyTarget? {
        var descriptor = FetchDescriptor<DailyTargetRecord>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.asTarget
    }

    // MARK: - Save

    /// Stores a target for its day, replacing any existing record for
    /// the same day.
    func save(_ target: DailyTarget, calendar: Calendar = .current) throws {
        let signpost = RafePerf.begin("DailyTarget.save")
        defer { RafePerf.end("DailyTarget.save", signpost) }
        let start = calendar.startOfDay(for: target.date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        let descriptor = FetchDescriptor<DailyTargetRecord>(
            predicate: #Predicate<DailyTargetRecord> { record in
                record.date >= start && record.date < end
            }
        )
        if let existing = try modelContext.fetch(descriptor).first {
            let valuesChanged = existing.estimatedCalories != target.estimatedCalories
                || existing.minimumCalories != target.minimumCalories
                || existing.proteinTargetGrams != target.proteinTargetGrams
                || existing.carbohydrateTargetGrams != target.carbohydrateTargetGrams
                || existing.fatTargetGrams != target.fatTargetGrams
                || existing.activeLifeStage != target.activeLifeStage
                || existing.explanation != target.explanation
                || existing.isEducationalEstimate != target.isEducationalEstimate
                || existing.calculationVersion != target.calculationVersion
            guard valuesChanged else { return }
            existing.apply(target)
        } else {
            modelContext.insert(DailyTargetRecord(target: target))
        }
        try modelContext.save()
    }

    // MARK: - Delete

    func delete(_ target: DailyTarget) throws {
        let start = Calendar.current.startOfDay(for: target.date)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return }
        let descriptor = FetchDescriptor<DailyTargetRecord>(
            predicate: #Predicate<DailyTargetRecord> { record in
                record.date >= start && record.date < end
            }
        )
        for record in try modelContext.fetch(descriptor) {
            modelContext.delete(record)
        }
        try modelContext.save()
    }

    func deleteAllTargets() throws {
        try modelContext.delete(model: DailyTargetRecord.self)
        try modelContext.save()
    }
}
