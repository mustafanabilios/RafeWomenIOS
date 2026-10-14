//
//  RootView.swift
//  RafeWomen
//
//  Root routing: the Pine & Petal onboarding is the onboarding root.
//  Once a completed profile exists, the main shell takes over — the
//  live profile query makes that switch automatic the moment the flow
//  finishes (or all data is deleted from Profile).
//

import SwiftUI
import SwiftData

struct RootView: View {

    /// The latest profile is the source of the "hasOnboarded" check.
    @Query(sort: [SortDescriptor(\WomanProfile.updatedAt, order: .reverse)])
    private var profiles: [WomanProfile]

    /// User-selectable appearance (System / Light / Dark), persisted
    /// in UserDefaults and applied at the root.
    @AppStorage("appearance") private var appearanceRaw = AppearanceOption.system.rawValue

    @Environment(AuthService.self) private var authService

    private var appearance: AppearanceOption {
        AppearanceOption(rawValue: appearanceRaw) ?? .system
    }

    /// Same rule the root always used: onboarding shows until a
    /// completed profile exists.
    private var hasOnboarded: Bool {
        profiles.first?.isOnboardingComplete ?? false
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if hasOnboarded {
                MainShellView()
                    .transition(.opacity)
            } else {
                OnboardingV2Container()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: hasOnboarded)
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
        .task {
            // Re-validate any stored Apple session and refresh the
            // iCloud account status shown on Profile.
            await authService.refreshCredentialState()
            await authService.refreshICloudStatus()
        }
    }
}