//
//  MealReminder.swift
//  RafeWomen
//
//  A locally persisted meal-logging reminder. Reminders live entirely
//  on this device: the SwiftData record stores the user's choice, and
//  ReminderScheduler mirrors enabled reminders into local notifications.
//

import Foundation
import SwiftData

@Model
final class MealReminder {

    /// Soft accent used by the row's icon chip.
    enum Accent: String {
        case coral
        case sage
        case plum
    }

    var id: UUID = UUID()
    var title: String = ""
    var iconName: String = "bell"
    var accentRaw: String = Accent.coral.rawValue
    var hour: Int = 8
    var minute: Int = 0
    var isEnabled: Bool = false
    var isBuiltIn: Bool = false
    var sortOrder: Int = 0

    init(
        id: UUID = UUID(),
        title: String,
        iconName: String,
        accent: Accent,
        hour: Int,
        minute: Int,
        isEnabled: Bool = false,
        isBuiltIn: Bool = false,
        sortOrder: Int
    ) {
        self.id = id
        self.title = title
        self.iconName = iconName
        self.accentRaw = accent.rawValue
        self.hour = hour
        self.minute = minute
        self.isEnabled = isEnabled
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
    }

    var accent: Accent {
        Accent(rawValue: accentRaw) ?? .sage
    }

    /// The reminder time as a Date on today's calendar, for pickers and
    /// formatted output.
    var date: Date {
        Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now
    }

    var timeText: String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// Sets the hour and minute from a picker date, keeping the day
    /// component untouched.
    func setTime(_ date: Date) {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        hour = components.hour ?? hour
        minute = components.minute ?? minute
    }

    /// The four built-in meal reminders, seeded once on first open.
    /// Every reminder starts disabled — notification permission is
    /// requested only when the user first turns one on.
    static func seedDefaults() -> [MealReminder] {
        [
            MealReminder(
                title: "Breakfast", iconName: "sunrise", accent: .coral,
                hour: 8, minute: 0, isBuiltIn: true, sortOrder: 0
            ),
            MealReminder(
                title: "Lunch", iconName: "sun.max", accent: .sage,
                hour: 12, minute: 30, isBuiltIn: true, sortOrder: 1
            ),
            MealReminder(
                title: "Dinner", iconName: "moon.stars", accent: .plum,
                hour: 18, minute: 30, isBuiltIn: true, sortOrder: 2
            ),
            MealReminder(
                title: "Snack", iconName: "leaf", accent: .sage,
                hour: 15, minute: 30, isBuiltIn: true, sortOrder: 3
            )
        ]
    }
}
