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
    /// Profile screen can show an accurate sync status.
    static private(set) var isCloudSyncActive = false

    private static let cloudContainerIdentifier = "iCloud.com.mustafanabil.rafe"

    /// The container the app launches with. Never throws, never aborts.
    ///
    /// One single configuration, the shape the app ran with all along.
    /// CloudKit is attempted only when an iCloud account is actually
    /// signed in on the device (verified with a cheap FileManager call,
    /// never a CloudKit API), because SwiftData's sync setup can abort
    /// the process when it cannot complete. Every attempt is caught, and
    /// the last resort is a memory-only container, so the app always
    /// opens — even on a device with damaged storage.
    static func makeShared() -> ModelContainer {
        let signedIn = FileManager.default.ubiquityIdentityToken != nil
        if signedIn {
            do {
                let configuration = ModelConfiguration(
                    schema: schema,
                    cloudKitDatabase: .private(cloudContainerIdentifier)
                )
                let container = try ModelContainer(
                    for: schema, configurations: [configuration]
                )
                isCloudSyncActive = true
                applyFileProtection()
                return container
            } catch {
                // iCloud-backed store failed to open — fall through.
            }
        }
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