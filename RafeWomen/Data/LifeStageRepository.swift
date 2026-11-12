//
//  LifeStageRepository.swift
//  RafeWomen
//
//  Storage for the life-stage mini-app cards. Views talk to the
//  LifeStageRepository protocol only; the app uses the persistent
//  SwiftData implementation, tests use the in-memory one. Water counts
//  reuse the existing millilitre-based WaterLog, one glass per entry.
//

import Foundation
import SwiftData

// MARK: - Value records

/// Persistence-independent value view of a period log.
struct PeriodLogRecord: Identifiable, Equatable {
    var id: UUID
    var startDate: Date
    var endDate: Date?
}

struct CycleSettingsRecord: Equatable {
    var typicalCycleLength: Int = 28
    var typicalPeriodLength: Int = 5
    var remindersOn: Bool = true
    var healthSyncOn: Bool = false
}

struct PregnancySettingsRecord: Equatable {
    var dueDate: Date?
    var weeklyTipsOn: Bool = true
    var healthSyncOn: Bool = false
}

struct NursingSettingsRecord: Equatable {
    var babyBirthDate: Date?
    var waterGoalGlasses: Int = 8
    var remindersOn: Bool = true
}

// MARK: - Protocol

protocol LifeStageRepository: AnyObject {
    // Period logs
    func periodLogs() -> [PeriodLogRecord]
    /// Logs a period start on the given day; logging the same day twice
    /// is a no-op. Days are normalized to the start of day.
    func logPeriodStart(on day: Date, source: String)
    /// Sets or clears the end date of the period with the given start.
    func setPeriodEndDate(for startDate: Date, endDate: Date?)
    func deletePeriodLog(id: UUID)

    // Settings
    func cycleSettings() -> CycleSettingsRecord
    func saveCycleSettings(_ record: CycleSettingsRecord)
    func pregnancySettings() -> PregnancySettingsRecord
    func savePregnancySettings(_ record: PregnancySettingsRecord)
    func nursingSettings() -> NursingSettingsRecord
    func saveNursingSettings(_ record: NursingSettingsRecord)

    // Daily flags
    func dailyFlag(_ kind: DailyFlagKind, on day: Date) -> Bool
    func setDailyFlag(_ kind: DailyFlagKind, on day: Date, isOn: Bool)

    // Water (glasses backed by the existing WaterLog)
    func glasses(on day: Date) -> Int
    func addGlass(on day: Date)
    func removeGlass(on day: Date)
}

extension LifeStageRepository {
    func logPeriodStart(on day: Date) {
        logPeriodStart(on: day, source: "user")
    }
}

// MARK: - In-memory implementation (tests and previews)

final class InMemoryLifeStageRepository: LifeStageRepository {

    private let calendar: Calendar
    private var logs: [PeriodLogRecord] = []
    private var cycle = CycleSettingsRecord()
    private var pregnancy = PregnancySettingsRecord()
    private var nursing = NursingSettingsRecord()
    private var flags: [Date: [DailyFlagKind: Bool]] = [:]
    private var waterGlasses: [Date: Int] = [:]

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    private func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    func periodLogs() -> [PeriodLogRecord] {
        logs.sorted { $0.startDate < $1.startDate }
    }

    func logPeriodStart(on day: Date, source: String = "user") {
        let start = startOfDay(day)
        guard !logs.contains(where: { startOfDay($0.startDate) == start }) else { return }
        logs.append(PeriodLogRecord(id: UUID(), startDate: start, endDate: nil))
    }

    func setPeriodEndDate(for startDate: Date, endDate: Date?) {
        let start = startOfDay(startDate)
        guard let index = logs.firstIndex(where: { startOfDay($0.startDate) == start }) else { return }
        logs[index].endDate = endDate.map { startOfDay($0) }
    }

    func deletePeriodLog(id: UUID) {
        logs.removeAll { $0.id == id }
    }

    func cycleSettings() -> CycleSettingsRecord {
        cycle
    }

    func saveCycleSettings(_ record: CycleSettingsRecord) {
        cycle = record
    }

    func pregnancySettings() -> PregnancySettingsRecord {
        pregnancy
    }

    func savePregnancySettings(_ record: PregnancySettingsRecord) {
        pregnancy = record
    }

    func nursingSettings() -> NursingSettingsRecord {
        nursing
    }

    func saveNursingSettings(_ record: NursingSettingsRecord) {
        nursing = record
    }

    func dailyFlag(_ kind: DailyFlagKind, on day: Date) -> Bool {
        flags[startOfDay(day), default: [:]][kind] ?? false
    }

    func setDailyFlag(_ kind: DailyFlagKind, on day: Date, isOn: Bool) {
        flags[startOfDay(day), default: [:]][kind] = isOn
    }

    func glasses(on day: Date) -> Int {
        waterGlasses[startOfDay(day)] ?? 0
    }

    func addGlass(on day: Date) {
        let day = startOfDay(day)
        waterGlasses[day] = (waterGlasses[day] ?? 0) + 1
    }

    func removeGlass(on day: Date) {
        let day = startOfDay(day)
        waterGlasses[day] = max((waterGlasses[day] ?? 0) - 1, 0)
    }
}

// MARK: - Persistent implementation (the running app)

final class PersistentLifeStageRepository: LifeStageRepository {

    private let modelContext: ModelContext
    private let calendar: Calendar

    init(modelContext: ModelContext, calendar: Calendar = .current) {
        self.modelContext = modelContext
        self.calendar = calendar
    }

    private func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    private func fetchFirst<T: PersistentModel>(_ type: T.Type) -> T? {
        (try? modelContext.fetch(FetchDescriptor<T>()))?.first
    }

    private func fetchAll<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? modelContext.fetch(FetchDescriptor<T>())) ?? []
    }

    // MARK: Period logs

    func periodLogs() -> [PeriodLogRecord] {
        let models = fetchAll(PeriodLog.self)
        return models
            .map { PeriodLogRecord(id: $0.id, startDate: $0.startDate, endDate: $0.endDate) }
            .sorted { $0.startDate < $1.startDate }
    }

    func logPeriodStart(on day: Date, source: String = "user") {
        let start = startOfDay(day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let alreadyLogged = fetchAll(PeriodLog.self).contains {
            $0.startDate >= start && $0.startDate < dayEnd
        }
        guard !alreadyLogged else { return }
        modelContext.insert(PeriodLog(startDate: start, source: source))
        try? modelContext.save()
    }

    func setPeriodEndDate(for startDate: Date, endDate: Date?) {
        let start = startOfDay(startDate)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        guard let model = fetchAll(PeriodLog.self).first(where: {
            $0.startDate >= start && $0.startDate < dayEnd
        }) else { return }
        model.endDate = endDate.map { startOfDay($0) }
        try? modelContext.save()
    }

    func deletePeriodLog(id: UUID) {
        guard let model = fetchAll(PeriodLog.self).first(where: { $0.id == id }) else { return }
        modelContext.delete(model)
        try? modelContext.save()
    }

    // MARK: Settings

    func cycleSettings() -> CycleSettingsRecord {
        guard let model = fetchFirst(CycleSettings.self) else { return CycleSettingsRecord() }
        return CycleSettingsRecord(
            typicalCycleLength: min(max(model.typicalCycleLength, 21), 45),
            typicalPeriodLength: min(max(model.typicalPeriodLength, 2), 10),
            remindersOn: model.remindersOn,
            healthSyncOn: model.healthSyncOn
        )
    }

    func saveCycleSettings(_ record: CycleSettingsRecord) {
        let model = fetchFirst(CycleSettings.self) ?? {
            let created = CycleSettings()
            modelContext.insert(created)
            return created
        }()
        model.typicalCycleLength = min(max(record.typicalCycleLength, 21), 45)
        model.typicalPeriodLength = min(max(record.typicalPeriodLength, 2), 10)
        model.remindersOn = record.remindersOn
        model.healthSyncOn = record.healthSyncOn
        try? modelContext.save()
    }

    func pregnancySettings() -> PregnancySettingsRecord {
        guard let model = fetchFirst(PregnancySettings.self) else { return PregnancySettingsRecord() }
        return PregnancySettingsRecord(
            dueDate: model.dueDate,
            weeklyTipsOn: model.weeklyTipsOn,
            healthSyncOn: model.healthSyncOn
        )
    }

    func savePregnancySettings(_ record: PregnancySettingsRecord) {
        let model = fetchFirst(PregnancySettings.self) ?? {
            let created = PregnancySettings()
            modelContext.insert(created)
            return created
        }()
        model.dueDate = record.dueDate
        model.weeklyTipsOn = record.weeklyTipsOn
        model.healthSyncOn = record.healthSyncOn
        try? modelContext.save()
    }

    func nursingSettings() -> NursingSettingsRecord {
        guard let model = fetchFirst(NursingSettings.self) else { return NursingSettingsRecord() }
        return NursingSettingsRecord(
            babyBirthDate: model.babyBirthDate,
            waterGoalGlasses: min(max(model.waterGoalGlasses, 4), 16),
            remindersOn: model.remindersOn
        )
    }

    func saveNursingSettings(_ record: NursingSettingsRecord) {
        let model = fetchFirst(NursingSettings.self) ?? {
            let created = NursingSettings()
            modelContext.insert(created)
            return created
        }()
        model.babyBirthDate = record.babyBirthDate
        model.waterGoalGlasses = min(max(record.waterGoalGlasses, 4), 16)
        model.remindersOn = record.remindersOn
        try? modelContext.save()
    }

    // MARK: Daily flags

    func dailyFlag(_ kind: DailyFlagKind, on day: Date) -> Bool {
        let start = startOfDay(day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let raw = kind.rawValue
        return fetchAll(DailyFlag.self).first(where: {
            $0.day >= start && $0.day < dayEnd && $0.kindRaw == raw
        })?.isOn ?? false
    }

    func setDailyFlag(_ kind: DailyFlagKind, on day: Date, isOn: Bool) {
        let start = startOfDay(day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let raw = kind.rawValue
        if let model = fetchAll(DailyFlag.self).first(where: {
            $0.day >= start && $0.day < dayEnd && $0.kindRaw == raw
        }) {
            model.isOn = isOn
        } else {
            modelContext.insert(DailyFlag(day: start, kind: kind, isOn: isOn))
        }
        try? modelContext.save()
    }

    // MARK: Water (glasses on top of the existing WaterLog)

    func glasses(on day: Date) -> Int {
        let total = WaterRepository(modelContext: modelContext).totalMilliliters(on: day)
        let glass = LifeStageClinicalConfig.Nursing.waterGlassMilliliters
        return Int((total / glass).rounded(.down))
    }

    func addGlass(on day: Date) {
        let glass = LifeStageClinicalConfig.Nursing.waterGlassMilliliters
        try? WaterRepository(modelContext: modelContext).add(glass, on: day)
    }

    func removeGlass(on day: Date) {
        try? WaterRepository(modelContext: modelContext).deleteLatest(on: day)
    }
}
