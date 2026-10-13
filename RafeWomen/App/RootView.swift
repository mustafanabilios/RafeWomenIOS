//
//  RootView.swift
//  RafeWomen
//
//  Root routing: shows onboarding until a completed profile exists,
//  then the main shell with its three destinations and the Add Meal
//  action.
//

import SwiftUI
import SwiftData

struct RootView: View {
    private enum Phase {
        case loading
        case onboarding
        case main
    }

    @State private var phase: Phase = .loading

    /// User-selectable appearance (System / Light / Dark), persisted
    /// in UserDefaults and applied at the root.
    @AppStorage("appearance") private var appearanceRaw = AppearanceOption.system.rawValue

    @Environment(\.modelContext) private var modelContext
    @Environment(AuthService.self) private var authService

    private var appearance: AppearanceOption {
        AppearanceOption(rawValue: appearanceRaw) ?? .system
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            switch phase {
            case .loading:
                ProgressView()
                    .tint(Theme.accent)
            case .onboarding:
                if FeatureFlags.onboardingV2 {
                    OnboardingV2Container {
                        phase = .main
                    }
                    .transition(.opacity)
                } else {
                    OnboardingFlow {
                        phase = .main
                    }
                    .transition(.opacity)
                }
            case .main:
                MainShellView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: phase)
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
        .task {
            await loadPhase()
            // Re-validate any stored Apple session and refresh the
            // iCloud account status shown on Profile.
            await authService.refreshCredentialState()
            await authService.refreshICloudStatus()
        }
    }

    private func loadPhase() async {
        do {
            let profile = try ProfileRepository(modelContext: modelContext).fetchActiveProfile()
            phase = (profile?.isOnboardingComplete ?? false) ? .main : .onboarding
        } catch {
            phase = .onboarding
        }
    }
}
