import Foundation

extension Notification.Name {
    static let rafeWeeklyAnalysisLimitReached = Notification.Name("rafe.weeklyAnalysisLimitReached")
}

struct WeeklyModelAnalysisLimitReached: LocalizedError {
    var errorDescription: String? {
        "your weekly blooms are rested — Pro opens the gate again."
    }
}

final class WeeklyModelAnalysisLimit: @unchecked Sendable {
    static let shared = WeeklyModelAnalysisLimit()
    /// The allowance itself lives in PlanConfig, the one control panel.
    static var maximumSuccessfulAnalyses: Int { PlanConfig.freeAIAnalysesPerWeek }

    private let lock = NSLock()
    private let countsKey = "rafe.analysis.weekly-model-successes.v1"
    private var reservations: [UUID: String] = [:]

    private init() {}

    /// Successful analyses already recorded this ISO week, reservations included.
    func usedThisWeek() -> Int {
        let week = Self.isoWeekKey(for: .now)
        lock.lock()
        defer { lock.unlock() }
        let counts = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        let activeReservations = reservations.values.filter { $0 == week }.count
        return counts[week, default: 0] + activeReservations
    }

    func reserve(isPro: Bool) throws -> UUID? {
        guard !isPro else { return nil }

        let week = Self.isoWeekKey(for: .now)
        lock.lock()
        let counts = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        let activeReservations = reservations.values.filter { $0 == week }.count
        guard counts[week, default: 0] + activeReservations < Self.maximumSuccessfulAnalyses else {
            lock.unlock()
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .rafeWeeklyAnalysisLimitReached, object: nil)
            }
            throw WeeklyModelAnalysisLimitReached()
        }

        let reservation = UUID()
        reservations[reservation] = week
        lock.unlock()
        return reservation
    }

    func finish(_ reservation: UUID, succeeded: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard let week = reservations.removeValue(forKey: reservation), succeeded else { return }

        var counts = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        counts[week, default: 0] += 1
        if counts.count > 60 {
            for oldWeek in counts.keys.sorted().prefix(counts.count - 60) {
                counts.removeValue(forKey: oldWeek)
            }
        }
        UserDefaults.standard.set(counts, forKey: countsKey)
    }

    private static func isoWeekKey(for date: Date) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        let year = components.yearForWeekOfYear ?? 0
        let week = components.weekOfYear ?? 0
        return String(format: "%04d-W%02d", year, week)
    }
}
