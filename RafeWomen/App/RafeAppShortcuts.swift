import AppIntents

/// The app's one App Shortcuts provider: the Control Center intents are also
/// what Siri, the Action Button and the Lock Screen slots offer.
struct RafeAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RafeAddWaterIntent(milliliters: 250),
                    phrases: ["Add water in \(.applicationName)",
                              "Log a glass of water in \(.applicationName)"],
                    shortTitle: "Add 250 ml water", systemImageName: "waterbottle")
        AppShortcut(intent: RafeOpenScreenIntent(.addMeal),
                    phrases: ["Add a meal in \(.applicationName)", "Log a meal in \(.applicationName)"],
                    shortTitle: "Add meal", systemImageName: "fork.knife")
        AppShortcut(intent: RafeOpenScreenIntent(.cameraMeal),
                    phrases: ["Snap a meal in \(.applicationName)"],
                    shortTitle: "Add meal by camera", systemImageName: "camera.viewfinder")
        AppShortcut(intent: RafeOpenScreenIntent(.logWeight),
                    phrases: ["Log my weight in \(.applicationName)"],
                    shortTitle: "Log weight", systemImageName: "scalemass.fill")
    }
}
