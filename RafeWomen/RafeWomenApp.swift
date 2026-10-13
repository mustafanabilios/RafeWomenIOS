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
        // calculator, add-meal and barcode suites run on every debug
        // launch. They report; they never crash the app.
        _ = NutritionCalculatorTests.runAll()
        _ = AddMealModelTests.runAll()
        _ = BarcodeServiceTests.runAll()
        // Live analyzer self-test: one real text analysis and one real
        // image analysis against the configured Gemini key. Reports to
        // the console and stores the outcome for review.
        Task.detached(priority: .utility) {
            await GeminiDiagnostics.run()
        }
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
