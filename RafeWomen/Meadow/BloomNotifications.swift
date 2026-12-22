import Foundation
import UserNotifications

private struct BloomScheduleFingerprint: Equatable {
    let body: String
    let nextFireDate: Date
    let timeZoneIdentifier: String
}

extension Notification.Name {
    static let rafeOpenInsights = Notification.Name("rafeOpenInsights")
    static let rafeOpenHomeToday = Notification.Name("rafeOpenHomeToday")
}

struct BloomNotifyContext {
    var weekStems: Int = 0
    var yesterdayFallow: Bool = false
    var phaseShifted: Bool = false
}

enum BloomNotifications {
    static let id = "rafe.bloom.daily"
    private static let timeKey = "rafe.bloom.time"
    private static let enabledKey = "rafe.bloom.enabled"
    private static let askedKey = "rafe.bloom.asked"
    private static var lastScheduleFingerprint: BloomScheduleFingerprint?
    private static var hasReconciledSchedule = false

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? false
    }

    @MainActor
    static func setEnabled(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: enabledKey)
        if value { reschedule() } else { cancel() }
    }

    static var hasAsked: Bool { UserDefaults.standard.bool(forKey: askedKey) }
    static func markAsked() { UserDefaults.standard.set(true, forKey: askedKey) }

    @MainActor
    static var preferredTime: Date {
        get {
            let stored = UserDefaults.standard.string(forKey: timeKey) ?? "07:00"
            let parts = stored.split(separator: ":")
            var components = DateComponents()
            components.hour = Int(parts.first ?? "7") ?? 7
            components.minute = Int(parts.last ?? "0") ?? 0
            return Calendar.current.date(from: components) ?? .now
        }
        set {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            UserDefaults.standard.set(formatter.string(from: newValue), forKey: timeKey)
            reschedule()
        }
    }

    @MainActor
    static func requestPermission() async -> Bool {
        markAsked()
        let granted = (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
        if granted {
            setEnabled(true)
        } else {
            UserDefaults.standard.set(false, forKey: enabledKey)
            cancel()
        }
        return granted
    }

    /// Explicitly enabling from the drawer can request permission even if
    /// the user previously chose “Not now” on the in-app explanation card.
    @MainActor
    static func enableFromDrawer() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            setEnabled(true)
        case .notDetermined:
            _ = await requestPermission()
        case .denied:
            setEnabled(false)
        @unknown default:
            setEnabled(false)
        }
    }

    static func body(for context: BloomNotifyContext) -> String {
        if context.weekStems == 6 {
            return "Six stems gathered — one more and Sunday ties your bouquet 💐"
        }
        if context.yesterdayFallow {
            return "The meadow rested yesterday. Today’s seed is waiting — no hurry 🌱"
        }
        if context.phaseShifted {
            return "A new phase begins today — your meadow shifts its colors 🌗"
        }
        return "Yesterday’s flower has bloomed. Come see its colors 🌸"
    }

    @MainActor
    static func reschedule(context: BloomNotifyContext = BloomNotifyContext()) {
        schedule(context: context, onlyIfChanged: false)
    }

    @MainActor
    static func rescheduleIfNeeded(context: BloomNotifyContext = BloomNotifyContext()) {
        schedule(context: context, onlyIfChanged: true)
    }

    @MainActor
    private static func schedule(context: BloomNotifyContext, onlyIfChanged: Bool) {
        guard Gatekeeper.shared.premium else {
            if !hasReconciledSchedule || lastScheduleFingerprint != nil { cancel() }
            return
        }
        guard isEnabled else {
            if !hasReconciledSchedule || lastScheduleFingerprint != nil { cancel() }
            return
        }

        let calendar = Calendar.current
        let hourMinute = calendar.dateComponents([.hour, .minute], from: preferredTime)
        guard let nextMorning = calendar.nextDate(
            after: .now,
            matching: hourMinute,
            matchingPolicy: .nextTime
        ) else { return }
        let fingerprint = BloomScheduleFingerprint(
            body: body(for: context),
            nextFireDate: nextMorning,
            timeZoneIdentifier: calendar.timeZone.identifier
        )
        if onlyIfChanged, fingerprint == lastScheduleFingerprint {
            hasReconciledSchedule = true
            return
        }

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let content = UNMutableNotificationContent()
        content.title = "Rafe"
        content.body = fingerprint.body
        content.sound = .default
        content.userInfo = ["route": "insights"]

        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: nextMorning
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request)
        lastScheduleFingerprint = fingerprint
        hasReconciledSchedule = true
    }

    @MainActor
    static func cancel() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [id])
        lastScheduleFingerprint = nil
        hasReconciledSchedule = true
    }
}

final class BloomNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = BloomNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.identifier == BloomNotifications.id {
            completionHandler([.banner, .sound])
        } else {
            completionHandler([])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.notification.request.identifier == BloomNotifications.id {
            NotificationCenter.default.post(name: .rafeOpenInsights, object: nil)
            completionHandler()
        } else if response.notification.request.identifier.hasPrefix(RafeNotes.prefix) {
            let isMorning = response.notification.request.content.userInfo["kind"] as? String == "morning"
            Task { @MainActor in
                RafeAnalytics.capture("note_opened", ["kind": isMorning ? "morning" : "meal"])
                if isMorning {
                    // Kept too, for a tap that launches Rafe from nothing.
                    RafeNotes.opensInsights = true
                    NotificationCenter.default.post(name: .rafeOpenInsights, object: nil)
                } else {
                    NotificationCenter.default.post(name: .rafeOpenHomeToday, object: nil)
                }
            }
            completionHandler()
        } else {
            NotificationRouter.shared.userNotificationCenter(
                center,
                didReceive: response,
                withCompletionHandler: completionHandler
            )
        }
    }
}
