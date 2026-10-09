//
//  MainShellView.swift
//  RafeWomen
//
//  The permanent navigation shell: exactly three destinations (Home,
//  Insights, Profile) plus one prominent Add Meal action presented as a
//  sheet — an action, never a fourth tab. Navigation state lives here,
//  separate from domain state.
//

import SwiftUI
import SwiftData

struct MainShellView: View {

    enum Destination: Hashable {
        case home
        case insights
        case profile
    }

    @State private var selection: Destination = .home
    @State private var isAddMealPresented = false
    @State private var isOnboardingPresented = false

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView(selection: $selection) {
            HomePlaceholderView(
                onGetStarted: { isOnboardingPresented = true },
                onOpenInsights: { selection = .insights },
                onOpenProfile: { selection = .profile },
                onAddMeal: { isAddMealPresented = true }
            )
            .tabItem {
                Label("Home", systemImage: "house.fill")
            }
            .tag(Destination.home)

            InsightsPlaceholderView()
                .tabItem {
                    Label("Insights", systemImage: "chart.bar.fill")
                }
                .tag(Destination.insights)

            ProfilePlaceholderView()
                .tabItem {
                    Label("Profile", systemImage: "person")
                }
                .tag(Destination.profile)
        }
        .toolbarBackground(RafeColor.background, for: .tabBar)
        .overlay(alignment: .bottom) {
            RafeFloatingAddMealButton {
                isAddMealPresented = true
            }
            .padding(.bottom, 64)
        }
        .sheet(isPresented: $isAddMealPresented) {
            AddMealPlaceholderSheet()
        }
        .fullScreenCover(isPresented: $isOnboardingPresented) {
            OnboardingFlow {
                isOnboardingPresented = false
            }
        }
    }
}
