//
//  MainShellView.swift
//  RafeWomen
//
//  The permanent navigation shell: exactly three destinations (Home,
//  Insights, Profile) plus one prominent Add Meal action presented as a
//  sheet — an action, never a fourth tab. On iOS 26 the Add Meal button
//  rides in the bottom bar, floating beside the Liquid Glass tab bar.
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
                Label("Home", systemImage: "house.fill")
            }
            .tag(Destination.home)
            .addMealToolbarItem { isAddMealPresented = true }

            InsightsView()
                .tabItem {
                    Label("Insights", systemImage: "chart.bar.fill")
                }
                .tag(Destination.insights)
                .addMealToolbarItem { isAddMealPresented = true }

            ProfileView()
                .tabItem {
                    Label("Profile", systemImage: "person")
                }
                .tag(Destination.profile)
                .addMealToolbarItem { isAddMealPresented = true }
        }
        .sheet(isPresented: $isAddMealPresented) {
            AddMealSheet()
        }
        .task {
            await SubscriptionCenter.shared.configure()
        }
    }
}

// MARK: - Add Meal action

private extension View {

    /// The prominent coral Add Meal action: a lone circular Liquid Glass
    /// button floating beside the tab pill on every tab, matching the
    /// iOS 26 design language.
    func addMealToolbarItem(_ action: @escaping () -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(action: action) {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 30, height: 30)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glassProminent)
                .tint(RafeColor.coral)
                .accessibilityLabel(Text("Add meal"))
            }
        }
    }
}
