import Foundation
final class RafeOnboardingData: ObservableObject {
    enum Stage: String, CaseIterable, Identifiable {
        case normal, cycle, pregnant, breast
        var id: String { rawValue }
        var title: String {
            switch self { case .normal: "Normal"; case .cycle: "Cycle"
                          case .pregnant: "Pregnant"; case .breast: "Breastfeeding" }
        }
        var blurb: String {
            switch self { case .normal: "Balanced everyday nutrition."
                          case .cycle: "Nutrition with cycle context."
                          case .pregnant: "Gentle, conservative support."
                          case .breast: "Nourishing support while you feed." }
        }
        var empathy: String {
            switch self {
            case .normal: "Beautiful — balance is a practice, not a perfection."
            case .cycle: "Thank you for trusting me with your rhythm."
            case .pregnant: "Two hearts, one gentle plan. I’ll be careful."
            case .breast: "You feed them; I’ll make sure you’re fed too."
            }
        }
    }
    @Published var stage: Stage? = nil
    @Published var cycleStart: Date? = nil
    @Published var week: Double = 12
    @Published var babyAge: String = "0–6 m"
    @Published var feed: String = "Breast"
    // filled in later phases, kept here as the single source of truth
    @Published var name: String = ""
    @Published var age: Double = 29
    @Published var height: Double = 165
    @Published var weight: Double = 64
    @Published var activity: Int = 0
    @Published var goal: Int? = nil

    // Settings-page storage, persisted with the onboarding snapshot.
    @Published var avatarStyle: String? = nil
    @Published var avatarData: Data? = nil {
        didSet {
            guard avatarData != oldValue else { return }
            let updated = avatarData
            Task { @MainActor in ProfileAvatarImageCache.shared.update(with: updated) }
        }
    }
    /// The picture Home and You both draw: the chosen preset, the photo, or
    /// the first preset for a user who has neither yet.
    var resolvedAvatar: ProfileAvatarChoice {
        if let raw = avatarStyle, let choice = ProfileAvatarChoice(rawValue: raw) {
            if choice == .custom && avatarData == nil { return .fallbackPreset }
            return choice
        }
        return avatarData != nil ? .custom : .fallbackPreset
    }
    var legacyWeightsForMigration: [YouLogic.WeightEntry] = []
    @Published var clinicianTarget: Int? = nil
    @Published var remindersEnabled: Bool = false
    @Published var reminderTimes: [Date] = []
    @Published var appleID: String? = nil
    @Published var addPresetType: MealType? = nil
    @Published var showAddRequested = false
    @Published var focusHomeRequested = false
    @Published var showWindowRequested = false
    @Published var focusYouRequested = false
    /// Runtime-only widget and Control Center requests: never persisted, never synced.
    @Published var addOpenCameraRequested = false
    @Published var showLogWeightRequested = false
    @Published var showTalkRequested = false

    // Live estimate math (kcal/day). Educational only — never medical advice.
    var bmr: Double { 10 * weight + 6.25 * height - 5 * age - 161 }
    var multiplier: Double { [1.2, 1.375, 1.55, 1.725][min(max(activity, 0), 3)] }
    var target: Int {
        Int(DailyTargetService.target(for: self).estimatedCalories.rounded())
    }

    var estimatedCycleDay: Int? {
        guard let s = cycleStart,
              let d = Calendar.current.dateComponents([.day], from: s, to: Date()).day
        else { return nil }
        return (d % 28) + 1
    }
    /// The phase of that day, by the same rules Home and Insights use.
    var estimatedCyclePhaseName: String? {
        guard let day = estimatedCycleDay,
              let start = Calendar.current.date(byAdding: .day, value: 1 - day, to: .now),
              let phase = CycleEngine.snapshot(
                  now: .now,
                  logs: [PeriodLogRecord(id: UUID(), startDate: start, endDate: nil)],
                  settings: CycleSettingsRecord()
              ).phase
        else { return nil }
        return LifeStageClinicalConfig.Cycle.phaseDisplayName[phase]
    }
    func fruit(for week: Int) -> String {
        let table = [(4,"poppy seed"),(8,"raspberry"),(12,"lime"),(16,"avocado"),
                     (20,"banana"),(24,"ear of corn"),(28,"eggplant"),
                     (32,"butternut squash"),(36,"romaine lettuce"),(40,"small pumpkin")]
        return table.last { week >= $0.0 }?.1 ?? "poppy seed"
    }

    private let key = "rafe.onboarding.v2.snapshot"
    func persist() {
        guard let encoded = snapshotDataForSync() else { return }
        UserDefaults.standard.set(encoded, forKey: key)
        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
    }
    func snapshotDataForSync() -> Data? {
        let snap = Snapshot(stage: stage?.rawValue ?? "normal",
                            name: name, age: age, height: height, weight: weight,
                            activity: activity, goal: goal,
                            cycleStart: cycleStart, week: week,
                            babyAge: babyAge, feed: feed,
                            avatarData: avatarData,
                            avatarStyle: avatarStyle,
                            clinicianTarget: clinicianTarget,
                            remindersEnabled: remindersEnabled,
                            reminderTimes: reminderTimes, appleID: appleID)
        return try? JSONEncoder().encode(snap)
    }
    func mergeSnapshotFromSync(_ encoded: Data) {
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: encoded) else { return }
        WeightStore.shared.importLegacyEntries((snapshot.weights ?? []).map {
            WeightRecord(id: $0.id, date: $0.date, kg: $0.kg)
        })
        UserDefaults.standard.set(encoded, forKey: key)
        restore()
    }
    func restore() {
        guard let d = UserDefaults.standard.data(forKey: key),
              var snap = try? JSONDecoder().decode(Snapshot.self, from: d) else { return }
        let restoredStage = RafeOnboardingData.Stage(rawValue: snap.stage)
        if stage != restoredStage { stage = restoredStage }
        if name != snap.name { name = snap.name }
        if age != snap.age { age = snap.age }
        if height != snap.height { height = snap.height }
        if weight != snap.weight { weight = snap.weight }
        if activity != snap.activity { activity = snap.activity }
        if goal != snap.goal { goal = snap.goal }
        if cycleStart != snap.cycleStart { cycleStart = snap.cycleStart }
        if week != snap.week { week = snap.week }
        if babyAge != snap.babyAge { babyAge = snap.babyAge }
        if feed != snap.feed { feed = snap.feed }
        if avatarData != snap.avatarData { avatarData = snap.avatarData }
        if avatarStyle != snap.avatarStyle { avatarStyle = snap.avatarStyle }
        legacyWeightsForMigration = snap.weights ?? []
        if clinicianTarget != snap.clinicianTarget { clinicianTarget = snap.clinicianTarget }
        let restoredRemindersEnabled = snap.remindersEnabled ?? false
        if remindersEnabled != restoredRemindersEnabled { remindersEnabled = restoredRemindersEnabled }
        let restoredReminderTimes = snap.reminderTimes ?? []
        if reminderTimes != restoredReminderTimes { reminderTimes = restoredReminderTimes }
        if appleID != snap.appleID { appleID = snap.appleID }
        if RafeGoalPolicy.migrateExistingGoal(in: self) {
            snap.goal = goal
            if let migrated = try? JSONEncoder().encode(snap) {
                UserDefaults.standard.set(migrated, forKey: key)
            }
        }
        let restoredAvatar = avatarData
        Task { @MainActor in ProfileAvatarImageCache.shared.update(with: restoredAvatar) }
    }
    struct Snapshot: Codable {
        var stage: String; var name: String; var age: Double; var height: Double
        var weight: Double; var activity: Int; var goal: Int?
        var cycleStart: Date?; var week: Double; var babyAge: String; var feed: String
        var avatarData: Data? = nil
        var avatarStyle: String? = nil
        var weights: [YouLogic.WeightEntry]? = nil
        var clinicianTarget: Int? = nil
        var remindersEnabled: Bool? = nil
        var reminderTimes: [Date]? = nil
        var appleID: String? = nil
    }
}