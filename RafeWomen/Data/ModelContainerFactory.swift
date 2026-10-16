//
//  ModelContainerFactory.swift
//  RafeWomen
//
//  Central place where the SwiftData container is built. Previews and
//  tests use the in-memory configuration so nothing touches disk.
//

import Foundation
import SwiftData

enum ModelContainerFactory {

    /// Every persisted model in the schema.
    static var schema: Schema {
        Schema([
            WomanProfile.self, Meal.self, DailyTargetRecord.self,
            WaterLog.self, MealReminder.self, WeightEntry.self,
            PeriodLog.self, CycleSettings.self, PregnancySettings.self,
            NursingSettings.self, DailyFlag.self
        ])
    }

    /// True when the running container is backed by CloudKit, so the
    /// Profile screen can show an accurate sync status.
    static private(set) var isCloudSyncActive = false

    private static let cloudContainerIdentifier = "iCloud.com.mustafanabil.rafe"

    /// Models the user explicitly asked to keep in iCloud sync:
    /// profile, meals, targets, water, meal reminders, weight.
    private static var syncedSchema: Schema {
        Schema([
            WomanProfile.self, Meal.self, DailyTargetRecord.self,
            WaterLog.self, MealReminder.self, WeightEntry.self
        ])
    }

    /// Life-stage models (cycle, pregnancy, nursing) stay on this device
    /// only: they never join the iCloud store, and their local store is
    /// file-protected. Health-adjacent data does not belong in iCloud.
    private static var privateSchema: Schema {
        Schema([
            PeriodLog.self, CycleSettings.self, PregnancySettings.self,
            NursingSettings.self, DailyFlag.self
        ])
    }

    /// On-disk container for the running app: one iCloud-synced store for
    /// the data the user asked to sync, and one separate, file-protected,
    /// on-device-only store for the private life-stage records. When
    /// CloudKit cannot be set up, both stores simply stay local.
    static func makeShared() throws -> ModelContainer {
        do {
            let container = try ModelContainer(configurations:
                ModelConfiguration(
                    "RafeSynced",
                    schema: syncedSchema,
                    cloudKitDatabase: .private(cloudContainerIdentifier)
                ),
                ModelConfiguration(
                    "RafePrivate",
                    schema: privateSchema,
                    cloudKitDatabase: .none
                )
            )
            isCloudSyncActive = true
            applyFileProtection()
            return container
        } catch {
            let container = try ModelContainer(configurations:
                ModelConfiguration("RafeSynced", schema: syncedSchema, isStoredInMemoryOnly: false),
                ModelConfiguration("RafePrivate", schema: privateSchema, isStoredInMemoryOnly: false)
            )
            isCloudSyncActive = false
            applyFileProtection()
            return container
        }
    }

    /// Ephemeral container for SwiftUI previews and tests.
    static func makeInMemory() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Applies complete-until-first-unlock protection to both on-disk
    /// stores, so the private life-stage records are unreadable before
    /// the first unlock. Safe to call on every launch.
    private static func applyFileProtection() {
        let fileManager = FileManager.default
        guard let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        for name in ["RafeSynced.store", "RafePrivate.store"] {
            let url = directory.appendingPathComponent(name)
            try? fileManager.setAttributes(
                [FileAttributeKey.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: url.path
            )
        }
    }
}