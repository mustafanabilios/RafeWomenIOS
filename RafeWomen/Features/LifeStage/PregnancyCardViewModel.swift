//
//  PregnancyCardViewModel.swift
//  RafeWomen
//
//  Presentation state for the pregnancy mini-app card. All numbers
//  come from PregnancyEngine, all copy tables from the clinical
//  config. The week slider only previews; it never writes anything.
//

import Foundation

@Observable
final class PregnancyCardViewModel: @unchecked Sendable {

    let repository: LifeStageRepository
    let calendar: Calendar

    private(set) var now: Date
    private(set) var dueDate: Date?
    private(set) var snapshot: PregnancySnapshot?

    /// The slider's preview week. Nil (or equal to the real week)
    /// means the card is showing the real, stored state.
    var previewWeek: Int?

    init(
        repository: LifeStageRepository,
        calendar: Calendar = .current,
        now: Date = .now
    ) {
        self.repository = repository
        self.calendar = calendar
        self.now = now
        refresh()
    }

    func refresh() {
        dueDate = repository.pregnancySettings().dueDate
        snapshot = dueDate.map {
            PregnancyEngine.snapshot(now: now, calendar: calendar, dueDate: $0)
        }
        previewWeek = nil
        vitaminTakenToday = repository.dailyFlag(.prenatalVitamin, on: now)
    }

    func updateNow(_ newNow: Date) {
        now = newNow
        refresh()
    }

    // MARK: - Derived state

    var hasDueDate: Bool { dueDate != nil }
    var realWeek: Int? { snapshot?.week }
    var isPastDue: Bool { snapshot?.isPastDue ?? false }

    /// The week the card is showing: the slider preview, or the real
    /// current week when no preview is active.
    var displayedWeek: Int {
        guard let snapshot else { return 1 }
        if let previewWeek, previewWeek != snapshot.week {
            return previewWeek
        }
        return snapshot.week
    }

    var isPreviewing: Bool {
        guard let snapshot else { return false }
        return previewWeek != nil && previewWeek != snapshot.week
    }

    /// Under the header: due line, previewing line, or the past-due note.
    var headerSubline: String? {
        guard let snapshot else { return nil }
        if isPreviewing {
            return "Previewing week \(displayedWeek) · you are in week \(snapshot.week)"
        }
        if snapshot.isPastDue {
            return "Your due date has passed. You can update it any time."
        }
        guard let dueDate else { return nil }
        return "Due \(shortDayString(dueDate)) · \(snapshot.daysToGo) days to go"
    }

    /// The trimester badge, e.g. "2nd trimester".
    var trimesterBadge: String? {
        guard hasDueDate else { return nil }
        switch trimester(forDisplayedWeek: true) {
        case .first: return "1st trimester"
        case .second: return "2nd trimester"
        case .third: return "3rd trimester"
        }
    }

    /// Typical-average size comparison for the displayed week.
    var babySizeText: String? {
        guard hasDueDate else { return nil }
        return PregnancyEngine.babySize(forWeek: displayedWeek)
    }

    /// The matching length-and-weight line, e.g. "30 cm · 600 g".
    var babySizeDetail: String? {
        guard hasDueDate else { return nil }
        return LifeStageClinicalConfig.Pregnancy.babySizeDetail(forWeek: displayedWeek)
    }

    /// Focus chips for the displayed week's trimester.
    var focusChips: [String] {
        guard hasDueDate else { return [] }
        return PregnancyEngine.focusChips(forTrimester: trimester(forDisplayedWeek: true))
    }

    private func trimester(forDisplayedWeek ignore: Bool) -> PregnancyTrimester {
        LifeStageClinicalConfig.Pregnancy.trimester(forWeek: displayedWeek)
    }

    func shortDayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        formatter.calendar = calendar
        return formatter.string(from: date)
    }

    // MARK: - Prenatal vitamin (per-day flag)

    private(set) var vitaminTakenToday = false
    private(set) var vitaminFeedbackCounter = 0

    func setVitamin(_ isOn: Bool) {
        repository.setDailyFlag(.prenatalVitamin, on: now, isOn: isOn)
        vitaminTakenToday = isOn
        vitaminFeedbackCounter += 1
    }
}