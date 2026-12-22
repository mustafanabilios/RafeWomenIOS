//
//  RafeNotes.swift
//  RafeWomen
//
//  The small notes Rafe leaves on the lock screen. At most one a day, at a
//  different moment each day, in different words each time, and picked for
//  how her days are going: her own meal times, yesterday's flower, a quiet
//  week, her season. Logging anything today silences today's note.
//
//  Rules every line follows:
//  - It never names her stage, her cycle, a week, or what she ate. A line
//    may be chosen because of her season, but it reads as an ordinary one.
//  - It never counts what is missing and never asks her to eat less.
//  - The longer she is away, the rarer they get; after about two weeks
//    without opening Rafe they stop.
//

import Foundation
import SwiftData
import UserNotifications

// MARK: - Values

enum RafeNoteSeason: Equatable {
    case everyday, period, steady, luteal, pregnant, nursing
}

/// What is known about one day when its note is chosen.
struct RafeNoteContext: Equatable {
    /// The morning after a logged day, about its flower; otherwise a note
    /// near a meal.
    var isMorning = false
    var slot: MealType = .lunch
    var hasUsual = false
    var season: RafeNoteSeason = .everyday
    var petalsYesterday = 0
    var visitorYesterday: GardenVisitor?
    var flowersThisWeek = 0
    /// Whole days since she last logged: 1 means yesterday.
    var restDays = 1
    var knownMeals = 0
    var isWeekend = false

    var meal: String { slot.title.lowercased() }
}

struct RafeNoteLine {
    let id: String
    /// How much the line says about her day. Higher is offered first.
    let closeness: Int
    let fits: (RafeNoteContext) -> Bool
    let title: (RafeNoteContext) -> String
    let body: (RafeNoteContext) -> String

    init(
        _ id: String, about closeness: Int = 0,
        when fits: @escaping (RafeNoteContext) -> Bool = { _ in true },
        _ title: String,
        _ body: String
    ) {
        self.id = id
        self.closeness = closeness
        self.fits = fits
        self.title = { _ in title }
        self.body = { _ in body }
    }

    init(
        _ id: String, about closeness: Int,
        when fits: @escaping (RafeNoteContext) -> Bool,
        words: @escaping (RafeNoteContext) -> (title: String, body: String)
    ) {
        self.id = id
        self.closeness = closeness
        self.fits = fits
        self.title = { words($0).title }
        self.body = { words($0).body }
    }
}

/// A note that was delivered or is waiting to be.
struct RafeNoteRecord: Codable, Equatable {
    let line: String
    let date: Date
}

struct RafeNotePlan: Equatable {
    let line: String
    let fireAt: Date
    let title: String
    let body: String
    let isMorning: Bool
}

struct RafeNoteInput {
    var habits = HabitSnapshot()
    /// Minutes after midnight she set herself; empty means "follow my meals".
    var ownTimes: [Int] = []
    var mealNotes = true
    var morningNotes = true
    var season: (Date) -> RafeNoteSeason = { _ in .everyday }
    var visitor: (Date) -> GardenVisitor? = { _ in nil }
    /// Days that already carry another Rafe notification.
    var busyDays: Set<Date> = []
    var records: [RafeNoteRecord] = []
}

// MARK: - The words

/// One `append` per line, so the compiler checks each on its own.
enum RafeNoteBook {
    static let morning: [RafeNoteLine] = {
        var lines: [RafeNoteLine] = []
        lines.append(RafeNoteLine("am.visitor", about: 3, when: { $0.visitorYesterday != nil }) {
            ("Yesterday’s flower had company", "\(($0.visitorYesterday?.phrase ?? "someone small").startingLarge) came by. Come see.")
        })
        lines.append(RafeNoteLine("am.full", about: 3, when: { $0.petalsYesterday >= 4 }) {
            ("That was a full flower", "\(min($0.petalsYesterday, 6)) petals from yesterday, all in one bloom.")
        })
        lines.append(RafeNoteLine("am.petals", about: 2, when: { (2...3).contains($0.petalsYesterday) }) {
            ("Yesterday’s flower opened", "\($0.petalsYesterday) petals. Come see its colors.")
        })
        lines.append(RafeNoteLine("am.bud", about: 2, when: { $0.petalsYesterday == 1 },
                     "A bud from yesterday", "One meal, one small flower. It’s in your garden."))
        lines.append(RafeNoteLine("am.week", about: 2, when: { $0.flowersThisWeek >= 4 }) {
            ("\($0.flowersThisWeek) flowers this week", "The newest one opened this morning.")
        })
        lines.append(RafeNoteLine("am.weekend", about: 1, when: { $0.isWeekend },
                     "Slow morning?", "Yesterday’s flower is open, and it isn’t going anywhere."))
        lines.append(RafeNoteLine("am.nursing", about: 2, when: { $0.season == .nursing },
                     "Good morning, however it began", "Something from yesterday bloomed for you."))
        lines.append(RafeNoteLine("am.period", about: 2, when: { $0.season == .period },
                     "Take the morning slowly", "Yesterday’s flower is open when you want to look."))
        lines.append(RafeNoteLine("am.good", "Good morning", "Yesterday’s flower is open. Come see its colors."))
        lines.append(RafeNoteLine("am.overnight", "Your garden grew overnight", "There’s a new flower next to the others."))
        lines.append(RafeNoteLine("am.color", "What color was yesterday?", "Your flower has the answer."))
        lines.append(RafeNoteLine("am.small", "Something small and nice", "Yesterday’s flower just opened."))
        lines.append(RafeNoteLine("am.look", "One look before the day starts", "Yesterday is in bloom."))
        lines.append(RafeNoteLine("am.new", "There’s a new flower", "You planted it yesterday."))
        lines.append(RafeNoteLine("am.tea", "While the kettle warms", "Yesterday’s flower is worth a look."))
        lines.append(RafeNoteLine("am.sun", "The garden is awake", "So is the flower you grew yesterday."))
        lines.append(RafeNoteLine("am.keep", "One for the garden", "Yesterday is kept, in color."))
        lines.append(RafeNoteLine("am.today", "A fresh page", "Yesterday bloomed. Today can take its time."))
        lines.append(RafeNoteLine("am.corner", "A bit of color this morning", "It’s waiting in your garden."))
        lines.append(RafeNoteLine("am.luteal", about: 2, when: { $0.season == .luteal },
                     "Go gently this morning", "Yesterday’s flower is open for you."))
        lines.append(RafeNoteLine("am.pregnant", about: 2, when: { $0.season == .pregnant },
                     "Good morning, take your time", "Yesterday’s flower opens when you do."))
        return lines
    }()

    static let meals: [RafeNoteLine] = {
        var lines: [RafeNoteLine] = []
        // With her usual ready on Home
        lines.append(RafeNoteLine("meal.usual", about: 1, when: { $0.hasUsual }) {
            ("\($0.meal.startingLarge) around now?", "Your usual is one tap away.")
        })
        lines.append(RafeNoteLine("meal.usualOrNew", about: 1, when: { $0.hasUsual }) {
            ("The usual \($0.meal), or something new?", "Either way, it only takes a moment.")
        })
        lines.append(RafeNoteLine("meal.ready", about: 1, when: { $0.hasUsual }) {
            ("Rafe saved you some typing", "Your usual \($0.meal) is ready on Home.")
        })
        lines.append(RafeNoteLine("meal.known", about: 1, when: { $0.knownMeals >= 5 }) {
            ("Rafe knows \($0.knownMeals) of your meals", "Today’s \($0.meal) might already be one of them.")
        })

        // Her season chooses these; the words stay ordinary
        lines.append(RafeNoteLine("season.hungry", about: 2, when: { $0.season == .luteal && $0.slot != .breakfast }) {
            ("Hungrier than usual today?", "That can be normal. Your \($0.meal) counts as it is.")
        })
        lines.append(RafeNoteLine("season.easy", about: 2, when: { $0.season == .luteal }) {
            ("Be kind to yourself today", "A proper \($0.meal) is a good place to begin.")
        })
        lines.append(RafeNoteLine("season.simple", about: 2, when: { $0.season == .period }) {
            ("Keep it simple today", "Whatever \($0.meal) is, one line is enough.")
        })
        lines.append(RafeNoteLine("season.like", about: 2, when: { $0.season == .period }) {
            ("Something you like for \($0.meal)?", "Tell Rafe about it when you’re ready.")
        })
        lines.append(RafeNoteLine("season.new", about: 2, when: { $0.season == .steady }) {
            ("A good day to try something new", "What’s on your plate for \($0.meal)?")
        })
        lines.append(RafeNoteLine("season.small", about: 2, when: { $0.season == .pregnant }) {
            ("Small and steady", "A little something for \($0.meal)? Tell Rafe what you had.")
        })
        lines.append(RafeNoteLine("season.sounds", about: 2, when: { $0.season == .pregnant }) {
            ("Whatever sounds good today", "That’s a fine \($0.meal). Tell Rafe in a few words.")
        })
        lines.append(RafeNoteLine("season.eat", about: 2, when: { $0.season == .nursing }) {
            ("Did you get to eat?", "Even a quick \($0.meal) counts. One line is enough.")
        })
        lines.append(RafeNoteLine("season.turn", about: 2, when: { $0.season == .nursing }) {
            ("Your turn to eat", "\($0.meal.startingLarge) first. Rafe can wait.")
        })

        // By the time of day
        lines.append(RafeNoteLine("breakfast.start", when: { $0.slot == .breakfast },
                     "Good morning", "What did you start the day with?"))
        lines.append(RafeNoteLine("breakfast.first", when: { $0.slot == .breakfast },
                     "First bite of the day", "It’s also the first petal."))
        lines.append(RafeNoteLine("breakfast.quick", when: { $0.slot == .breakfast },
                     "Breakfast, or just coffee?", "Rafe takes both."))
        lines.append(RafeNoteLine("lunch.half", when: { $0.slot == .lunch },
                     "Halfway through the day", "Lunch is a good place to start today’s flower."))
        lines.append(RafeNoteLine("lunch.pause", when: { $0.slot == .lunch },
                     "A pause in the middle", "What did you have for lunch?"))
        lines.append(RafeNoteLine("lunch.desk", when: { $0.slot == .lunch },
                     "Lunch, wherever you are", "Tell Rafe in a few words."))
        lines.append(RafeNoteLine("dinner.how", when: { $0.slot == .dinner },
                     "How did dinner turn out?", "There’s room for it in today’s flower."))
        lines.append(RafeNoteLine("dinner.wind", when: { $0.slot == .dinner },
                     "Before the day winds down", "One line about what you ate, and today has its flower."))
        lines.append(RafeNoteLine("dinner.table", when: { $0.slot == .dinner },
                     "What was on the table tonight?", "Write it the way you’d text a friend."))

        // Any meal
        lines.append(RafeNoteLine("any.weekend", about: 1, when: { $0.isWeekend },
                     "Weekend plate?", "Big or small, it counts the same."))
        lines.append(RafeNoteLine("any.what", about: 0, when: { _ in true }) {
            ("What’s for \($0.meal)?", "A few words are enough.")
        })
        lines.append(RafeNoteLine("any.enough", "One meal is enough", "That’s all today’s flower needs."))
        lines.append(RafeNoteLine("any.friend", about: 0, when: { _ in true }) {
            ("Tell Rafe about \($0.meal)", "The way you’d text a friend.")
        })
        lines.append(RafeNoteLine("any.color", "Today’s flower has no color yet", "Your next meal picks it."))
        lines.append(RafeNoteLine("any.ten", "Got ten seconds?", "That’s a meal, logged."))
        return lines
    }()

    /// After three quiet days or more. Glad to see her, nothing to repair.
    static let welcome: [RafeNoteLine] = {
        var lines: [RafeNoteLine] = []
        lines.append(RafeNoteLine("back.kept", "Your garden is as you left it", "Every flower is still there."))
        lines.append(RafeNoteLine("back.start", "No catching up needed", "Today can start with one meal."))
        lines.append(RafeNoteLine("back.hello", "Hello again", "What did you have today? A few words are enough."))
        lines.append(RafeNoteLine("back.quiet", about: 1, when: { $0.restDays >= 5 },
                     "A quiet week is fine", "One meal, whenever you like, and today has its flower."))
        lines.append(RafeNoteLine("back.usual", about: 1, when: { $0.hasUsual }) {
            ("Rafe still knows your usual", "Your \($0.meal) is one tap away.")
        })
        return lines
    }()

    static func lines(for context: RafeNoteContext) -> [RafeNoteLine] {
        let pool = context.isMorning ? morning : (context.restDays >= 3 ? welcome : meals)
        return pool.filter { $0.fits(context) }
    }

    static var all: [RafeNoteLine] { morning + meals + welcome }
}

private extension String {
    /// "lunch" → "Lunch". Its own name: the cycle screens already have a
    /// `capitalizedFirst`, and Swift allows only one in the app.
    var startingLarge: String {
        guard let head = self.first else { return self }
        return String(head).uppercased() + String(self.dropFirst())
    }
}

// MARK: - The plan

enum RafeNotePlanner {
    /// The days ahead that may carry a note if she doesn't open Rafe again.
    /// Every opening and every meal plans afresh from that day.
    static let offsets = [0, 1, 2, 3, 5, 8, 13]
    /// The same words don't come back within this many days while there is
    /// anything else to say.
    static let restForWords = 21

    static let defaultMinutes: [(slot: MealType, minute: Int)] = [
        (.breakfast, 8 * 60 + 45), (.lunch, 13 * 60 + 15), (.dinner, 19 * 60 + 30)
    ]

    static func slot(forMinute minute: Int) -> MealType {
        if minute < 11 * 60 { return .breakfast }
        return minute < 16 * 60 ? .lunch : .dinner
    }

    /// The moments to choose from: hers if she set any, else the times she
    /// usually eats, else ordinary ones.
    static func moments(habits: HabitSnapshot, ownTimes: [Int]) -> [(slot: MealType, minute: Int)] {
        guard ownTimes.isEmpty else {
            return ownTimes.sorted().map { (slot(forMinute: $0), $0) }
        }
        return defaultMinutes.map { ($0.slot, habits.minute(for: $0.slot) ?? $0.minute) }
    }

    static func plan(_ input: RafeNoteInput, now: Date = .now, calendar: Calendar = .current) -> [RafeNotePlan] {
        guard input.mealNotes || input.morningNotes else { return [] }
        let today = calendar.startOfDay(for: now)
        var records = input.records
        var plans: [RafeNotePlan] = []
        let choices = moments(habits: input.habits, ownTimes: input.ownTimes)

        for offset in offsets {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let yesterday = calendar.date(byAdding: .day, value: -1, to: day),
                  !input.busyDays.contains(day) else { continue }
            if offset == 0 {
                // One meal is enough for today, and one note is enough too.
                guard input.habits.meals(on: today, calendar: calendar) == 0,
                      !records.contains(where: { calendar.isDate($0.date, inSameDayAs: day) }) else { continue }
            }

            let number = RafeDice.dayNumber(day, calendar: calendar)
            let rest = input.habits.lastLoggedDay
                .map { calendar.dateComponents([.day], from: $0, to: day).day ?? 1 }
                ?? (input.habits.learned.isEmpty ? 2 : 30)
            var context = RafeNoteContext()
            context.season = input.season(day)
            context.restDays = max(rest, 1)
            context.knownMeals = input.habits.learned.count
            context.isWeekend = calendar.isDateInWeekend(day)
            context.isMorning = rest == 1 && input.morningNotes
                && (!input.mealNotes || RafeDice.roll(number, "kind") % 2 == 0)
            guard context.isMorning || input.mealNotes else { continue }

            let fireAt: Date
            if context.isMorning {
                context.petalsYesterday = input.habits.meals(on: yesterday, calendar: calendar)
                context.visitorYesterday = input.visitor(yesterday)
                context.flowersThisWeek = input.habits.flowers(inWeekEnding: yesterday, calendar: calendar)
                let base = (input.habits.minute(for: .breakfast) ?? 8 * 60 + 40) - 30
                let minute = min(max(base + RafeDice.roll(number, "morning") % 45 - 15, 7 * 60 + 30), 10 * 60 + 30)
                guard let date = time(minute, on: day, calendar), date > now.addingTimeInterval(600) else { continue }
                fireAt = date
            } else {
                // A different meal each day, and today the next one still ahead.
                let turned = choices.indices.map { choices[($0 + number) % choices.count] }
                let ahead: [(slot: MealType, date: Date)] = turned.compactMap { moment in
                    let shift = input.ownTimes.isEmpty ? 5 + RafeDice.roll(number, "meal") % 25 : 0
                    let minute = input.ownTimes.isEmpty
                        ? min(max(moment.minute + shift, 7 * 60 + 30), 21 * 60 + 15)
                        : moment.minute
                    guard let date = time(minute, on: day, calendar), date > now.addingTimeInterval(600) else { return nil }
                    return (moment.slot, date)
                }
                guard let choice = ahead.first else { continue }
                context.slot = choice.slot
                context.hasUsual = input.habits.usual(for: choice.slot) != nil
                fireAt = choice.date
            }

            guard let line = choose(for: context, on: fireAt, records: records, calendar: calendar) else { continue }
            records.append(RafeNoteRecord(line: line.id, date: fireAt))
            plans.append(RafeNotePlan(
                line: line.id,
                fireAt: fireAt,
                title: line.title(context),
                body: line.body(context),
                isMorning: context.isMorning
            ))
        }
        return plans
    }

    /// Words she hasn't seen lately, the closest to her day first, then the
    /// ones not seen for the longest.
    static func choose(
        for context: RafeNoteContext,
        on date: Date,
        records: [RafeNoteRecord],
        calendar: Calendar = .current
    ) -> RafeNoteLine? {
        let fitting = RafeNoteBook.lines(for: context)
        var lastSeen: [String: Date] = [:]
        for record in records { lastSeen[record.line] = max(record.date, lastSeen[record.line] ?? .distantPast) }
        let cutoff = calendar.date(byAdding: .day, value: -restForWords, to: date) ?? date
        let fresh = fitting.filter { (lastSeen[$0.id] ?? .distantPast) < cutoff }
        guard !fresh.isEmpty else {
            return fitting.min { (lastSeen[$0.id] ?? .distantPast) < (lastSeen[$1.id] ?? .distantPast) }
        }
        let number = RafeDice.dayNumber(date, calendar: calendar)
        return fresh.max { lhs, rhs in
            if lhs.closeness != rhs.closeness { return lhs.closeness < rhs.closeness }
            return RafeDice.roll(number, lhs.id) < RafeDice.roll(number, rhs.id)
        }
    }

    private static func time(_ minute: Int, on day: Date, _ calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day)
    }
}

// MARK: - The notifications themselves

@MainActor
enum RafeNotes {
    nonisolated static let prefix = "rafe.note."
    static let mealKey = "rafe.notes.meal"
    static let morningKey = "rafe.notes.morning"
    static let invitedKey = "rafe.notes.invited"
    private static let recordsKey = "rafe.notes.records"
    private static var task: Task<Void, Never>?

    /// Set when a morning note is tapped while Rafe is still launching.
    static var opensInsights = false

    static func isOn(_ key: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }

    private static var records: [RafeNoteRecord] {
        get {
            UserDefaults.standard.data(forKey: recordsKey)
                .flatMap { try? JSONDecoder().decode([RafeNoteRecord].self, from: $0) } ?? []
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(Array(newValue.suffix(80))), forKey: recordsKey)
        }
    }

    static func input(data: RafeOnboardingData, modelContext: ModelContext) -> RafeNoteInput {
        var input = RafeNoteInput()
        let habits = HabitMemory.shared.snapshot
        input.habits = habits
        input.ownTimes = data.reminderTimes.map {
            let time = Calendar.current.dateComponents([.hour, .minute], from: $0)
            return (time.hour ?? 0) * 60 + (time.minute ?? 0)
        }
        input.mealNotes = isOn(mealKey)
        input.morningNotes = isOn(morningKey)
        input.season = season(data: data, modelContext: modelContext)
        let loggedDays = habits.days.map(\.day)
        input.visitor = { GardenVisitors.visitor(on: $0, loggedDays: loggedDays) }
        // Only what was really delivered counts as seen.
        input.records = records.filter { $0.date <= .now }
        return input
    }

    /// Plans the coming days again. Safe to call often: calls close
    /// together become one.
    static func replan(data: RafeOnboardingData, modelContext: ModelContext) {
        adoptMorningBloom(data)
        let given = input(data: data, modelContext: modelContext)
        let enabled = data.remindersEnabled
        task?.cancel()
        task = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await apply(given, enabled: enabled)
        }
    }

    /// Whoever had the old once-a-morning bloom note keeps it, as mornings
    /// only, in words that change. Runs once.
    private static func adoptMorningBloom(_ data: RafeOnboardingData) {
        guard BloomNotifications.isEnabled else { return }
        BloomNotifications.setEnabled(false)
        guard !data.remindersEnabled else { return }
        UserDefaults.standard.set(false, forKey: mealKey)
        data.remindersEnabled = true
        data.persist()
    }

    private static func apply(_ given: RafeNoteInput, enabled: Bool) async {
        var input = given
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        // Ours, and the old fixed ones that said the same words every day.
        let mine = pending.map(\.identifier).filter { $0.hasPrefix(prefix) || $0.hasPrefix("rafe.reminder.") }
        input.busyDays = busyDays(in: pending)

        let status = await ReminderScheduler.authorizationStatus()
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers: mine)
        let allowed = status == .authorized || status == .provisional || status == .ephemeral
        guard enabled, allowed else {
            records = input.records
            return
        }
        let plans = RafeNotePlanner.plan(input)
        records = input.records + plans.map { RafeNoteRecord(line: $0.line, date: $0.fireAt) }
        for (index, plan) in plans.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            content.userInfo = ["kind": plan.isMorning ? "morning" : "meal"]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: plan.fireAt)
            try? await center.add(UNNotificationRequest(
                identifier: "\(prefix)\(index)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            ))
        }
    }

    /// Days that already have a period, weekly, fertile or trial note, so
    /// two never land on the same day. (Nursing water has its own switch.)
    private static func busyDays(in pending: [UNNotificationRequest]) -> Set<Date> {
        let others = [
            LifeStageReminderID.cycle, LifeStageReminderID.pregnancy,
            "rafe.cycle.fertileStart", TrialReminder.identifier, "rafe.seed.forecast"
        ]
        let calendar = Calendar.current
        var days: Set<Date> = []
        for request in pending where others.contains(request.identifier) {
            guard let trigger = request.trigger as? UNCalendarNotificationTrigger,
                  let next = trigger.nextTriggerDate() else { continue }
            days.insert(calendar.startOfDay(for: next))
            if trigger.repeats, let after = calendar.date(byAdding: .day, value: 7, to: next) {
                days.insert(calendar.startOfDay(for: after))
            }
        }
        return days
    }

    /// Her season on a given day, read once so the plan stays pure.
    static func season(data: RafeOnboardingData, modelContext: ModelContext) -> (Date) -> RafeNoteSeason {
        switch data.stage {
        case .pregnant: return { _ in .pregnant }
        case .breast: return { _ in .nursing }
        case .cycle:
            let repository = PersistentLifeStageRepository(modelContext: modelContext)
            let logs = repository.periodLogs()
            let settings = repository.cycleSettings()
            return { day in
                let cycle = CycleEngine.snapshot(now: day, logs: logs, settings: settings)
                // A week late or more, the dates no longer say anything.
                guard cycle.dayOfCycle <= cycle.cycleLength + 7 else { return .everyday }
                switch cycle.phase {
                case .menstrual: return .period
                case .follicular, .midCycle: return .steady
                case .luteal: return .luteal
                case nil: return .everyday
                }
            }
        default: return { _ in .everyday }
        }
    }

    /// Asks iOS the first time. False when notifications are off for Rafe.
    static func allow() async -> Bool {
        switch await ReminderScheduler.authorizationStatus() {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined: return await ReminderScheduler.requestAuthorization()
        default: return false
        }
    }

    /// Three notes that fit her now, to show what they sound like.
    static func examples(_ input: RafeNoteInput, turn: Int) -> (title: String, body: String)? {
        var context = RafeNoteContext()
        let now = Date.now
        context.season = input.season(now)
        context.knownMeals = input.habits.learned.count
        context.isMorning = input.morningNotes && (!input.mealNotes || turn % 3 == 1)
        if context.isMorning {
            context.petalsYesterday = max(input.habits.days.first?.meals ?? 3, 1)
            context.flowersThisWeek = input.habits.flowers(inWeekEnding: now)
        } else {
            guard input.mealNotes else { return nil }
            context.slot = [MealType.lunch, .dinner, .breakfast][(turn / 2) % 3]
            context.hasUsual = input.habits.usual(for: context.slot) != nil
        }
        let lines = RafeNoteBook.lines(for: context).sorted { $0.closeness > $1.closeness }
        guard !lines.isEmpty else { return nil }
        let line = lines[(turn / 2) % lines.count]
        return (line.title(context), line.body(context))
    }

    /// For trying them out: three different notes, ten seconds apart.
    /// Lock the iPhone after tapping; Rafe stays quiet while it is open.
    static func sendSamples(_ input: RafeNoteInput, turn: Int) async -> Bool {
        guard await allow() else { return false }
        let center = UNUserNotificationCenter.current()
        for index in 0..<3 {
            guard let words = examples(input, turn: turn + index) else { continue }
            let content = UNMutableNotificationContent()
            content.title = words.title
            content.body = words.body
            content.sound = .default
            try? await center.add(UNNotificationRequest(
                identifier: "rafe.sample.\(index)",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(10 + index * 10), repeats: false)
            ))
        }
        return true
    }

    static func reset() {
        task?.cancel()
        for key in [mealKey, morningKey, invitedKey, recordsKey] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
