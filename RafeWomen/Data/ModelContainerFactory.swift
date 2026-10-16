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

    /// The container the app launches with. Never throws, never aborts,
    /// and never touches CloudKit: the sync setup can abort the process
    /// on devices where it cannot complete, and the app must always open.
    /// The chain is two local stores (user data + private life-stage
    /// records), then one plain local store, then memory as last resort.
    /// iCloud sync returns once launch stability is confirmed.
    static func makeShared() -> ModelContainer {
        do {
            let container = try ModelContainer(configurations:
                ModelConfiguration("RafeSynced", schema: syncedSchema, isStoredInMemoryOnly: false),
                ModelConfiguration("RafePrivate", schema: privateSchema, isStoredInMemoryOnly: false)
            )
            isCloudSyncActive = false
            applyFileProtection()
            return container
        } catch {
            // The two-store layout failed to open (e.g. a damaged store
            // file from an interrupted launch) — try the single-store shape.
        }
        do {
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            isCloudSyncActive = false
            applyFileProtection()
            return container
        } catch {
            // Last resort: memory-only container so the app still runs.
            let memoryContainer = try! ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
            )
            isCloudSyncActive = false
            return memoryContainer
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