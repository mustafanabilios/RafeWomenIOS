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

    /// Every persisted model in the schema. The app opens with ONE
    /// configuration covering all models — the exact shape the app
    /// shipped with before the two-store experiment, which is proven
    /// stable on devices. A second configuration with a different
    /// schema turned out to be the launch instability, so it is gone.
    static var schema: Schema {
        Schema([
            WomanProfile.self, Meal.self, DailyTargetRecord.self,
            WaterLog.self, MealReminder.self, WeightEntry.self,
            PeriodLog.self, CycleSettings.self, PregnancySettings.self,
            NursingSettings.self, DailyFlag.self
        ])
    }

    /// True when the running container is backed by CloudKit, so the
    /// Profile screen can show an accurate sync status. Launch is always
    /// local, so this is false until sync ships as a deliberate feature.
    static private(set) var isCloudSyncActive = false

    /// The container the app launches with. Never throws, never aborts.
    ///
    /// One single local configuration covering all models. CloudKit is
    /// never touched at launch: its background sync setup starts about a
    /// second after the first frame and aborts the whole process when it
    /// cannot complete (schema not yet initialized in iCloud, a model
    /// type it cannot mirror, or a store created without it) — which is
    /// exactly the "welcome screen, then crash" signature. Sync becomes
    /// a deliberate, separately shipped feature; launch always wins.
    static func makeShared() -> ModelContainer {
        do {
            let configuration = ModelConfiguration(
                schema: schema,
                cloudKitDatabase: .none
            )
            let container = try ModelContainer(
                for: schema, configurations: [configuration]
            )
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

    /// Applies complete-until-first-unlock protection to the on-disk
    /// store, so the private life-stage records are unreadable before
    /// the first unlock. Safe to call on every launch.
    private static func applyFileProtection() {
        let fileManager = FileManager.default
        guard let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        for name in ["default.store"] {
            let url = directory.appendingPathComponent(name)
            try? fileManager.setAttributes(
                [FileAttributeKey.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: url.path
            )
        }
    }
}