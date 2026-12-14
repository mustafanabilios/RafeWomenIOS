//
//  CycleStudioModel.swift
//  RafeWomen
//
//  State and actions for the cycle mini app (the Home cycle card and the
//  full-screen "My cycle"). Period dates stay in PeriodLog; flow and
//  symptoms are per-day DailyFlags, so both sync like the rest of Rafe.
//

import Foundation
import Observation
import UserNotifications

@Observable
final class CycleStudioModel {

    enum StartOutcome: Equatable {
        case saved
        /// Another start is within a few days; ask before saving.
        case nearExisting(Date)
    }

    struct Undo {
        let message: String
        let revert: () -> Void
    }

    static let flowKinds: [DailyFlagKind] = [.flowSpotting, .flowLight, .flowMedium, .flowHeavy]
    static let symptomKinds: [DailyFlagKind] = [
        .cramps, .headache, .bloating, .cravings, .tired, .moodLow, .moodHappy, .acne, .tenderBreasts
    ]

    private let repository: LifeStageRepository
    private let calendar: Calendar
    private(set) var now: Date
    private(set) var logs: [PeriodLogRecord] = []
    private(set) var settings = CycleSettingsRecord()
    private(set) var forecast: CycleForecast
    var undo: Undo?
    /// Bumped on every save, for haptics.
    var saveCounter = 0

    init(repository: LifeStageRepository, now: Date = .now, calendar: Calendar = .current) {
        self.repository = repository
        self.calendar = calendar
        self.now = now
        let logs = repository.periodLogs()
        let settings = repository.cycleSettings()
        self.forecast = CycleForecast.make(now: now, calendar: calendar, logs: logs, settings: settings)
        self.logs = logs
        self.settings = settings
    }

    func refresh(now newNow: Date? = nil) {
        if let newNow { now = newNow }
        dayFlags = [:]
        logs = repository.periodLogs()
        settings = repository.cycleSettings()
        forecast = CycleForecast.make(now: now, calendar: calendar, logs: logs, settings: settings)
    }

    private func didChange() {
        refresh()
        saveCounter += 1
        NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
        CycleFertileReminder.reschedule(forecast: forecast)
    }

    private func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    private func days(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(from), to: startOfDay(to)).day ?? 0
    }

    // MARK: Period start and end

    func startPeriod(on day: Date) -> StartOutcome {
        let start = startOfDay(day)
        if let near = logs.map({ startOfDay($0.startDate) }).first(where: {
            $0 != start && abs(days($0, start)) < LifeStageClinicalConfig.Cycle.minDaysBetweenPeriodStarts
        }) {
            return .nearExisting(near)
        }
        commitStart(start)
        return .saved
    }

    /// Saves the start even though another one is close by.
    func startAnyway(on day: Date) {
        commitStart(startOfDay(day))
    }

    /// Moves the nearby start to this day.
    func replaceStart(_ old: Date, with day: Date) {
        if let log = logs.first(where: { startOfDay($0.startDate) == startOfDay(old) }) {
            repository.deletePeriodLog(id: log.id)
        }
        commitStart(startOfDay(day))
    }

    private func commitStart(_ start: Date) {
        // A previous period that was never ended closes before the new one.
        if let open = logs.last(where: { $0.endDate == nil && startOfDay($0.startDate) < start }) {
            let openStart = startOfDay(open.startDate)
            let typicalEnd = calendar.date(byAdding: .day, value: settings.typicalPeriodLength - 1, to: openStart) ?? openStart
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: start) ?? start
            repository.setPeriodEndDate(for: openStart, endDate: max(openStart, min(typicalEnd, dayBefore)))
        }
        repository.logPeriodStart(on: start, source: "user")
        let label = shortDate(start)
        undo = Undo(message: "Period start saved · \(label)") { [weak self] in
            guard let self else { return }
            if let log = self.repository.periodLogs().first(where: { self.startOfDay($0.startDate) == start }) {
                self.repository.deletePeriodLog(id: log.id)
            }
            self.undo = nil
            self.didChange()
        }
        didChange()
    }

    func endPeriod(on day: Date) {
        guard let start = forecast.runningPeriodStart ?? forecast.lastStart else { return }
        let end = max(startOfDay(day), start)
        let previous = logs.first(where: { startOfDay($0.startDate) == start })?.endDate
        repository.setPeriodEndDate(for: start, endDate: end)
        undo = Undo(message: "Period end saved · \(shortDate(end))") { [weak self] in
            guard let self else { return }
            self.repository.setPeriodEndDate(for: start, endDate: previous)
            self.undo = nil
            self.didChange()
        }
        didChange()
    }

    /// Saves edited dates for a period, or adds one when `originalStart` is nil.
    func updatePeriod(originalStart: Date?, start: Date, end: Date?) -> StartOutcome {
        let newStart = startOfDay(start)
        let original = originalStart.map { startOfDay($0) }
        if let near = logs.map({ startOfDay($0.startDate) }).first(where: {
            $0 != original && $0 != newStart
                && abs(days($0, newStart)) < LifeStageClinicalConfig.Cycle.minDaysBetweenPeriodStarts
        }) {
            return .nearExisting(near)
        }
        let before = logs.first { original != nil && startOfDay($0.startDate) == original }
        if let before, original != newStart {
            repository.deletePeriodLog(id: before.id)
            repository.logPeriodStart(on: newStart, source: "user")
        } else if original == nil {
            repository.logPeriodStart(on: newStart, source: "user")
        }
        repository.setPeriodEndDate(for: newStart, endDate: end.map { max(startOfDay($0), newStart) })

        let oldStart = before.map { startOfDay($0.startDate) }
        let oldEnd = before?.endDate
        undo = Undo(message: "Period dates saved") { [weak self] in
            guard let self else { return }
            if let log = self.repository.periodLogs().first(where: { self.startOfDay($0.startDate) == newStart }) {
                self.repository.deletePeriodLog(id: log.id)
            }
            if let oldStart {
                self.repository.logPeriodStart(on: oldStart, source: "user")
                self.repository.setPeriodEndDate(for: oldStart, endDate: oldEnd)
            }
            self.undo = nil
            self.didChange()
        }
        didChange()
        return .saved
    }

    func deletePeriod(_ log: PeriodLogRecord) {
        repository.deletePeriodLog(id: log.id)
        didChange()
    }

    // MARK: Settings

    func setCycleLength(_ value: Int) {
        var updated = settings
        updated.typicalCycleLength = min(max(value, 21), 45)
        repository.saveCycleSettings(updated)
        didChange()
    }

    func setPeriodLength(_ value: Int) {
        var updated = settings
        updated.typicalPeriodLength = min(max(value, 2), 10)
        repository.saveCycleSettings(updated)
        didChange()
    }

    func setRemindersOn(_ isOn: Bool) {
        var updated = settings
        updated.remindersOn = isOn
        repository.saveCycleSettings(updated)
        didChange()
    }

    // MARK: Flow and symptoms

    /// What is logged for a day, read from the store once per day and then
    /// kept here, so redrawing the day panel never touches the database.
    @ObservationIgnored private var dayFlags: [Date: Set<DailyFlagKind>] = [:]
    /// Bumped when a day's flags change, so the day panel redraws.
    private(set) var dayFlagsVersion = 0

    private func flags(on day: Date) -> Set<DailyFlagKind> {
        let key = startOfDay(day)
        if let cached = dayFlags[key] { return cached }
        let loaded = Set((Self.flowKinds + Self.symptomKinds).filter { repository.dailyFlag($0, on: key) })
        dayFlags[key] = loaded
        return loaded
    }

    func flow(on day: Date) -> DailyFlagKind? {
        let set = flags(on: day)
        return Self.flowKinds.first { set.contains($0) }
    }

    func setFlow(_ kind: DailyFlagKind?, on day: Date) {
        let key = startOfDay(day)
        var set = flags(on: key)
        for flow in Self.flowKinds {
            let isOn = flow == kind
            if set.contains(flow) != isOn {
                repository.setDailyFlag(flow, on: key, isOn: isOn)
                if isOn { set.insert(flow) } else { set.remove(flow) }
            }
        }
        dayFlags[key] = set
        dayFlagsVersion += 1
    }

    func hasSymptom(_ kind: DailyFlagKind, on day: Date) -> Bool {
        flags(on: day).contains(kind)
    }

    func toggleSymptom(_ kind: DailyFlagKind, on day: Date) {
        let key = startOfDay(day)
        var set = flags(on: key)
        let isOn = !set.contains(kind)
        repository.setDailyFlag(kind, on: key, isOn: isOn)
        if isOn { set.insert(kind) } else { set.remove(kind) }
        dayFlags[key] = set
        dayFlagsVersion += 1
    }

    // MARK: Text

    func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}

// MARK: - Day labels

extension DailyFlagKind {
    var cycleTitle: String {
        switch self {
        case .prenatalVitamin: return "Vitamin"
        case .flowSpotting: return "Spotting"
        case .flowLight: return "Light"
        case .flowMedium: return "Medium"
        case .flowHeavy: return "Heavy"
        case .cramps: return "Cramps"
        case .headache: return "Headache"
        case .bloating: return "Bloating"
        case .cravings: return "Cravings"
        case .tired: return "Tired"
        case .moodLow: return "Low mood"
        case .moodHappy: return "Happy"
        case .acne: return "Spots"
        case .tenderBreasts: return "Tender breasts"
        }
    }

    var cycleSymbol: String {
        switch self {
        case .prenatalVitamin: return "pills"
        case .flowSpotting, .flowLight, .flowMedium, .flowHeavy: return "drop.fill"
        case .cramps: return "bolt.heart"
        case .headache: return "brain.head.profile"
        case .bloating: return "circle.dotted"
        case .cravings: return "birthday.cake"
        case .tired: return "moon.zzz"
        case .moodLow: return "cloud.rain"
        case .moodHappy: return "sun.max"
        case .acne: return "circle.grid.2x2"
        case .tenderBreasts: return "heart"
        }
    }

    /// Drops shown for a flow level (1–4).
    var flowDrops: Int {
        switch self {
        case .flowSpotting: return 1
        case .flowLight: return 2
        case .flowMedium: return 3
        case .flowHeavy: return 4
        default: return 0
        }
    }
}

// MARK: - Fertile-days reminder

/// One local reminder on the first estimated fertile day, when she asks for it.
enum CycleFertileReminder {
    static let enabledKey = "rafe.cycle.fertileReminder"
    static let showFertilityKey = "rafe.cycle.showFertility"
    private static let identifier = "rafe.cycle.fertileStart"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static func reschedule(forecast: CycleForecast) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let showsFertility = UserDefaults.standard.object(forKey: showFertilityKey) as? Bool ?? true
        guard isEnabled, showsFertility, let window = forecast.fertileWindow else { return }
        let calendar = forecast.calendar
        guard window.lowerBound > forecast.today else { return }
        var components = calendar.dateComponents([.year, .month, .day], from: window.lowerBound)
        components.hour = 9
        let content = UNMutableNotificationContent()
        content.title = "Your fertile days may start today"
        content.body = "An estimate from your cycle dates, not birth control."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    /// Asks for permission if needed; returns whether reminders can show.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }
}
