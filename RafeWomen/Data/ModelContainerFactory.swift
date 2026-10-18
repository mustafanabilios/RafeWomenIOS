//
//  ModelContainerFactory.swift
//  RafeWomen
//
//  Creates an isolated local store for the app. A fresh store name avoids
//  automatic migration of any legacy store that may have become unreadable
//  after earlier schema changes. The old store is left untouched.
//

import Foundation
import SwiftData

enum ModelContainerFactory {

    static var schema: Schema {
        Schema([
            WomanProfile.self, Meal.self, DailyTargetRecord.self,
            WaterLog.self, MealReminder.self, WeightEntry.self,
            PeriodLog.self, CycleSettings.self, PregnancySettings.self,
            NursingSettings.self, DailyFlag.self
        ])
    }

    static private(set) var isCloudSyncActive = false

    /// Prefer a new, local on-disk store; if that cannot open, use an
    /// in-memory store rather than trapping during app initialization.
    static func makeShared() -> ModelContainer? {
        let localConfiguration = ModelConfiguration(
            "RafeWomenStableLocal",
            schema: schema,
            cloudKitDatabase: .none
        )

        if let container = try? ModelContainer(
            for: schema,
            configurations: [localConfiguration]
        ) {
            isCloudSyncActive = false
            return container
        }

        let memoryConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        isCloudSyncActive = false
        return try? ModelContainer(
            for: schema,
            configurations: [memoryConfiguration]
        )
    }

    /// Ephemeral container for previews and tests.
    static func makeInMemory() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
