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

    @StateObject private var onboardingData = RafeOnboardingData()

    /// The latest profile is the source of the "hasOnboarded" check.
    @Query(sort: [SortDescriptor(\WomanProfile.updatedAt, order: .reverse)])
    private var profiles: [WomanProfile]

    /// User-selectable appearance (System / Light / Dark), persisted
    /// in UserDefaults and applied at the root.
    @AppStorage("appearance") private var appearanceRaw = AppearanceOption.system.rawValue

    private var appearance: AppearanceOption {
        AppearanceOption(rawValue: appearanceRaw) ?? .system
    }

    /// Same rule the root always used: onboarding shows until a
    /// completed profile exists.
    private var hasOnboarded: Bool {
        profiles.first?.isOnboardingComplete ?? false
    }

    private func widgetMealType(_ value: String?) -> MealType {
        switch value?.lowercased() {
        case "breakfast": .breakfast
        case "lunch": .lunch
        case "dinner": .dinner
        case "snack", "snacks": .snack
        default: MealDraft.guessedMealType()
        }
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
        .environmentObject(onboardingData)
        .onAppear {
            _ = KeyboardMetrics.shared
            onboardingData.restore()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeReset)) { _ in
            profiles.first?.isOnboardingComplete = false
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "rafe" else { return }
            switch url.host?.lowercased() {
            case "home":
                onboardingData.focusHomeRequested = true
            case "add":
                let rawType = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "type" })?.value
                onboardingData.addPresetType = widgetMealType(rawType)
                onboardingData.showAddRequested = true
            case "window":
                onboardingData.focusYouRequested = true
                onboardingData.showWindowRequested = true
            default:
                break
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
        .launchCurtain()
    }
}