//
//  MainShellView.swift
//  RafeWomen
//
//  The permanent navigation shell: exactly three destinations (Home,
//  Insights, You) plus one prominent Add Meal action presented as a
//  sheet — an action, never a fourth tab. The tab bar is the system
//  Liquid Glass capsule; the Add Meal button is a separate circular
//  Liquid Glass control floating at the trailing edge, blended through
//  a GlassEffectContainer. The Add Meal sheet logs into the day Home is
//  currently showing (Today, Yesterday or 2 days ago).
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
    /// The day Home is showing (0 = Today, 1 = Yesterday, 2 = 2 days
    /// ago), owned here so the floating Add button knows it too.
    @State private var homeDayOffset = 0

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView(selection: $selection) {
            HomeDashboardView(
                onOpenProfile: { selection = .profile },
                onAddMeal: { isAddMealPresented = true },
                selectedDayOffset: $homeDayOffset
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
            // the app's existing default-by-time logic, and logs into the
            // day the user is looking at (nil = now for Today).
            AddMealSheet(
                initialMealType: MealDraft.guessedMealType(),
                entryDate: addMealEntryDate
            )
        }
        .task {
            await SubscriptionCenter.shared.configure()
        }
    }

    /// Meals opened while Home shows a past day are logged for that day;
    /// Today keeps the previous "now" behavior exactly.
    private var addMealEntryDate: Date? {
        homeDayOffset == 0 ? nil : HomePresenter.date(forDayOffset: homeDayOffset)
    }

    /// The floating Add Meal action: untinted system Liquid Glass with
    /// an accent plus, floating beside the tab pill on every tab.
    private var addMealButton: some View {
        GlassEffectContainer(spacing: 0) {
            Button {
                isAddMealPresented = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 68, height: 68)
            }
            .glassEffect(addButtonGlass)
            .accessibilityLabel(Text("Add a meal"))
        }
        .padding(.trailing, Theme.screenPadding)
        .padding(.bottom, 6)
    }

    private var addButtonGlass: Glass {
        if let tint = Theme.addButtonGlassTint {
            return .regular.tint(tint).interactive()
        }
        return .regular.interactive()
    }
}
