//
//  PregnancyEngine.swift
//  RafeWomen
//
//  Pure pregnancy calculations: gestation week, trimester, days to go
//  and the baby-size table. Sizes and nutrients are typical averages
//  from LifeStageClinicalConfig; nothing here is medical advice.
//

import Foundation

enum PregnancyTrimester {
    case first
    case second
    case third
}

struct PregnancySnapshot {
    var daysUntilDue: Int
    var week: Int
    var trimester: PregnancyTrimester
    var daysToGo: Int
    var isPastDue: Bool
}

enum PregnancyEngine {

    static let gestationDaysTotal = 280

    /// Builds the pregnancy snapshot for a due date.
    ///
    /// - Parameters:
    ///   - now: the "today" anchor; always injected so this is testable.
    ///   - calendar: calendar used for all day arithmetic.
    ///   - dueDate: the user's due date.
    static func snapshot(
        now: Date,
        calendar: Calendar = .current,
        dueDate: Date
    ) -> PregnancySnapshot {
        let startToday = calendar.startOfDay(for: now)
        let startDue = calendar.startOfDay(for: dueDate)
        let daysUntilDue = calendar.dateComponents([.day], from: startToday, to: startDue).day ?? 0

        let gestationDays = gestationDaysTotal - daysUntilDue
        let rawWeek = Int((Double(gestationDays) / 7.0).rounded(.down))
        let week = min(max(rawWeek, 1), 40)
        let trimester = LifeStageClinicalConfig.Pregnancy.trimester(forWeek: week)

        return PregnancySnapshot(
            daysUntilDue: daysUntilDue,
            week: week,
            trimester: trimester,
            daysToGo: max(daysUntilDue, 0),
            isPastDue: daysUntilDue < 0
        )
    }

    /// Typical-average size comparison for a week; below the first
    /// table entry the first comparison is shown.
    static func babySize(forWeek week: Int) -> String {
        LifeStageClinicalConfig.Pregnancy.babySize(forWeek: week)
    }

    /// Educational focus nutrients for a trimester.
    static func focusChips(forTrimester trimester: PregnancyTrimester) -> [String] {
        LifeStageClinicalConfig.Pregnancy.focusChipsByTrimester[trimester] ?? []
    }

    /// Valid range when editing the due date: today minus 14 days
    /// through today plus 280 days.
    static func validDueDateRange(now: Date, calendar: Calendar = .current) -> ClosedRange<Date> {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: gestationDaysTotal, to: today) ?? today
        return start...end
    }
}
