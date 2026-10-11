//
//  RafeWomenApp.swift
//  RafeWomen
//
//  App entry point. The SwiftData container is created once here and
//  injected into the environment; RootView decides between onboarding
//  and the main shell.
//

import SwiftUI
import SwiftData

@main
struct RafeWomenApp: App {

    private let container: ModelContainer
    private let authService = AuthService()

    init() {
        // The in-memory fallback keeps the app launchable even if disk
        // storage cannot be opened.
        self.container = (try? ModelContainerFactory.makeShared())
            ?? (try! ModelContainerFactory.makeInMemory())
        #if DEBUG
        // No standalone test bundle in this environment, so the
        // calculator and add-meal suites assert on every debug launch.
        _ = NutritionCalculatorTests.runAll()
        _ = AddMealModelTests.runAll()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .environment(authService)
                .tint(RafeColor.coral)
        }
    }
}
