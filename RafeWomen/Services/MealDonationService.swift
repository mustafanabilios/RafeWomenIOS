import CloudKit
import CryptoKit
import Foundation

struct MealDonationCandidate: Codable, Equatable, Sendable {
    let mealID: UUID
    let key: String
    let k: Double
    let p: Double
    let c: Double
    let f: Double
    let dbVersion: String
    let sessionID: String
}

enum DonationService {
    static let isEnabled = false

    private static let consentKey = "rafe.donate.consent"
    private static let optOutKey = "rafe.donate.optOut"
    private static let pendingKey = "rafe.donate.pending"
    private static let sessionKey = "rafe.donate.session"
    private static let lastPromptKey = "rafe.donate.lastPrompt"
    private static let lastUploadKey = "rafe.donate.lastUpload"
    private static let minimumInterval: TimeInterval = 7 * 24 * 60 * 60

    static func beginSession() {
        guard isEnabled else { return }
        UserDefaults.standard.set(UUID().uuidString, forKey: sessionKey)
    }

    static func recordModelMeal(meal: Meal, draft: MealDraft) {
        guard isEnabled, draft.analysisIsModelGenerated,
              !UserDefaults.standard.bool(forKey: optOutKey) else { return }
        let gramsFromItems = draft.items.compactMap { item in
            item.portionDescription.flatMap { RootNorm.grams(in: $0) }
        }.reduce(0, +)
        let grams = RootNorm.grams(in: meal.notes ?? "")
            ?? draft.barcodeGrams
            ?? (gramsFromItems > 0 ? gramsFromItems : 100)
        guard grams > 0, grams.isFinite else { return }

        let normalizedName = RootNorm.key(meal.title)
        guard !normalizedName.isEmpty else { return }
        let key = SHA256.hash(data: Data(normalizedName.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let candidate = MealDonationCandidate(
            mealID: meal.id,
            key: key,
            k: meal.calories * 100 / grams,
            p: meal.proteinGrams * 100 / grams,
            c: meal.carbohydrateGrams * 100 / grams,
            f: meal.fatGrams * 100 / grams,
            dbVersion: LocalPantryDB.databaseVersion,
            sessionID: UserDefaults.standard.string(forKey: sessionKey) ?? ""
        )
        guard let data = try? JSONEncoder().encode(candidate) else { return }
        UserDefaults.standard.set(data, forKey: pendingKey)
    }

    static func candidateForNextSession(survivingMealIDs: Set<UUID>, now: Date = .now) -> MealDonationCandidate? {
        guard isEnabled, !UserDefaults.standard.bool(forKey: optOutKey),
              let candidate = pendingCandidate() else { return nil }
        guard candidate.sessionID != UserDefaults.standard.string(forKey: sessionKey) else { return nil }
        guard survivingMealIDs.contains(candidate.mealID) else {
            discard(candidate)
            return nil
        }

        if UserDefaults.standard.bool(forKey: consentKey) {
            if intervalElapsed(since: UserDefaults.standard.object(forKey: lastUploadKey) as? Date, now: now) {
                Task { await upload(candidate, now: now) }
            }
            return nil
        }

        let lastPrompt = UserDefaults.standard.object(forKey: lastPromptKey) as? Date
        guard intervalElapsed(since: lastPrompt, now: now) else { return nil }
        UserDefaults.standard.set(now, forKey: lastPromptKey)
        return candidate
    }

    static func consent(to candidate: MealDonationCandidate) async {
        guard isEnabled, !UserDefaults.standard.bool(forKey: optOutKey) else { return }
        UserDefaults.standard.set(true, forKey: consentKey)
        await upload(candidate, now: .now)
    }

    static var isOptedOut: Bool {
        UserDefaults.standard.bool(forKey: optOutKey)
    }

    static func setOptOut(_ enabled: Bool) {
        guard isEnabled else { return }
        let defaults = UserDefaults.standard
        defaults.set(enabled, forKey: optOutKey)
        if enabled {
            defaults.set(false, forKey: consentKey)
            clearPendingCandidate()
        }
        NotificationCenter.default.post(name: .rafeDonationPreferenceChanged, object: nil)
    }

    static func decline(_ candidate: MealDonationCandidate) {
        UserDefaults.standard.set(false, forKey: consentKey)
        discard(candidate)
    }

    static func discard(_ candidate: MealDonationCandidate) {
        guard pendingCandidate()?.mealID == candidate.mealID else { return }
        UserDefaults.standard.removeObject(forKey: pendingKey)
    }

    static func clearPendingCandidate() {
        UserDefaults.standard.removeObject(forKey: pendingKey)
    }

    private static func pendingCandidate() -> MealDonationCandidate? {
        guard let data = UserDefaults.standard.data(forKey: pendingKey) else { return nil }
        return try? JSONDecoder().decode(MealDonationCandidate.self, from: data)
    }

    private static func intervalElapsed(since date: Date?, now: Date) -> Bool {
        guard let date else { return true }
        return now.timeIntervalSince(date) >= minimumInterval
    }

    private static func upload(_ candidate: MealDonationCandidate, now: Date) async {
        let defaults = UserDefaults.standard
        guard isEnabled,
              defaults.bool(forKey: consentKey),
              !defaults.bool(forKey: optOutKey),
              intervalElapsed(since: defaults.object(forKey: lastUploadKey) as? Date, now: now) else { return }

        // Saving a new record creates the Donations record type in CloudKit Development;
        // the schema must be deployed from CloudKit Console before production use.
        let record = CKRecord(recordType: "Donations")
        record["key"] = candidate.key as CKRecordValue
        record["k"] = NSNumber(value: candidate.k)
        record["p"] = NSNumber(value: candidate.p)
        record["c"] = NSNumber(value: candidate.c)
        record["f"] = NSNumber(value: candidate.f)
        record["dbVersion"] = candidate.dbVersion as CKRecordValue

        do {
            let container = CKContainer(identifier: "iCloud.com.mustafanabil.rafe")
            _ = try await container.publicCloudDatabase.save(record)
            defaults.set(now, forKey: lastUploadKey)
            discard(candidate)
        } catch {
            // Anonymous contributions are optional; CloudKit failures stay silent.
        }
    }
}


extension Notification.Name {
    static let rafeDonationPreferenceChanged = Notification.Name("rafeDonationPreferenceChanged")
}
