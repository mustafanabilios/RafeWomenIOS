import CloudKit
import CryptoKit
import Foundation
import Observation
import SwiftData

/// Pause-gated, private-database CloudKit sync for Rafe's local SwiftData store.
/// Disabling sync only stops reads and writes; it never deletes CloudKit records.
@MainActor
@Observable
final class RafeCloudSyncEngine {
    static let shared = RafeCloudSyncEngine()

    private static let recordType = "RafeSyncItem"
    private static let digestKey = "rafe.cloudSync.localDigests.v1"
    private static let dateKey = "rafe.cloudSync.localDates.v1"
    private let cloudContainer = CKContainer(identifier: "iCloud.com.mustafanabil.rafe")

    private var modelContainer: ModelContainer?
    private weak var settingsData: RafeOnboardingData?
    private var pollingTask: Task<Void, Never>?
    private var localDigests: [String: String] = UserDefaults.standard.dictionary(forKey: digestKey) as? [String: String] ?? [:]
    private var localDates: [String: Double] = UserDefaults.standard.dictionary(forKey: dateKey) as? [String: Double] ?? [:]

    private(set) var status = "Sync is ready."
    private(set) var isSyncing = false

    private init() {}

    func start(container: ModelContainer, settingsData: RafeOnboardingData) {
        modelContainer = container
        self.settingsData = settingsData
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await syncNow()
                do { try await Task.sleep(for: .seconds(45)) }
                catch { break }
            }
        }
    }

    func setEnabled(_ enabled: Bool) {
        if !enabled {
            status = "Paused — your iCloud copy is kept."
        } else {
            status = "Sync will resume shortly."
            Task { await syncNow() }
        }
    }

    func pauseForLocalDataReset() {
        SyncPref.enabled = false
        pollingTask?.cancel()
        pollingTask = nil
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
        status = "Removing your private iCloud data…"
        defer { isSyncing = false }

        do {
            let database = cloudContainer.privateCloudDatabase
            let recordIDs = try await fetchAllRecords(from: database).map(\.recordID)
            for start in stride(from: 0, to: recordIDs.count, by: 200) {
                let end = min(start + 200, recordIDs.count)
                let batch = Array(recordIDs[start..<end])
                let result = try await database.modifyRecords(saving: [], deleting: batch)
                guard result.deleteResults.count == batch.count else {
                    throw NSError(domain: "RafeCloudSyncEngine", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "CloudKit did not confirm every deletion."])
                }
                for deletion in result.deleteResults.values {
                    try deletion.get()
                }
            }
            localDigests.removeAll()
            localDates.removeAll()
            saveSyncMetadata()
            status = "Your private iCloud data was deleted."
        } catch {
            if syncWasEnabled { SyncPref.enabled = true }
            status = "Could not delete your iCloud data."
            throw error
        }
    }

    func syncNow() async {
        guard SyncPref.enabled, AuthService.shared.isSignedIn,
              let modelContainer, !isSyncing else {
            if !SyncPref.enabled { status = "Paused — your iCloud copy is kept." }
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let account = try await cloudContainer.accountStatus()
            guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }
            guard account == .available else {
                status = account == .noAccount
                    ? "Sign in to iCloud in Settings to sync."
                    : "iCloud is not available right now."
                return
            }

            let database = cloudContainer.privateCloudDatabase
            let remoteRecords = try await fetchAllRecords(from: database)
            guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }

            let context = ModelContext(modelContainer)
            let localItems = try collectLocalItems(context: context)
            let localByKey = Dictionary(uniqueKeysWithValues: localItems.map { ($0.key, $0) })
            var remoteByKey: [String: CKRecord] = [:]
            for record in remoteRecords {
                guard let kind = record["kind"] as? String else { continue }
                let recordPrefix = "\(kind)-"
                guard record.recordID.recordName.hasPrefix(recordPrefix) else { continue }
                let itemID = String(record.recordID.recordName.dropFirst(recordPrefix.count))
                remoteByKey[Self.key(kind: kind, id: itemID)] = record
            }

            var uploads: [SyncItem] = []
            var mealsChanged = false
            var profileChanged = false
            let localKeys = Set(localByKey.keys)

            for item in localItems {
                let digest = Self.digest(item.payload)
                let previousDigest = localDigests[item.key]
                if previousDigest != digest {
                    localDigests[item.key] = digest
                    localDates[item.key] = Date.now.timeIntervalSince1970
                } else if localDates[item.key] == nil {
                    localDates[item.key] = Date.now.timeIntervalSince1970
                }

                guard let remote = remoteByKey[item.key] else {
                    uploads.append(item)
                    continue
                }
                if remote["deleted"] as? Bool == true {
                    let cloudDate = (remote["modifiedAt"] as? Date) ?? .distantPast
                    let localDate = Date(timeIntervalSince1970: localDates[item.key] ?? 0)
                    if localDate > cloudDate {
                        uploads.append(item)
                    } else {
                        try applyTombstone(kind: item.kind, id: item.id, context: context)
                        if item.kind == "meal" { mealsChanged = true }
                        if ["profile", "settings", "weightHistory", "weight", "period", "cycleSettings", "pregnancySettings", "nursingSettings"].contains(item.kind) {
                            profileChanged = true
                        }
                        localDigests.removeValue(forKey: item.key)
                        localDates.removeValue(forKey: item.key)
                    }
                    continue
                }
                guard let remotePayload = remote["payload"] as? Data else { continue }
                let cloudDate = (remote["modifiedAt"] as? Date) ?? .distantPast
                let localDate = Date(timeIntervalSince1970: localDates[item.key] ?? 0)
                if localDate > cloudDate {
                    uploads.append(item)
                } else if Self.digest(remotePayload) != digest {
                    try apply(item: SyncItem(kind: item.kind, id: item.id, payload: remotePayload), context: context)
                    if item.kind == "meal" { mealsChanged = true }
                    if ["profile", "settings", "weightHistory", "weight", "period", "cycleSettings", "pregnancySettings", "nursingSettings"].contains(item.kind) {
                        profileChanged = true
                    }
                    localDigests[item.key] = Self.digest(remotePayload)
                    localDates[item.key] = cloudDate.timeIntervalSince1970
                }
            }

            for (key, remote) in remoteByKey where !localKeys.contains(key) {
                let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { continue }
                if remote["deleted"] as? Bool == true {
                    localDigests.removeValue(forKey: key)
                    localDates.removeValue(forKey: key)
                    continue
                }
                guard localDigests[key] == nil,
                      let payload = remote["payload"] as? Data else { continue }
                try apply(item: SyncItem(kind: parts[0], id: parts[1], payload: payload), context: context)
                if parts[0] == "meal" { mealsChanged = true }
                if ["profile", "settings", "weightHistory", "weight", "period", "cycleSettings", "pregnancySettings", "nursingSettings"].contains(parts[0]) {
                    profileChanged = true
                }
                localDigests[key] = Self.digest(payload)
                localDates[key] = ((remote["modifiedAt"] as? Date) ?? .now).timeIntervalSince1970
            }

            // Local deletions become tombstones only when sync is enabled. The cloud record itself is
            // retained, so a paused sync never removes or destroys any cloud data.
            for key in Array(localDigests.keys) where !localKeys.contains(key) {
                let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
                guard SyncPref.enabled,
                      parts.count == 2,
                      parts[0] != "settings",
                      let remote = remoteByKey[key], remote["deleted"] as? Bool != true else { continue }
                let kind = parts[0]
                let record = remote
                let id = parts[1]
                record["deleted"] = true as CKRecordValue
                record["payload"] = nil
                record["modifiedAt"] = Date.now as CKRecordValue
                record["kind"] = kind as CKRecordValue
                do {
                    _ = try await database.save(record)
                    localDigests.removeValue(forKey: key)
                    localDates.removeValue(forKey: key)
                } catch {
                    status = "Some changes are waiting to sync."
                }
            }

            for item in uploads {
                guard SyncPref.enabled, AuthService.shared.isSignedIn else { return }
                let recordID = CKRecord.ID(recordName: Self.recordName(kind: item.kind, id: item.id))
                let record = remoteByKey[item.key] ?? CKRecord(recordType: Self.recordType, recordID: recordID)
                record["kind"] = item.kind as CKRecordValue
                record["payload"] = item.payload as CKRecordValue
                record["modifiedAt"] = Date.now as CKRecordValue
                record["deleted"] = false as CKRecordValue
                do {
                    let saved = try await database.save(record)
                    localDigests[item.key] = Self.digest(item.payload)
                    localDates[item.key] = ((saved["modifiedAt"] as? Date) ?? .now).timeIntervalSince1970
                    remoteByKey[item.key] = saved
                } catch {
                    status = "Some changes are waiting to sync."
                }
            }

            guard SyncPref.enabled else { return }
            if context.hasChanges { try context.save() }
            if mealsChanged {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
                }
            }
            if profileChanged {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                }
            }
            saveSyncMetadata()
            status = "Synced privately with iCloud."
        } catch {
            status = "iCloud sync will retry when available."
        }
    }

    private func fetchAllRecords(from database: CKDatabase) async throws -> [CKRecord] {
        let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(value: true))
        var page = try await database.records(
            matching: query,
            inZoneWith: nil,
            desiredKeys: nil,
            resultsLimit: 100
        )
        var records: [CKRecord] = []
        while true {
            for (_, result) in page.matchResults {
                records.append(try result.get())
            }
            guard let cursor = page.queryCursor else { break }
            page = try await database.records(continuingMatchFrom: cursor, desiredKeys: nil, resultsLimit: 100)
        }
        return records
    }

    private func collectLocalItems(context: ModelContext) throws -> [SyncItem] {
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
            else { context.insert(value.makeModel()) }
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

    private func saveSyncMetadata() {
        UserDefaults.standard.set(localDigests, forKey: Self.digestKey)
        UserDefaults.standard.set(localDates, forKey: Self.dateKey)
    }

    private static func key(kind: String, id: String) -> String { "\(kind)|\(id)" }
    private static func recordName(kind: String, id: String) -> String { "\(kind)-\(id)" }
    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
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
    init(_ model: Meal) {
        id = model.id; createdAt = model.createdAt; mealType = model.mealType.rawValue; title = model.title
        calories = model.calories; protein = model.proteinGrams; carbohydrates = model.carbohydrateGrams
        fat = model.fatGrams; fiber = model.fiberGrams; source = model.source.rawValue
        imageLocalIdentifier = model.imageLocalIdentifier; analysisStatus = model.analysisStatus.rawValue
        edited = model.userEditedAfterAnalysis; notes = model.notes
        isPantryTemplate = model.isPantryTemplate; pantrySlotCounted = model.pantrySlotCounted
        pantrySavedAt = model.pantrySavedAt
    }
    func makeModel() -> Meal {
        Meal(id: id, createdAt: createdAt, mealType: MealType(rawValue: mealType) ?? .breakfast,
             title: title, calories: calories, proteinGrams: protein, carbohydrateGrams: carbohydrates,
             fatGrams: fat, fiberGrams: fiber, source: MealSource(rawValue: source) ?? .manual,
             imageLocalIdentifier: imageLocalIdentifier,
             analysisStatus: AnalysisStatus(rawValue: analysisStatus) ?? .notAnalyzed,
             userEditedAfterAnalysis: edited, notes: notes,
             isPantryTemplate: isPantryTemplate ?? false, pantrySlotCounted: pantrySlotCounted ?? false,
             pantrySavedAt: pantrySavedAt)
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
    func makeModel() -> DailyFlag { let model = DailyFlag(day: day, kind: DailyFlagKind(rawValue: kind) ?? .prenatalVitamin, isOn: isOn); model.id = id; return model }
    func apply(to model: DailyFlag) { model.day = day; model.kindRaw = kind; model.isOn = isOn }
}
