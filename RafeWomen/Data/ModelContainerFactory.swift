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
            WaterLog.self, MealReminder.self
        ])
    }

    /// On-disk container for the running app.
    static func makeShared() throws -> ModelContainer {
        let configuration = ModelConfiguration("RafeWomen", isStoredInMemoryOnly: false)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Ephemeral container for SwiftUI previews and tests.
    static func makeInMemory() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
