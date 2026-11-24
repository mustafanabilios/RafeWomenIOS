//
//  GrowthPlantStore.swift
//  RafeWomen
//
//  The first-meal plant: one stored planted date, one stored first-meal
//  name, and a stage that only ever moves forward with time.
//
//  Nothing here reads calories and nothing here writes a meal. The plant
//  is a quiet memory of the first plate, kept in UserDefaults under
//  `rafe.growth.*`, so no @Model gains a field and CloudKit is untouched.
//

import Foundation
import Observation

/// How far the first-meal plant has grown. Chosen from elapsed time only,
/// so deleting meals can never shrink it.
enum GrowthPlantStage: Int, Comparable, CaseIterable, Identifiable {
    case seed = 0
    case sprout = 1
    case seedling = 2
    case sapling = 3
    case tree = 4

    var id: Int { rawValue }

    static func < (lhs: GrowthPlantStage, rhs: GrowthPlantStage) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Days since the first meal at which each stage begins, newest first.
    private static let thresholds: [(stage: GrowthPlantStage, days: Int)] = [
        (.tree, 364),      // 52 weeks
        (.sapling, 91),    // 13 weeks
        (.seedling, 30),   // ~4 weeks
        (.sprout, 7)       // 1 week
    ]

    static func stage(daysSincePlanting days: Int) -> GrowthPlantStage {
        thresholds.first { days >= $0.days }?.stage ?? .seed
    }

    /// The plant's own word, used in the VoiceOver label: "Your seed…".
    var noun: String {
        switch self {
        case .seed: return "seed"
        case .sprout: return "sprout"
        case .seedling: return "seedling"
        case .sapling: return "sapling"
        case .tree: return "tree"
        }
    }
}

/// Owns the planted date and nothing else. Views hand it the meals they
/// already have in memory, so there is no fetch of its own and no timer.
@Observable
final class GrowthPlantStore {
    static let shared = GrowthPlantStore()

    enum Key {
        static let plantedAt = "rafe.growth.plantedAt"
        static let firstMealTitle = "rafe.growth.firstMealTitle"
        static let dropPlayed = "rafe.growth.dropPlayed"
        /// Read by the Appearance sheet and by the summary card.
        static let enabled = "rafe.growth.enabled"
    }

    private(set) var plantedAt: Date?
    private(set) var firstMealTitle: String = ""
    private(set) var stage: GrowthPlantStage = .seed
    private(set) var daysSincePlanting: Int = 0

    /// True for the single drop that follows a first meal logged while the
    /// user was watching an empty journal. Kept in memory only: a relaunch
    /// can never replay it.
    private(set) var pendingDrop = false
    private(set) var toastVisible = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var sawEmptyJournal = false
    @ObservationIgnored private var hideToastTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let stored = defaults.object(forKey: Key.plantedAt) as? Date {
            plantedAt = stored
        }
        firstMealTitle = defaults.string(forKey: Key.firstMealTitle) ?? ""
        refresh()
    }

    // MARK: - Reading

    var isPlanted: Bool { plantedAt != nil }

    /// "Planted Nov 19" — the card title and the share image caption.
    var plantedText: String {
        guard let plantedAt else { return "" }
        return "Planted " + plantedAt.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Just planted", "1 week old", "52 weeks old", "2 years old".
    var ageText: String {
        let days = max(daysSincePlanting, 0)
        if days <= 0 { return "Just planted" }
        if days < 7 { return days == 1 ? "1 day old" : "\(days) days old" }
        let weeks = days / 7
        if weeks <= 52 { return weeks == 1 ? "1 week old" : "\(weeks) weeks old" }
        let years = days / 365
        return years <= 1 ? "1 year old" : "\(years) years old"
    }

    var accessibilityLabelText: String {
        guard let plantedAt else { return "Your \(stage.noun)" }
        let date = plantedAt.formatted(.dateTime.month(.wide).day())
        return "Your \(stage.noun), planted \(date). Open card."
    }

    // MARK: - Planting

    /// Call when the card appears and whenever the journal changes.
    ///
    /// Someone who already had meals when this shipped is planted silently
    /// from their earliest real meal. The drop plays only when this store
    /// watched the journal stay empty and the first meal then arrived.
    func sync(meals: [Meal], now: Date = .now) {
        refresh(now: now)
        guard plantedAt == nil else { return }

        guard let first = Self.earliestRealMeal(in: meals) else {
            sawEmptyJournal = true
            return
        }

        // The drop belongs to a meal logged just now, not to a journal that
        // merely read as empty for a frame while its query settled.
        let justLogged = now.timeIntervalSince(first.createdAt) < 60
        let shouldDrop = sawEmptyJournal && justLogged && !defaults.bool(forKey: Key.dropPlayed)
        plant(at: first.createdAt, title: first.title, playDrop: shouldDrop, now: now)
    }

    /// Re-reads the planted date after iCloud restored `rafe.growth.*`.
    func reloadFromDefaults(now: Date = .now) {
        plantedAt = defaults.object(forKey: Key.plantedAt) as? Date
        firstMealTitle = defaults.string(forKey: Key.firstMealTitle) ?? ""
        refresh(now: now)
    }

    /// Forward-only: recomputes the stage and the age from the clock.
    func refresh(now: Date = .now) {
        guard let plantedAt else {
            stage = .seed
            daysSincePlanting = 0
            return
        }
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: plantedAt)
        let to = calendar.startOfDay(for: now)
        let days = max(0, calendar.dateComponents([.day], from: from, to: to).day ?? 0)
        daysSincePlanting = days
        stage = GrowthPlantStage.stage(daysSincePlanting: days)
    }

    /// The seed has reached the soil: show the toast, retire the drop.
    func completeDrop() {
        guard pendingDrop else { return }
        pendingDrop = false
        toastVisible = true
        hideToastTask?.cancel()
        hideToastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.toastVisible = false
        }
    }

    private func plant(at date: Date, title: String, playDrop: Bool, now: Date) {
        plantedAt = date
        firstMealTitle = title
        defaults.set(date, forKey: Key.plantedAt)
        defaults.set(title, forKey: Key.firstMealTitle)
        refresh(now: now)
        guard playDrop else { return }
        defaults.set(true, forKey: Key.dropPlayed)
        pendingDrop = true
    }

    /// Pantry templates are stored with `createdAt == .distantPast`; neither
    /// they nor anything else dated that far back may plant a seed.
    private static func earliestRealMeal(in meals: [Meal]) -> Meal? {
        meals
            .filter { !$0.isPantryTemplate && $0.createdAt != .distantPast }
            .min { $0.createdAt < $1.createdAt }
    }

    // MARK: - Previews

    /// An isolated store for previews: it writes to its own suite so the
    /// real `rafe.growth.*` values are never touched.
    static func previewStore(daysAgo: Int, title: String = "Greek yogurt and berries") -> GrowthPlantStore {
        let suite = "rafe.growth.preview.\(daysAgo)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.set(Date().addingTimeInterval(-Double(daysAgo) * 86_400), forKey: Key.plantedAt)
        defaults.set(title, forKey: Key.firstMealTitle)
        defaults.set(true, forKey: Key.dropPlayed)
        return GrowthPlantStore(defaults: defaults)
    }
}
