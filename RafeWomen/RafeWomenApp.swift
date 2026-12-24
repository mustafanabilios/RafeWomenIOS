//
//  RafeWomenApp.swift
//  RafeWomen
//
//  App entry point. Persistence creation is guarded so a store problem
//  cannot terminate the process before SwiftUI has a chance to render.
//

import SwiftUI
import SwiftData
import UserNotifications

@main
struct RafeWomenApp: App {

    private let container: ModelContainer?
    private let authService = AuthService.shared

    init() {
        #if DEBUG
        RafeRehearsal.prepareDefaults()
        if CommandLine.arguments.contains("-insightsIntroReplay") {
            InsightsIntroPolicy.reset()
        }
        #endif
        RafeSession.begin()
        RafeAnalytics.start()
        WaterDiagnostics.configureDebugDefaultIfNeeded()
        WaterDiagnostics.recoverIfHomeWasRendered()
        #if DEBUG
        container = RafeRehearsal.isOn ? RafeRehearsal.makeContainer() : ModelContainerFactory.makeShared()
        #else
        container = ModelContainerFactory.makeShared()
        #endif
        DonationService.beginSession()
        RemotePantryDBLoader.fetchAtLaunch()
        UNUserNotificationCenter.current().delegate = BloomNotificationDelegate.shared
        BloomNotifications.reschedule()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    RootView()
                        // Measures the window once, for every screen inside.
                        .rafeStageRoot()
                        .modelContainer(container)
                } else {
                    PersistenceRecoveryView()
                }
            }
            .environment(authService)
            .tint(RafeColor.coral)
            // Text grows with the iPhone's Text Size up to the largest
            // standard size. The accessibility sizes beyond it would break
            // Rafe's drawn cards (rings, pills, the meadow) on every phone.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

private struct PersistenceRecoveryView: View {
    var body: some View {
        VStack(spacing: 16) {
            RafeLogo(size: 72)
            Text("Rafe is preparing your space")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("Your existing information has not been erased. Please close Rafe and try opening it again.")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
}
