import Foundation

struct WhisperContext {
    let loggedDays: Int
    let yesterdayFallow: Bool
    let todayOverOrUnder: Bool
    let waterToday: Bool
}

struct MeadowWhisper: Identifiable, Equatable {
    let id: String
    let message: String

    static func == (lhs: MeadowWhisper, rhs: MeadowWhisper) -> Bool {
        lhs.id == rhs.id
    }
}

enum Whispers {
    private static let firstSeenKey = "rafe.whispers.firstSeen"
    private static let shownPrefix = "rafe.whispers.shown."
    private static let learningWindowDays = 7

    /// Returns the next lesson whose real-data trigger is present, once in the
    /// user's first week of the meadow. Each lesson has its own persistent key.
    static func candidate(_ context: WhisperContext, now: Date = .now) -> MeadowWhisper? {
        let defaults = UserDefaults.standard
        let firstSeen: Date
        if let saved = defaults.object(forKey: firstSeenKey) as? Date {
            firstSeen = saved
        } else {
            defaults.set(now, forKey: firstSeenKey)
            firstSeen = now
        }

        let elapsedDays = Calendar.current.dateComponents([.day], from: firstSeen, to: now).day ?? 0
        guard elapsedDays >= 0, elapsedDays < learningWindowDays else { return nil }

        let options: [(String, Bool, String)] = [
            ("first-meal", context.loggedDays > 0,
             "One logged day grows a flower. Each petal stands for a meal you chose to record."),
            ("three-days", context.loggedDays >= 3,
             "Three logged days make three places in your wreath. A day is a snapshot, not a score."),
            ("resting-soil", context.yesterdayFallow,
             "A quiet day is resting soil. Your garden can pause and still belong to you."),
            ("water-dew", context.waterToday,
             "Water logged today leaves a dewdrop on the flower. It is a small note, not a rule."),
            ("calorie-context", context.todayOverOrUnder,
             "The size shows how today's calories compare with your target. It is information, never a grade.")
        ]

        for (identifier, isTriggered, message) in options where isTriggered {
            let key = shownPrefix + identifier
            guard !defaults.bool(forKey: key) else { continue }
            defaults.set(true, forKey: key)
            return MeadowWhisper(id: identifier, message: message)
        }
        return nil
    }
}
