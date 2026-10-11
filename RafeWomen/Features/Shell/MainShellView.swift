//
//  MainShellView.swift
//  RafeWomen
//
//  The permanent navigation shell: exactly three destinations (Home,
//  Insights, You) plus one prominent Add Meal action presented as a
//  sheet — an action, never a fourth tab. The tab bar is the system
//  Liquid Glass capsule; the Add Meal button is a separate circular
//  Liquid Glass control floating at the trailing edge, blended through
//  a GlassEffectContainer.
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

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView(selection: $selection) {
            HomeDashboardView(
                onOpenProfile: { selection = .profile },
                onAddMeal: { isAddMealPresented = true }
            )
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(Destination.home)

            InsightsView()
                .tabItem {
                    Label("Insights", systemImage: "chart.bar")
                }
                .tag(Destination.insights)

            ProfileView()
                .tabItem {
                    Label("You", systemImage: "person")
                }
                .tag(Destination.profile)
        }
        .overlay(alignment: .bottomTrailing) {
            addMealButton
        }
        .sheet(isPresented: $isAddMealPresented) {
            // The sheet opens preselected to the current-time meal using
            // the app's existing default-by-time logic.
            AddMealSheet(initialMealType: MealDraft.guessedMealType())
        }
        .task {
            await SubscriptionCenter.shared.configure()
        }
    }

    /// The prominent coral Add Meal action: a lone circular Liquid Glass
    /// button floating beside the tab pill on every tab, matching the
    /// iOS 26 design language.
    private var addMealButton: some View {
        GlassEffectContainer(spacing: 0) {
            Button {
                isAddMealPresented = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 68, height: 68)
            }
            .glassEffect(.regular.tint(HomeTheme.accent).interactive(), in: .circle)
            .accessibilityLabel(Text("Add a meal"))
        }
        .padding(.trailing, HomeTheme.screenPadding)
        .padding(.bottom, 6)
    }
}
