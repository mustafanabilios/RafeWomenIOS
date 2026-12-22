//
//  HabitMemory.swift
//  RafeWomen
//
//  What Rafe has learned from her own diary: the meal she usually has in
//  each slot, the meals she comes back to, when she usually eats, and which
//  days have a flower. Everything is counted from meals she logged, on this
//  iPhone, off the main thread; nothing is guessed and nothing is sent.
//

import Foundation
import Observation
import SwiftData

/// One logged meal as plain values.
struct HabitSource: Equatable {
    let id: UUID
    let title: String
    let slot: MealType
    let date: Date
    let kcal: Double
}

/// The meal she usually has in one slot, ready to log in one tap.
struct UsualMeal: Codable, Equatable, Identifiable {
    let key: String
    let title: String
    let slot: MealType
    let kcal: Int
    let count: Int
    /// The last time she logged it: the plate that is copied.
    let latestMealID: UUID
    var id: String { slot.rawValue + "|" + key }
}

/// A meal she has logged on two days or more.
struct LearnedMeal: Codable, Equatable, Identifiable {
    let key: String
    let title: String
    let kcal: Int
    let count: Int
    /// Minutes after midnight, once there is enough to tell.
    let usualMinute: Int?
    let latestMealID: UUID
    var id: String { key }
}

struct HabitDay: Codable, Equatable {
    let day: Date
    let meals: Int
}

struct HabitSnapshot: Codable, Equatable {
    var usuals: [UsualMeal] = []
    var learned: [LearnedMeal] = []
    /// Slot raw value → minutes after midnight, from the last 14 days.
    var slotMinutes: [String: Int] = [:]
    /// Days with at least one meal, newest first, the last 60 days.
    var days: [HabitDay] = []

    func usual(for slot: MealType) -> UsualMeal? { usuals.first { $0.slot == slot } }
    func minute(for slot: MealType) -> Int? { slotMinutes[slot.rawValue] }

    func meals(on date: Date, calendar: Calendar = .current) -> Int {
        let day = calendar.startOfDay(for: date)
        return days.first { $0.day == day }?.meals ?? 0
    }

    var lastLoggedDay: Date? { days.first?.day }

    /// Days with a flower in the seven days that end with `date`.
    func flowers(inWeekEnding date: Date, calendar: Calendar = .current) -> Int {
        let end = calendar.startOfDay(for: date)
        guard let start = calendar.date(byAdding: .day, value: -6, to: end) else { return 0 }
        return days.filter { $0.day >= start && $0.day <= end }.count
    }
}

/// The pure part: meals in, habits out.
enum HabitBuilder {
    static let usualWindowDays = 45
    static let timesWindowDays = 14
    static let daysKept = 60

    private struct Row {
        let source: HabitSource
        let key: String
        let day: Date
        let daysAgo: Int
        let minute: Int
    }

    static func build(
        from sources: [HabitSource],
        forgotten: Set<String> = [],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> HabitSnapshot {
        let today = calendar.startOfDay(for: now)
        let rows: [Row] = sources.compactMap { source in
            let day = calendar.startOfDay(for: source.date)
            let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            guard daysAgo >= 0 else { return nil }
            let time = calendar.dateComponents([.hour, .minute], from: source.date)
            return Row(
                source: source,
                key: RootNorm.key(source.title),
                day: day,
                daysAgo: daysAgo,
                minute: (time.hour ?? 0) * 60 + (time.minute ?? 0)
            )
        }
        let named = rows.filter { !$0.key.isEmpty && !forgotten.contains($0.key) }

        var snapshot = HabitSnapshot()
        snapshot.usuals = MealType.allCases.compactMap { usual(for: $0, in: named) }
        snapshot.learned = learned(in: named)
        for slot in [MealType.breakfast, .lunch, .dinner] {
            if let minute = usualMinute(for: slot, in: rows) {
                snapshot.slotMinutes[slot.rawValue] = minute
            }
        }
        snapshot.days = Dictionary(grouping: rows.filter { $0.daysAgo < daysKept }, by: \.day)
            .map { HabitDay(day: $0.key, meals: $0.value.count) }
            .sorted { $0.day > $1.day }
        return snapshot
    }

    /// Logged in this slot on two days or more lately. How often counts
    /// most, and a meal from this week counts more than one from last month.
    private static func usual(for slot: MealType, in rows: [Row]) -> UsualMeal? {
        let recent = rows.filter { $0.source.slot == slot && $0.daysAgo < usualWindowDays }
        let ranked: [(meal: UsualMeal, score: Double)] = Dictionary(grouping: recent, by: \.key)
            .compactMap { key, group in
                guard Set(group.map(\.day)).count >= 2,
                      let latest = group.max(by: { $0.source.date < $1.source.date }) else { return nil }
                let score = group.reduce(0.0) { $0 + 1 / (1 + Double($1.daysAgo) / 14) }
                let meal = UsualMeal(
                    key: key,
                    title: latest.source.title,
                    slot: slot,
                    kcal: Int(latest.source.kcal.rounded()),
                    count: group.count,
                    latestMealID: latest.source.id
                )
                return (meal, score)
            }
        return ranked.max { lhs, rhs in
            lhs.score == rhs.score ? lhs.meal.key > rhs.meal.key : lhs.score < rhs.score
        }?.meal
    }

    private static func learned(in rows: [Row]) -> [LearnedMeal] {
        let known: [(meal: LearnedMeal, last: Date)] = Dictionary(grouping: rows, by: \.key)
            .compactMap { key, group in
                guard Set(group.map(\.day)).count >= 2,
                      let latest = group.max(by: { $0.source.date < $1.source.date }) else { return nil }
                let minute = group.count >= 3 ? median(group.map(\.minute)).map { ($0 + 7) / 15 * 15 } : nil
                let meal = LearnedMeal(
                    key: key,
                    title: latest.source.title,
                    kcal: Int(latest.source.kcal.rounded()),
                    count: group.count,
                    usualMinute: minute,
                    latestMealID: latest.source.id
                )
                return (meal, latest.source.date)
            }
        return known
            .sorted { $0.meal.count == $1.meal.count ? $0.last > $1.last : $0.meal.count > $1.meal.count }
            .map(\.meal)
    }

    /// The middle of the times she first logged that slot, over at least
    /// three days. A meal added long after the fact doesn't count.
    private static func usualMinute(for slot: MealType, in rows: [Row]) -> Int? {
        let plausible: ClosedRange<Int>
        switch slot {
        case .breakfast: plausible = 5 * 60...12 * 60
        case .lunch: plausible = 10 * 60 + 30...17 * 60
        case .dinner: plausible = 16 * 60...23 * 60
        case .snack: return nil
        }
        let recent = rows.filter {
            $0.source.slot == slot && $0.daysAgo < timesWindowDays && plausible.contains($0.minute)
        }
        let firsts = Dictionary(grouping: recent, by: \.day).compactMap { $0.value.map(\.minute).min() }
        guard firsts.count >= 3 else { return nil }
        return median(firsts)
    }

    private static func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        return values.sorted()[values.count / 2]
    }
}

@MainActor
@Observable
final class HabitMemory {
    static let shared = HabitMemory()
    private static let cacheKey = "rafe.habits.cache"

    private(set) var snapshot = HabitSnapshot()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let kept = try? JSONDecoder().decode(HabitSnapshot.self, from: data) {
            snapshot = kept
        }
    }

    /// Reads the diary on a background context; only the finished values
    /// come back. `then` runs on the main thread once they are in place.
    func refresh(container: ModelContainer, then: @escaping @MainActor () -> Void = {}) {
        refreshTask?.cancel()
        let forgotten = Set(UserDefaults.standard.stringArray(forKey: "rafe.roots.forgotten") ?? [])
        refreshTask = Task.detached(priority: .utility) {
            let context = ModelContext(container)
            let since = Calendar.current.date(byAdding: .day, value: -365, to: .now) ?? .distantPast
            let descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> {
                $0.isPantryTemplate == false && $0.createdAt >= since
            })
            guard let meals = try? context.fetch(descriptor), !Task.isCancelled else { return }
            let sources = meals.map {
                HabitSource(id: $0.id, title: $0.title, slot: $0.mealType, date: $0.createdAt, kcal: $0.calories)
            }
            let built = HabitBuilder.build(from: sources, forgotten: forgotten)
            let cache = try? JSONEncoder().encode(built)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                let memory = HabitMemory.shared
                if memory.snapshot != built {
                    memory.snapshot = built
                    UserDefaults.standard.set(cache, forKey: HabitMemory.cacheKey)
                }
                then()
            }
        }
    }

    func clear() {
        refreshTask?.cancel()
        snapshot = HabitSnapshot()
        UserDefaults.standard.removeObject(forKey: Self.cacheKey)
    }
}

/// The same number for the same day and word, on every run (Swift's own
/// hash changes at each launch).
enum RafeDice {
    static func roll(_ day: Int, _ salt: String) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(day)|\(salt)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        hash ^= hash >> 33
        hash = hash &* 0xff51_afd7_ed55_8ccd
        hash ^= hash >> 33
        return Int(hash % 1_000_000)
    }

    static func dayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        calendar.ordinality(of: .day, in: .era, for: date) ?? 0
    }
}
