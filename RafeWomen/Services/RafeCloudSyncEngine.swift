import CryptoKit
import Foundation
import Observation
import SwiftData

/// Pause-gated, private iCloud Drive sync for Rafe's local SwiftData store.
/// Disabling sync stops reads and writes; it never deletes the iCloud copy.
@MainActor
@Observable
final class RafeCloudSyncEngine {
    static let shared = RafeCloudSyncEngine()

    private static let digestKey = "rafe.cloudSync.localDigests.v1"
    private static let dateKey = "rafe.cloudSync.localDates.v1"

    private var modelContainer: ModelContainer?
    private weak var settingsData: RafeOnboardingData?
    private var saveObserver: NSObjectProtocol?
    private var saveDebounceTask: Task<Void, Never>?
    private var isApplyingRemote = false
    /// Set only by `restoreFromCloud()`: for every record iCloud already
    /// has, the iCloud copy wins over a fresh install's defaults.
    private var preferRemoteOnce = false
    /// A meal from iCloud was inserted (not just updated) in this pass.
    private var insertedRemoteMeal = false
    private var localDigests: [String: String] = UserDefaults.standard.dictionary(forKey: digestKey) as? [String: String] ?? [:]
    private var localDates: [String: Double] = UserDefaults.standard.dictionary(forKey: dateKey) as? [String: Double] ?? [:]

    private(set) var status = "Sync is ready."
    private(set) var isSyncing = false

    private init() {}

    func start(container: ModelContainer, settingsData: RafeOnboardingData) {
        modelContainer = container
        self.settingsData = settingsData
        if saveObserver == nil {
            saveObserver = NotificationCenter.default.addObserver(
                forName: ModelContext.didSave,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.scheduleSyncAfterLocalSave()
                }
            }
        }
        if SyncPref.enabled { startMonitoring() }
    }

    func setEnabled(_ enabled: Bool) {
        if !enabled {
            RafeICloudDriveStore.shared.stopMonitoring()
            status = "Paused — your iCloud copy is kept."
        } else {
            status = "Sync will resume shortly."
            if modelContainer != nil { startMonitoring() }
            Task { await syncNow() }
        }
    }

    func pauseForLocalDataReset() {
        SyncPref.enabled = false
        saveDebounceTask?.cancel()
        saveDebounceTask = nil
        RafeICloudDriveStore.shared.stopMonitoring()
        localDigests.removeAll()
        localDates.removeAll()
        saveSyncMetadata()
        status = "Paused — your iCloud copy is kept."
    }

    func deleteAllCloudData() async throws {
        guard !isSyncing else {
            throw NSError(domain: "RafeCloudSyncEngine", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "iCloud sync is already running. Try again shortly."])
        }

        let syncWasEnabled = SyncPref.enabled
        SyncPref.enabled = false
        isSyncing = true
        RafeICloudDriveStore.shared.stopMonitoring()
        status = "Removing your private iCloud data…"
        defer { isSyncing = false }

        do {
            try await RafeICloudDriveStore.shared.deleteAllFiles()
            localDigests.removeAll()
            localDates.removeAll()
            saveSyncMetadata()
            ReturningUser.clearCloudMarker()
            status = "Your private iCloud data was deleted."
        } catch {
            if syncWasEnabled {
                SyncPref.enabled = true
                startMonitoring()
            }
            status = "Could not delete your iCloud data."
            throw error
        }
    }

    /// Returning user on a fresh install: pull everything from iCloud and let
    /// the iCloud copy win for every record it already has (profile,
    /// settings, preferences), so nothing from the new install overwrites it.
    func restoreFromCloud() async {
        preferRemoteOnce = true
        defer { preferRemoteOnce = false }
        await syncNow()
    }

    func syncNow() async {
        guard SyncPref.enabled, AuthService.shared.isSignedIn,
              let modelContainer, !isSyncing else {
            if !SyncPref.enabled { status = "Paused — your iCloud copy is kept." }
            return
        }

        let signpost = RafePerf.begin("CloudSync.syncNow")
        defer { RafePerf.end("CloudSync.syncNow", signpost) }
        isSyncing = true
        insertedRemoteMeal = false
        defer {
            isApplyingRemote = false
            isSyncing = false
        }

        do {
            guard await RafeICloudDriveStore.shared.isAvailable else {
                status = "iCloud Drive is not available right now."
                return
            }
            guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }

            let files = try await readCloudFiles()
            guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }

            let deviceID = await RafeICloudDriveStore.shared.myDeviceID()
            var latestByKey: [String: DriveSyncEntry] = [:]
            var sourceDeviceByKey: [String: String] = [:]
            for file in files {
                for (key, entry) in file.entries where key == entry.key {
                    guard let current = latestByKey[key] else {
                        latestByKey[key] = entry
                        sourceDeviceByKey[key] = file.deviceID
                        continue
                    }
                    if entry.modifiedAt > current.modifiedAt
                        || (entry.modifiedAt == current.modifiedAt
                            && file.deviceID > (sourceDeviceByKey[key] ?? "")) {
                        latestByKey[key] = entry
                        sourceDeviceByKey[key] = file.deviceID
                    }
                }
            }

            let context = ModelContext(modelContainer)
            let localItems = try collectLocalItems(context: context)
            let localKeys = Set(localItems.map(\.key))
            var mergedEntries = latestByKey
            var mealsChanged = false
            var profileChanged = false
            isApplyingRemote = true

            for item in localItems {
                let digest = Self.digest(item.payload)
                let previousDigest = localDigests[item.key]
                let iCloudWins = preferRemoteOnce && latestByKey[item.key] != nil
                if previousDigest != digest, !iCloudWins {
                    let modifiedAt = Date.now
                    localDigests[item.key] = digest
                    localDates[item.key] = modifiedAt.timeIntervalSince1970
                    mergedEntries[item.key] = DriveSyncEntry(
                        kind: item.kind, id: item.id, payload: item.payload,
                        modifiedAt: modifiedAt, deleted: false
                    )
                    continue
                }

                let localDate = Date(timeIntervalSince1970: localDates[item.key] ?? 0)
                guard let remote = latestByKey[item.key] else {
                    if localDates[item.key] == nil {
                        localDates[item.key] = Date.now.timeIntervalSince1970
                    }
                    mergedEntries[item.key] = DriveSyncEntry(
                        kind: item.kind, id: item.id, payload: item.payload,
                        modifiedAt: Date(timeIntervalSince1970: localDates[item.key] ?? Date.now.timeIntervalSince1970),
                        deleted: false
                    )
                    continue
                }

                if remote.deleted {
                    if localDate > remote.modifiedAt {
                        mergedEntries[item.key] = DriveSyncEntry(
                            kind: item.kind, id: item.id, payload: item.payload,
                            modifiedAt: localDate, deleted: false
                        )
                    } else {
                        try applyTombstone(kind: item.kind, id: item.id, context: context)
                        if item.kind == "meal" { mealsChanged = true }
                        if Self.isProfileKind(item.kind) { profileChanged = true }
                        localDigests.removeValue(forKey: item.key)
                        localDates.removeValue(forKey: item.key)
                        mergedEntries[item.key] = remote
                    }
                    continue
                }

                guard let remotePayload = remote.payload else { continue }
                if Self.digest(remotePayload) == digest {
                    localDates[item.key] = max(localDates[item.key] ?? 0, remote.modifiedAt.timeIntervalSince1970)
                    mergedEntries[item.key] = remote
                } else if localDate > remote.modifiedAt {
                    mergedEntries[item.key] = DriveSyncEntry(
                        kind: item.kind, id: item.id, payload: item.payload,
                        modifiedAt: localDate, deleted: false
                    )
                } else {
                    try apply(item: SyncItem(kind: item.kind, id: item.id, payload: remotePayload), context: context)
                    if item.kind == "meal" { mealsChanged = true }
                    if Self.isProfileKind(item.kind) { profileChanged = true }
                    localDigests[item.key] = Self.digest(remotePayload)
                    localDates[item.key] = remote.modifiedAt.timeIntervalSince1970
                    mergedEntries[item.key] = remote
                }
            }

            for key in Array(localDigests.keys) where !localKeys.contains(key) {
                let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
                guard SyncPref.enabled, parts.count == 2, parts[0] != "settings", parts[0] != "prefs" else { continue }
                if let remote = latestByKey[key], remote.deleted {
                    localDigests.removeValue(forKey: key)
                    localDates.removeValue(forKey: key)
                    mergedEntries[key] = remote
                } else {
                    let tombstone = DriveSyncEntry(
                        kind: parts[0], id: parts[1], payload: nil,
                        modifiedAt: .now, deleted: true
                    )
                    mergedEntries[key] = tombstone
                    localDigests.removeValue(forKey: key)
                    localDates.removeValue(forKey: key)
                }
            }

            for (key, remote) in mergedEntries where !localKeys.contains(key) {
                let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { continue }
                if remote.deleted {
                    localDigests.removeValue(forKey: key)
                    localDates.removeValue(forKey: key)
                    continue
                }
                guard localDigests[key] == nil, let payload = remote.payload else { continue }
                try apply(item: SyncItem(kind: parts[0], id: parts[1], payload: payload), context: context)
                if parts[0] == "meal" { mealsChanged = true }
                if Self.isProfileKind(parts[0]) { profileChanged = true }
                localDigests[key] = Self.digest(payload)
                localDates[key] = remote.modifiedAt.timeIntervalSince1970
            }

            guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }
            if context.hasChanges {
                let signpost = RafePerf.begin("CloudSync.saveLocalChanges")
                defer { RafePerf.end("CloudSync.saveLocalChanges", signpost) }
                try context.save()
            }
            if insertedRemoteMeal {
                rebuildHistoryDerivedState(context: context)
            }
            if (try? context.fetch(FetchDescriptor<WomanProfile>()))?.contains(where: \.isOnboardingComplete) == true {
                ReturningUser.markOnboardedInCloud(appleUserID: AuthService.shared.session?.appleUserID)
            }

            let ownFile = files.first(where: { $0.deviceID == deviceID })
            if ownFile?.entries != mergedEntries {
                let file = DriveSyncFile(deviceID: deviceID, updatedAt: .now, entries: mergedEntries)
                try await writeCloudFile(file)
            }

            if mealsChanged {
                NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
            }
            if profileChanged {
                NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
            }
            saveSyncMetadata()
            status = "Synced privately with iCloud."
        } catch {
            status = "iCloud sync will retry when available."
        }
    }

    private func readCloudFiles() async throws -> [DriveSyncFile] {
        let signpost = RafePerf.begin("CloudSync.readFiles")
        defer { RafePerf.end("CloudSync.readFiles", signpost) }
        return try await RafeICloudDriveStore.shared.readAllFiles()
    }

    private func writeCloudFile(_ file: DriveSyncFile) async throws {
        let signpost = RafePerf.begin("CloudSync.writeFile")
        defer { RafePerf.end("CloudSync.writeFile", signpost) }
        try await RafeICloudDriveStore.shared.writeMyFile(file)
    }

    private func startMonitoring() {
        RafeICloudDriveStore.shared.startMonitoring { [weak self] in
            Task { @MainActor [weak self] in
                await self?.syncNow()
            }
        }
    }

    private func scheduleSyncAfterLocalSave() {
        guard SyncPref.enabled, !isApplyingRemote else { return }
        saveDebounceTask?.cancel()
        saveDebounceTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(3)) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            self.saveDebounceTask = nil
            await self.syncNow()
        }
    }

    private func saveSyncMetadata() {
        let defaults = UserDefaults.standard
        let storedDigests = defaults.dictionary(forKey: Self.digestKey) as? [String: String] ?? [:]
        if storedDigests != localDigests {
            defaults.set(localDigests, forKey: Self.digestKey)
        }
        let storedDates = defaults.dictionary(forKey: Self.dateKey) as? [String: Double] ?? [:]
        if storedDates != localDates {
            defaults.set(localDates, forKey: Self.dateKey)
        }
    }

    /// Levels and the first-meal plant live in UserDefaults; rebuild them
    /// from the journal after iCloud brought meals this install never saw.
    private func rebuildHistoryDerivedState(context: ModelContext) {
        guard let meals = try? context.fetch(FetchDescriptor<Meal>()) else { return }
        UserDefaults.standard.set(false, forKey: "rafe.levels.backfillDone")
        LevelStore.shared.backfillIfNeeded(meals: meals)

        guard let earliestMeal = meals
            .filter({ !$0.isPantryTemplate && $0.createdAt != .distantPast })
            .min(by: { $0.createdAt < $1.createdAt }) else { return }
        let defaults = UserDefaults.standard
        let plantedAtKey = GrowthPlantStore.Key.plantedAt
        if let plantedAt = defaults.object(forKey: plantedAtKey) as? Date,
           plantedAt <= earliestMeal.createdAt { return }
        defaults.set(earliestMeal.createdAt, forKey: plantedAtKey)
        defaults.set(earliestMeal.title, forKey: GrowthPlantStore.Key.firstMealTitle)
        GrowthPlantStore.shared.reloadFromDefaults()
    }

    private static func isProfileKind(_ kind: String) -> Bool {
        ["profile", "settings", "weightHistory", "weight", "period", "cycleSettings", "pregnancySettings", "nursingSettings"].contains(kind)
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }


    private func collectLocalItems(context: ModelContext) throws -> [SyncItem] {
        let signpost = RafePerf.begin("CloudSync.collectLocalItems")
        defer { RafePerf.end("CloudSync.collectLocalItems", signpost) }
        var items: [SyncItem] = []
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        func append<T: Encodable>(_ kind: String, _ id: String, _ value: T) throws {
            items.append(SyncItem(kind: kind, id: id, payload: try encoder.encode(value)))
        }

        for model in try context.fetch(FetchDescriptor<WomanProfile>()) {
            try append("profile", model.id.uuidString, ProfileSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<Meal>()) {
            try append("meal", model.id.uuidString, MealSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<DailyTargetRecord>()) {
            try append("target", model.id.uuidString, TargetSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<WaterLog>()) {
            try append("water", model.id.uuidString, WaterSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<MealReminder>()) {
            try append("reminder", model.id.uuidString, ReminderSyncValue(model))
        }
        try append("weightHistory", "primary", WeightStore.shared.syncSnapshot)
        let cycleSettings = try context.fetch(FetchDescriptor<CycleSettings>())
        let healthSyncOn = cycleSettings.contains(where: \.healthSyncOn)
        if !healthSyncOn {
            for model in try context.fetch(FetchDescriptor<PeriodLog>()) where model.source != "health" {
                try append("period", model.id.uuidString, PeriodSyncValue(model))
            }
        }
        for model in cycleSettings {
            try append("cycleSettings", model.id.uuidString, CycleSettingsSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<PregnancySettings>()) {
            try append("pregnancySettings", model.id.uuidString, PregnancySettingsSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<NursingSettings>()) {
            try append("nursingSettings", model.id.uuidString, NursingSettingsSyncValue(model))
        }
        for model in try context.fetch(FetchDescriptor<DailyFlag>()) {
            try append("dailyFlag", model.id.uuidString, DailyFlagSyncValue(model))
        }
        if let settingsData, let payload = settingsData.snapshotDataForSync() {
            items.append(SyncItem(kind: "settings", id: "onboarding-v2", payload: payload))
        }
        if let payload = SyncedPreferences.snapshotData() {
            items.append(SyncItem(kind: "prefs", id: "app-v1", payload: payload))
        }
        return items
    }

    private func apply(item: SyncItem, context: ModelContext) throws {
        guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }
        let decoder = JSONDecoder()
        switch item.kind {
        case "profile":
            let value = try decoder.decode(ProfileSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<WomanProfile>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "meal":
            let value = try decoder.decode(MealSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<Meal>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else {
                context.insert(value.makeModel())
                insertedRemoteMeal = true
            }
        case "target":
            let value = try decoder.decode(TargetSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<DailyTargetRecord>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "water":
            let value = try decoder.decode(WaterSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<WaterLog>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "reminder":
            let value = try decoder.decode(ReminderSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<MealReminder>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "weight":
            let value = try decoder.decode(WeightSyncValue.self, from: item.payload)
            WeightStore.shared.importLegacyEntries([
                WeightRecord(id: value.id, date: value.date, kg: value.weight)
            ])
            try updateCurrentWeightFromStore(context: context)
        case "weightHistory":
            let snapshot = try decoder.decode(WeightHistorySnapshot.self, from: item.payload)
            WeightStore.shared.mergeSyncedSnapshot(snapshot)
            try updateCurrentWeightFromStore(context: context)
        case "period":
            let value = try decoder.decode(PeriodSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<PeriodLog>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "cycleSettings":
            let value = try decoder.decode(CycleSettingsSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<CycleSettings>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "pregnancySettings":
            let value = try decoder.decode(PregnancySettingsSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<PregnancySettings>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "nursingSettings":
            let value = try decoder.decode(NursingSettingsSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<NursingSettings>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "dailyFlag":
            let value = try decoder.decode(DailyFlagSyncValue.self, from: item.payload)
            let models = try context.fetch(FetchDescriptor<DailyFlag>())
            if let model = models.first(where: { $0.id == value.id }) { value.apply(to: model) }
            else { context.insert(value.makeModel()) }
        case "prefs":
            SyncedPreferences.apply(item.payload)
        case "settings":
            settingsData?.mergeSnapshotFromSync(item.payload)
        default:
            break
        }
    }

    private func applyTombstone(kind: String, id: String, context: ModelContext) throws {
        guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }
        let uuid = UUID(uuidString: id)
        switch kind {
        case "weightHistory":
            WeightStore.shared.clear()
        case "profile":
            if let uuid, let value = try context.fetch(FetchDescriptor<WomanProfile>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "meal":
            if let uuid, let value = try context.fetch(FetchDescriptor<Meal>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "target":
            if let uuid, let value = try context.fetch(FetchDescriptor<DailyTargetRecord>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "water":
            if let uuid, let value = try context.fetch(FetchDescriptor<WaterLog>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "reminder":
            if let uuid, let value = try context.fetch(FetchDescriptor<MealReminder>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "period":
            if let uuid, let value = try context.fetch(FetchDescriptor<PeriodLog>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "cycleSettings":
            if let uuid, let value = try context.fetch(FetchDescriptor<CycleSettings>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "pregnancySettings":
            if let uuid, let value = try context.fetch(FetchDescriptor<PregnancySettings>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "nursingSettings":
            if let uuid, let value = try context.fetch(FetchDescriptor<NursingSettings>()).first(where: { $0.id == uuid }) { context.delete(value) }
        case "dailyFlag":
            if let uuid, let value = try context.fetch(FetchDescriptor<DailyFlag>()).first(where: { $0.id == uuid }) { context.delete(value) }
        default:
            break
        }
    }

    private func updateCurrentWeightFromStore(context: ModelContext) throws {
        guard let latest = WeightStore.shared.entries.last else { return }
        settingsData?.weight = latest.kg
        settingsData?.persist()
        let profiles = try context.fetch(FetchDescriptor<WomanProfile>())
        if let profile = profiles.max(by: { $0.updatedAt < $1.updatedAt }) {
            profile.currentWeightKilograms = latest.kg
            profile.updatedAt = .now
        }
    }

}

private struct SyncItem {
    let kind: String
    let id: String
    let payload: Data
    var key: String { "\(kind)|\(id)" }
}

private struct ProfileSyncValue: Codable {
    var id: UUID; var createdAt: Date; var updatedAt: Date; var stage: String
    var age: Int; var height: Double; var weight: Double; var activity: String; var goal: String
    var cycleLength: Int?; var periodStart: Date?; var pregnancyWeek: Int?; var babyAge: Int?
    var breastfeeding: String?; var clinicianTarget: Double?; var onboardingComplete: Bool; var explanationSeen: Bool
    init(_ model: WomanProfile) {
        id = model.id; createdAt = model.createdAt; updatedAt = model.updatedAt
        stage = model.activeLifeStage.rawValue; age = model.age; height = model.heightCentimeters
        weight = model.currentWeightKilograms; activity = model.activityLevel.rawValue
        goal = model.nutritionGoal.rawValue; cycleLength = model.cycleLengthDays
        periodStart = model.lastPeriodStartDate; pregnancyWeek = model.pregnancyWeek; babyAge = model.babyAgeMonths
        breastfeeding = model.breastfeedingMode?.rawValue; clinicianTarget = model.clinicianProvidedTarget
        onboardingComplete = model.isOnboardingComplete; explanationSeen = model.hasSeenTargetExplanation
    }
    func makeModel() -> WomanProfile {
        WomanProfile(id: id, createdAt: createdAt, updatedAt: updatedAt,
                     activeLifeStage: LifeStage(rawValue: stage) ?? .normal, age: age,
                     heightCentimeters: height, currentWeightKilograms: weight,
                     activityLevel: ActivityLevel(rawValue: activity) ?? .lightlyActive,
                     nutritionGoal: NutritionGoal(rawValue: goal) ?? .maintainHealth,
                     cycleLengthDays: cycleLength, lastPeriodStartDate: periodStart,
                     pregnancyWeek: pregnancyWeek, babyAgeMonths: babyAge,
                     breastfeedingMode: breastfeeding.flatMap(BreastfeedingMode.init(rawValue:)),
                     clinicianProvidedTarget: clinicianTarget,
                     isOnboardingComplete: onboardingComplete, hasSeenTargetExplanation: explanationSeen)
    }
    func apply(to model: WomanProfile) {
        model.createdAt = createdAt; model.updatedAt = updatedAt
        model.activeLifeStage = LifeStage(rawValue: stage) ?? .normal; model.age = age
        model.heightCentimeters = height; model.currentWeightKilograms = weight
        model.activityLevel = ActivityLevel(rawValue: activity) ?? .lightlyActive
        model.nutritionGoal = NutritionGoal(rawValue: goal) ?? .maintainHealth
        model.cycleLengthDays = cycleLength; model.lastPeriodStartDate = periodStart
        model.pregnancyWeek = pregnancyWeek; model.babyAgeMonths = babyAge
        model.breastfeedingMode = breastfeeding.flatMap(BreastfeedingMode.init(rawValue:))
        model.clinicianProvidedTarget = clinicianTarget
        model.isOnboardingComplete = onboardingComplete; model.hasSeenTargetExplanation = explanationSeen
    }
}

private struct MealSyncValue: Codable {
    var id: UUID; var createdAt: Date; var mealType: String; var title: String; var calories: Double
    var protein: Double; var carbohydrates: Double; var fat: Double; var fiber: Double?
    var source: String; var imageLocalIdentifier: String?; var analysisStatus: String
    var edited: Bool; var notes: String?
    var isPantryTemplate: Bool?; var pantrySlotCounted: Bool?; var pantrySavedAt: Date?
    var servingMultiplier: Double?
    /// Optional so records written before breakdowns existed still decode.
    var breakdownData: Data?
    init(_ model: Meal) {
        id = model.id; createdAt = model.createdAt; mealType = model.mealType.rawValue; title = model.title
        calories = model.calories; protein = model.proteinGrams; carbohydrates = model.carbohydrateGrams
        fat = model.fatGrams; fiber = model.fiberGrams; source = model.source.rawValue
        imageLocalIdentifier = model.imageLocalIdentifier; analysisStatus = model.analysisStatus.rawValue
        edited = model.userEditedAfterAnalysis; notes = model.notes
        isPantryTemplate = model.isPantryTemplate; pantrySlotCounted = model.pantrySlotCounted
        pantrySavedAt = model.pantrySavedAt
        servingMultiplier = model.servingMultiplier
        breakdownData = model.breakdownData
    }
    func makeModel() -> Meal {
        Meal(id: id, createdAt: createdAt, mealType: MealType(rawValue: mealType) ?? .breakfast,
             title: title, calories: calories, proteinGrams: protein, carbohydrateGrams: carbohydrates,
             fatGrams: fat, fiberGrams: fiber, source: MealSource(rawValue: source) ?? .manual,
             imageLocalIdentifier: imageLocalIdentifier,
             analysisStatus: AnalysisStatus(rawValue: analysisStatus) ?? .notAnalyzed,
             userEditedAfterAnalysis: edited, notes: notes,
             isPantryTemplate: isPantryTemplate ?? false, pantrySlotCounted: pantrySlotCounted ?? false,
             pantrySavedAt: pantrySavedAt, servingMultiplier: servingMultiplier ?? 1,
             breakdownData: breakdownData)
    }
    func apply(to model: Meal) {
        model.createdAt = createdAt; model.mealType = MealType(rawValue: mealType) ?? .breakfast
        model.title = title; model.calories = calories; model.proteinGrams = protein
        model.carbohydrateGrams = carbohydrates; model.fatGrams = fat; model.fiberGrams = fiber
        model.source = MealSource(rawValue: source) ?? .manual; model.imageLocalIdentifier = imageLocalIdentifier
        model.analysisStatus = AnalysisStatus(rawValue: analysisStatus) ?? .notAnalyzed
        model.userEditedAfterAnalysis = edited; model.notes = notes
        model.isPantryTemplate = isPantryTemplate ?? false
        model.pantrySlotCounted = pantrySlotCounted ?? false
        model.pantrySavedAt = pantrySavedAt
        if let servingMultiplier { model.servingMultiplier = servingMultiplier }
        // A record from an older build has no breakdown; keep what this device has.
        if let breakdownData { model.breakdownData = breakdownData }
    }
}

private struct TargetSyncValue: Codable {
    var id: UUID; var date: Date; var calories: Double; var minimum: Double?; var protein: Double
    var carbohydrates: Double; var fat: Double; var stage: String; var explanation: String
    var educational: Bool; var version: String
    init(_ model: DailyTargetRecord) {
        id = model.id; date = model.date; calories = model.estimatedCalories; minimum = model.minimumCalories
        protein = model.proteinTargetGrams; carbohydrates = model.carbohydrateTargetGrams
        fat = model.fatTargetGrams; stage = model.activeLifeStage.rawValue; explanation = model.explanation
        educational = model.isEducationalEstimate; version = model.calculationVersion
    }
    func makeModel() -> DailyTargetRecord {
        let target = DailyTarget(date: date, estimatedCalories: calories, minimumCalories: minimum,
                                 proteinTargetGrams: protein, carbohydrateTargetGrams: carbohydrates,
                                 fatTargetGrams: fat, activeLifeStage: LifeStage(rawValue: stage) ?? .normal,
                                 explanation: explanation, isEducationalEstimate: educational,
                                 calculationVersion: version)
        let model = DailyTargetRecord(target: target); model.id = id; return model
    }
    func apply(to model: DailyTargetRecord) { model.apply(DailyTarget(
        date: date, estimatedCalories: calories, minimumCalories: minimum,
        proteinTargetGrams: protein, carbohydrateTargetGrams: carbohydrates,
        fatTargetGrams: fat, activeLifeStage: LifeStage(rawValue: stage) ?? .normal,
        explanation: explanation, isEducationalEstimate: educational, calculationVersion: version)) }
}

private struct WaterSyncValue: Codable {
    var id: UUID; var amount: Double; var loggedAt: Date
    init(_ model: WaterLog) { id = model.id; amount = model.amountMilliliters; loggedAt = model.loggedAt }
    func makeModel() -> WaterLog { let model = WaterLog(amountMilliliters: amount, loggedAt: loggedAt); model.id = id; return model }
    func apply(to model: WaterLog) { model.amountMilliliters = amount; model.loggedAt = loggedAt }
}

private struct ReminderSyncValue: Codable {
    var id: UUID; var title: String; var icon: String; var accent: String; var hour: Int; var minute: Int
    var enabled: Bool; var builtIn: Bool; var order: Int
    init(_ model: MealReminder) {
        id = model.id; title = model.title; icon = model.iconName; accent = model.accentRaw
        hour = model.hour; minute = model.minute; enabled = model.isEnabled; builtIn = model.isBuiltIn; order = model.sortOrder
    }
    func makeModel() -> MealReminder {
        let model = MealReminder(id: id, title: title, iconName: icon,
                                 accent: MealReminder.Accent(rawValue: accent) ?? .sage,
                                 hour: hour, minute: minute, isEnabled: enabled, isBuiltIn: builtIn, sortOrder: order)
        return model
    }
    func apply(to model: MealReminder) {
        model.title = title; model.iconName = icon; model.accentRaw = accent; model.hour = hour; model.minute = minute
        model.isEnabled = enabled; model.isBuiltIn = builtIn; model.sortOrder = order
    }
}

private struct WeightSyncValue: Codable {
    var id: UUID
    var weight: Double
    var date: Date
}

private struct PeriodSyncValue: Codable {
    var id: UUID; var start: Date; var end: Date?
    init(_ model: PeriodLog) { id = model.id; start = model.startDate; end = model.endDate }
    func makeModel() -> PeriodLog { let model = PeriodLog(startDate: start, endDate: end); model.id = id; return model }
    func apply(to model: PeriodLog) { model.startDate = start; model.endDate = end }
}

private struct CycleSettingsSyncValue: Codable {
    var id: UUID; var cycleLength: Int; var periodLength: Int; var reminders: Bool; var healthSync: Bool
    init(_ model: CycleSettings) { id = model.id; cycleLength = model.typicalCycleLength; periodLength = model.typicalPeriodLength; reminders = model.remindersOn; healthSync = model.healthSyncOn }
    func makeModel() -> CycleSettings { let model = CycleSettings(typicalCycleLength: cycleLength, typicalPeriodLength: periodLength, remindersOn: reminders, healthSyncOn: healthSync); model.id = id; return model }
    func apply(to model: CycleSettings) { model.typicalCycleLength = cycleLength; model.typicalPeriodLength = periodLength; model.remindersOn = reminders; model.healthSyncOn = healthSync }
}

private struct PregnancySettingsSyncValue: Codable {
    var id: UUID; var dueDate: Date?; var weeklyTips: Bool; var healthSync: Bool
    init(_ model: PregnancySettings) { id = model.id; dueDate = model.dueDate; weeklyTips = model.weeklyTipsOn; healthSync = model.healthSyncOn }
    func makeModel() -> PregnancySettings { let model = PregnancySettings(dueDate: dueDate, weeklyTipsOn: weeklyTips, healthSyncOn: healthSync); model.id = id; return model }
    func apply(to model: PregnancySettings) { model.dueDate = dueDate; model.weeklyTipsOn = weeklyTips; model.healthSyncOn = healthSync }
}

private struct NursingSettingsSyncValue: Codable {
    var id: UUID; var birthDate: Date?; var waterGoal: Int; var reminders: Bool
    init(_ model: NursingSettings) { id = model.id; birthDate = model.babyBirthDate; waterGoal = model.waterGoalGlasses; reminders = model.remindersOn }
    func makeModel() -> NursingSettings { let model = NursingSettings(babyBirthDate: birthDate, waterGoalGlasses: waterGoal, remindersOn: reminders); model.id = id; return model }
    func apply(to model: NursingSettings) { model.babyBirthDate = birthDate; model.waterGoalGlasses = waterGoal; model.remindersOn = reminders }
}

private struct DailyFlagSyncValue: Codable {
    var id: UUID; var day: Date; var kind: String; var isOn: Bool
    init(_ model: DailyFlag) { id = model.id; day = model.day; kind = model.kindRaw; isOn = model.isOn }
    func makeModel() -> DailyFlag { let model = DailyFlag(day: day, kind: DailyFlagKind(rawValue: kind) ?? .prenatalVitamin, isOn: isOn); model.id = id; model.kindRaw = kind; return model }
    func apply(to model: DailyFlag) { model.day = day; model.kindRaw = kind; model.isOn = isOn }
}
