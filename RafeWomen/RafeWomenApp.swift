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
import UserNotifications

@main
struct RafeWomenApp: App {

    private let container: ModelContainer
    private let authService = AuthService()

    init() {
        // The launch container never throws and never aborts: iCloud
        // stores when signed in, plain local stores otherwise, memory
        // as the last resort. The app must always launch.
        self.container = ModelContainerFactory.makeShared()
        // Notification taps open the app on the life-stage tab (the
        // router posts to the shell; the notifications carry no detail).
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        #if DEBUG
        // No standalone test bundle in this environment, so the
        // calculator, add-meal and barcode suites run on every debug
        // launch. They report; they never crash the app. They are
        // scheduled off the launch path so the first frame always
        // renders immediately — the barcode suite in particular waits
        // on async work and must never block the main thread at launch.
        Task.detached(priority: .utility) {
            _ = await NutritionCalculatorTests.runAll()
            _ = await AddMealModelTests.runAll()
            _ = await BarcodeServiceTests.runAll()
            _ = await CycleEngineTests.runAll()
            _ = await CycleCardViewModelTests.runAll()
            _ = await PregnancyEngineTests.runAll()
            _ = await PregnancyCardViewModelTests.runAll()
            _ = await NursingCardViewModelTests.runAll()
            _ = await TargetWiringTests.runAll()
            _ = await LifeStageReminderSchedulerTests.runAll()
            _ = await NursingEngineTests.runAll()
            _ = await CalorieTargetAdjusterTests.runAll()
            _ = await LifeStageRepositoryTests.runAll()
            // Live analyzer self-test: one real text analysis and one
            // real image analysis against the configured Gemini key.
            // Reports to the console and stores the outcome for review.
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
