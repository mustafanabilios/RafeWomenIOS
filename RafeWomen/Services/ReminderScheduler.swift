//
//  ReminderScheduler.swift
//  RafeWomen
//
//  Mirrors MealReminder records into local notifications through
//  UNUserNotificationCenter. Nothing here touches the network: a
//  reminder is a repeating daily calendar trigger on this device.
//

import Foundation
import UserNotifications

enum ReminderScheduler {

    static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    /// The current authorization state, without prompting.
    static func authorizationStatus() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    /// Requests notification permission. Called only at the moment the
    /// user first enables a reminder, after the in-app purpose
    /// explanation has been shown.
    static func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    /// Schedules (or re-schedules) the daily notification for an
    /// enabled reminder.
    static func schedule(_ reminder: MealReminder) {
        guard reminder.isEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "Time for \(reminder.title.lowercased())"
        content.body = "A gentle nudge to log your meal in Rafe. Nothing leaves this device."
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.hour = reminder.hour
        dateComponents.minute = reminder.minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: reminder.id.uuidString,
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    /// Removes the pending notification for a reminder.
    static func cancel(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    /// Reconciles every enabled reminder with the notification center,
    /// used after permission is granted so nothing is silently lost.
    static func syncAll(_ reminders: [MealReminder]) {
        center.removeAllPendingNotificationRequests()
        for reminder in reminders where reminder.isEnabled {
            schedule(reminder)
        }
    }
}
