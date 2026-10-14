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

    /// On-disk container for the running app. CloudKit sync is preferred;
    /// when it cannot be set up (for example, an existing local store or
    /// missing iCloud setup) the app falls back to the same local store so
    /// nothing is lost and nothing crashes.
    static func makeShared() throws -> ModelContainer {
        do {
            let cloud = ModelConfiguration(
                "RafeWomen",
                cloudKitDatabase: .private(cloudContainerIdentifier)
            )
            let container = try ModelContainer(for: schema, configurations: [cloud])
            isCloudSyncActive = true
            return container
        } catch {
            let local = ModelConfiguration("RafeWomen", isStoredInMemoryOnly: false)
            let container = try ModelContainer(for: schema, configurations: [local])
            isCloudSyncActive = false
            return container
        }
    }

    /// Ephemeral container for SwiftUI previews and tests.
    static func makeInMemory() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
