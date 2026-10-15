//
//  CycleCardViewModel.swift
//  RafeWomen
//
//  State for the cycle mini-app card. All numbers come from
//  CycleEngine; all user-facing copy comes from LifeStageClinicalConfig
//  (or is plain UI glue here). The repository and "now" are injected so
//  tests drive the whole card without persistence or real time.
//

import Foundation
import Observation

@Observable
final class CycleCardViewModel: @unchecked Sendable {

    // MARK: - Panel and flow state

    enum LogChoice: Equatable, CaseIterable {
        case today
        case yesterday
        case twoDaysAgo
        case other
    }

    struct NearDateConflict: Equatable {
        /// The existing start the chosen date is very close to.
        let existingStart: Date
        /// The day the user asked to log.
        let chosenDate: Date
    }

    enum SaveOutcome: Equatable {
        case saved
        case needsConfirmation(existingStart: Date)
        case invalidFutureDate
    }

    let repository: LifeStageRepository
    let calendar: Calendar

    private(set) var now: Date
    private(set) var snapshot: CycleSnapshot
    private(set) var cycleSettings: CycleSettingsRecord

    // Logging panel
    var isLogging = false
    var selectedChoice: LogChoice = .today
    var otherDate: Date = Date.now
    var pendingConflict: NearDateConflict?

    // Saved status line (with Undo), auto-hidden after 6 seconds.
    var showsSavedStatus = false
    private(set) var saveFeedbackCounter = 0

    private var addedLogID: UUID?
    private var replacedLogStart: Date?
    private var statusTask: Task<Void, Never>?

    init(
        repository: LifeStageRepository,
        calendar: Calendar = .current,
        now: Date = .now
    ) {
        self.repository = repository
        self.calendar = calendar
        self.now = now
        let settings = repository.cycleSettings()
        self.cycleSettings = settings
        self.snapshot = CycleEngine.snapshot(
            now: now,
            calendar: calendar,
            logs: repository.periodLogs(),
            settings: settings
        )
    }

    /// Recalculates everything from the repository.
    func refresh() {
        cycleSettings = repository.cycleSettings()
        snapshot = CycleEngine.snapshot(
            now: now,
            calendar: calendar,
            logs: repository.periodLogs(),
            settings: cycleSettings
        )
    }

    /// Re-anchors "today" — used on NSCalendarDayChanged and
    /// timezone changes.
    func updateNow(_ newNow: Date) {
        now = newNow
        refresh()
    }

    // MARK: - Logging panel

    func beginLogging() {
        selectedChoice = .today
        otherDate = now
        pendingConflict = nil
        isLogging = true
    }

    func cancelLogging() {
        isLogging = false
        pendingConflict = nil
    }

    private var chosenDate: Date {
        let today = calendar.startOfDay(for: now)
        switch selectedChoice {
        case .today:
            return today
        case .yesterday:
            return calendar.date(byAdding: .day, value: -1, to: today) ?? today
        case .twoDaysAgo:
            return calendar.date(byAdding: .day, value: -2, to: today) ?? today
        case .other:
            return calendar.startOfDay(for: otherDate)
        }
    }

    /// The Other-date range: the last 60 days through today.
    var otherDateRange: ClosedRange<Date> {
        let today = calendar.startOfDay(for: now)
        let earliest = calendar.date(byAdding: .day, value: -60, to: today) ?? today
        return earliest...today
    }

    func attemptSave() -> SaveOutcome {
        let chosen = chosenDate
        // A period start can never be in the future.
        guard chosen <= calendar.startOfDay(for: now) else {
            return .invalidFutureDate
        }

        // A start within 10 days of an existing one is almost always a
        // typo — offer to replace that entry instead of splitting one
        // cycle in two.
        let minGap = LifeStageClinicalConfig.Cycle.minDaysBetweenPeriodStarts
        let nearest = repository.periodLogs().min {
            distance(from: $0.startDate, to: chosen) < distance(from: $1.startDate, to: chosen)
        }
        if let nearest {
            let nearestStart = calendar.startOfDay(for: nearest.startDate)
            if nearestStart != chosen, distance(from: nearestStart, to: chosen) < minGap {
                pendingConflict = NearDateConflict(existingStart: nearestStart, chosenDate: chosen)
                return .needsConfirmation(existingStart: nearestStart)
            }
        }

        return commitSave(date: chosen)
    }

    /// Replaces the conflicting log with the chosen day.
    func confirmReplace() {
        guard let conflict = pendingConflict else { return }
        if let existing = repository.periodLogs().first(where: {
            calendar.startOfDay(for: $0.startDate) == conflict.existingStart
        }) {
            replacedLogStart = conflict.existingStart
            repository.deletePeriodLog(id: existing.id)
        }
        pendingConflict = nil
        _ = commitSave(date: conflict.chosenDate)
    }

    /// Saves despite the near date, keeping both entries.
    func addAnyway() {
        guard let conflict = pendingConflict else { return }
        pendingConflict = nil
        _ = commitSave(date: conflict.chosenDate)
    }

    @discardableResult
    private func commitSave(date: Date) -> SaveOutcome {
        let before = Set(repository.periodLogs().map(\.id))
        repository.logPeriodStart(on: date)
        addedLogID = repository.periodLogs().first(where: { !before.contains($0.id) })?.id
        refresh()
        saveFeedbackCounter += 1
        isLogging = false
        beginStatusCountdown()
        return .saved
    }

    /// The saved status line lives for 6 seconds or until Undo.
    func beginStatusCountdown() {
        showsSavedStatus = true
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.showsSavedStatus = false
            }
        }
    }

    /// Undo removes the log just added; a replaced entry is restored.
    func undoLastSave() {
        statusTask?.cancel()
        if let added = addedLogID {
            repository.deletePeriodLog(id: added)
        }
        if let replaced = replacedLogStart {
            repository.logPeriodStart(on: replaced)
        }
        addedLogID = nil
        replacedLogStart = nil
        showsSavedStatus = false
        refresh()
    }

    // MARK: - Presentation

    var dayOfCycleText: String {
        snapshot.hasData ? "\(snapshot.dayOfCycle)" : "-"
    }

    var phaseName: String? {
        snapshot.phase.flatMap { LifeStageClinicalConfig.Cycle.phaseDisplayName[$0] }
    }

    var phaseInsightText: String? {
        snapshot.phase.flatMap { LifeStageClinicalConfig.Cycle.phaseInsight[$0] }
    }

    var phaseChips: [String] {
        snapshot.phase.flatMap { LifeStageClinicalConfig.Cycle.phaseFocusChips[$0] } ?? []
    }

    /// The wheel ticks. A late period renders every bar as passed —
    /// never as a warning colour or a broken ring.
    var wheelTickStates: [CycleTickState] {
        guard snapshot.hasData else {
            return Array(repeating: .future, count: snapshot.cycleLength)
        }
        if case .late = snapshot.lateness {
            return Array(repeating: .passed, count: snapshot.cycleLength)
        }
        return snapshot.tickStates
    }

    /// "Next period in ~7 days" / "Next period tomorrow" /
    /// "Period expected any day" / the neutral late line.
    var nextPeriodHeadline: String? {
        guard snapshot.hasData, let daysUntilNext = snapshot.daysUntilNext else { return nil }
        if case let .late(days) = snapshot.lateness {
            return "Period is \(days) days later than usual"
        }
        if daysUntilNext <= 0 { return "Period expected any day" }
        if daysUntilNext == 1 { return "Next period tomorrow" }
        return "Next period in ~\(daysUntilNext) days"
    }

    var nextPeriodDetail: String? {
        guard snapshot.hasData else { return nil }
        if case .late = snapshot.lateness {
            return "That can happen. Log it when it starts."
        }
        guard let estimate = snapshot.nextPeriodEstimate else { return nil }
        return "Around \(shortDayString(estimate)) (±\(snapshot.uncertaintyDays) days)"
    }

    var lastPeriodLine: String? {
        guard let range = snapshot.lastPeriodRange else { return nil }
        let start = shortDayString(range.lowerBound)
        let end = shortDayString(range.upperBound)
        return start == end ? "Last period \(start)" : "Last period \(start) – \(end)"
    }

    /// "1 to 5" — the period days spoken by the wheel's VoiceOver label.
    var periodDaysRangeText: String {
        snapshot.periodLength <= 1 ? "1" : "1 to \(snapshot.periodLength)"
    }

    var wheelAccessibilityLabel: String {
        guard snapshot.hasData else {
            return "Cycle tracker. No period logged yet."
        }
        return "Cycle day \(snapshot.dayOfCycle) of \(snapshot.cycleLength). Period days are \(periodDaysRangeText)."
    }

    func shortDayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        formatter.calendar = calendar
        return formatter.string(from: date)
    }

    private func distance(from a: Date, to b: Date) -> Int {
        abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0)
    }
}
