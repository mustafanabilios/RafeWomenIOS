//
//  LifeStageReminderScheduler.swift
//  RafeWomen
//
//  The one scheduler for the life-stage reminder families. A protocol
//  sits in front of UNUserNotificationCenter so tests can inject a fake.
//  Every notification text is deliberately generic — no dates, week
//  numbers, cycle values or any other health detail — and tapping one
//  opens Home with the life-stage tab selected (Notification.Router).
//

import Foundation
import UserNotifications

protocol LifeStageReminderScheduling: AnyObject {
    /// Cycle: one notification the day before the estimated next period.
    func rescheduleCycle(dayBeforeNextPeriod: Date?)
    /// Pregnancy: one repeating weekly notification (Mondays, 9:00).
    func reschedulePregnancy()
    /// Nursing: the rolling water reminder window; today is skipped when
    /// the daily water goal was already reached.
    func rescheduleNursing(waterGoalReachedToday: Bool)
    /// Cancels every life-stage notification (used on stage changes).
    func cancelAll()
}

/// Stable request identifiers, so reschedules replace cleanly.
enum LifeStageReminderID {
    static let cycle = "rafe.lifeStage.cycle.nextPeriod"
    static let pregnancy = "rafe.lifeStage.pregnancy.weeklyTip"
    /// Per-day water ids for the rolling window: base + ".morning"/".afternoon".
    static func nursingWaterBase(day: Date, calendar: Calendar) -> String {
        var formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        return "rafe.lifeStage.nursing.water." + formatter.string(from: day)
    }
    /// Both water request ids for one day.
    static func nursingWaterIDs(day: Date, calendar: Calendar) -> [String] {
        let base = nursingWaterBase(day: day, calendar: calendar)
        return [base + ".morning", base + ".afternoon"]
    }
}

/// The three notification texts. Generic by design.
enum LifeStageReminderContent {
    static let cycleTitle = "Your Rafe check-in"
    static let cycleBody = "Tap to see how your week looks."
    static let pregnancyBody = "A new week is here. Tap to see it."
    static let nursingBody = "A glass of water?"
}

/// The single facade the UI talks to. Tests swap `active` for a fake.
enum LifeStageReminderScheduler {
    static var active: LifeStageReminderScheduling = SystemLifeStageReminderScheduler()

    static func rescheduleCycle(dayBeforeNextPeriod: Date?) {
        active.rescheduleCycle(dayBeforeNextPeriod: dayBeforeNextPeriod)
    }
    static func reschedulePregnancy() {
        active.reschedulePregnancy()
    }
    static func rescheduleNursing(waterGoalReachedToday: Bool) {
        active.rescheduleNursing(waterGoalReachedToday: waterGoalReachedToday)
    }
    static func cancelAll() {
        active.cancelAll()
    }
}

// MARK: - System implementation

final class SystemLifeStageReminderScheduler: LifeStageReminderScheduling {

    private let center = UNUserNotificationCenter.current()

    func rescheduleCycle(dayBeforeNextPeriod: Date?) {
        cancelCycle()
        guard let estimatedStart = dayBeforeNextPeriod else { return }
        let calendar = Calendar.current
        // One quiet note the day before the estimated start, at 9:00.
        guard let day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: estimatedStart)),
              day > calendar.startOfDay(for: Date.now) else { return }
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = 9
        components.minute = 0
        schedule(
            id: LifeStageReminderID.cycle,
            title: LifeStageReminderContent.cycleTitle,
            body: LifeStageReminderContent.cycleBody,
            components: components,
            repeats: false
        )
    }

    func reschedulePregnancy() {
        cancelPregnancy()
        var components = DateComponents()
        components.hour = 9
        components.minute = 0
        components.weekday = 2 // Monday
        schedule(
            id: LifeStageReminderID.pregnancy,
            title: LifeStageReminderContent.cycleTitle,
            body: LifeStageReminderContent.pregnancyBody,
            components: components,
            repeats: true
        )
    }

    func rescheduleNursing(waterGoalReachedToday: Bool) {
        cancelNursing()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date.now)
        // Rolling 7-day window of one-shot water reminders, refreshed
        // on every foreground/water change. Today is skipped when the
        // goal was already reached.
        for offset in 0...6 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let skip = offset == 0 && waterGoalReachedToday
            guard !skip else { continue }
            for (id, hour) in zip(
                LifeStageReminderID.nursingWaterIDs(day: day, calendar: calendar),
                [11, 16]
            ) {
                var components = calendar.dateComponents([.year, .month, .day], from: day)
                components.hour = hour
                components.minute = 0
                schedule(
                    id: id,
                    title: LifeStageReminderContent.cycleTitle,
                    body: LifeStageReminderContent.nursingBody,
                    components: components,
                    repeats: false
                )
            }
        }
    }

    func cancelAll() {
        let ids = pendingLifeStageIDs()
        if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
    }

    // MARK: - Private

    private func schedule(
        id: String, title: String, body: String,
        components: DateComponents, repeats: Bool
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: id,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        )
        center.add(request)
    }

    private func pendingLifeStageIDs() -> [String] {
        let semaphore = DispatchSemaphore(value: 0)
        var ids: [String] = []
        center.getPendingNotificationRequests { requests in
            ids = requests
                .map(\.identifier)
                .filter { $0.hasPrefix("rafe.lifeStage") }
            semaphore.signal()
        }
        semaphore.wait()
        return ids
    }

    private func cancelCycle() {
        center.removePendingNotificationRequests(withIdentifiers: [LifeStageReminderID.cycle])
    }

    private func cancelPregnancy() {
        center.removePendingNotificationRequests(withIdentifiers: [LifeStageReminderID.pregnancy])
    }

    private func cancelNursing() {
        let semaphore = DispatchSemaphore(value: 0)
        center.getPendingNotificationRequests { requests in
            let ids = requests
                .map(\.identifier)
                .filter { $0.hasPrefix("rafe.lifeStage.nursing") }
            if !ids.isEmpty {
                self.center.removePendingNotificationRequests(withIdentifiers: ids)
            }
            semaphore.signal()
        }
        semaphore.wait()
    }
}
// MARK: - Tap routing

/// Forwards notification taps so Home can open with the life-stage tab
/// selected. The delegate is set once at app start.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    static let openLifeStageTab = Notification.Name("RafeWomen.openLifeStageTab")

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            NotificationCenter.default.post(name: Self.openLifeStageTab, object: nil)
        }
        completionHandler()
    }
}