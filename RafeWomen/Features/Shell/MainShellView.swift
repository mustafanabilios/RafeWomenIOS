//
//  MainShellView.swift
//  RafeWomen
//
//  The permanent navigation shell: exactly three destinations (Home,
//  Insights, You) plus one prominent Add Meal action presented as a
//  sheet — an action, never a fourth tab. The bottom controls are one
//  unified Liquid Glass row: a glass capsule with the three tabs plus a
//  separate circular Add Meal button, attached through a bottom safe
//  area inset so scrolling content passes beneath the glass and the
//  last card never gets buried. The Add Meal sheet logs into the day
//  Home is currently showing (Today, Yesterday or 2 days ago).
//
//  On an iPhone Duo and on iPad the same bar stands on the side instead
//  (DesignSystem/Stage). The screens decide for themselves what a second
//  page shows; the shell only gives them the room.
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
    @State private var insightsOpenedFromNotification = false
    @State private var isAddMealPresented = false
    @State private var isTalkToLogPresented = false
    @State private var waterExperiencePresented = false
    @EnvironmentObject private var settingsData: RafeOnboardingData
    @EnvironmentObject private var paywallCoordinator: PaywallCoordinator
    @ObservedObject private var gk = Gatekeeper.shared
    @State private var showPaywall = false
    /// The day Home is showing (0 = Today, 1 = Yesterday, 2 = 2 days
    /// ago), owned here so the floating Add button knows it too.
    @State private var homeDayOffset = 0

    /// Stage-switch request from Home (e.g. the baby-arrival card).
    @State private var showsStageSwitch = false
    @State private var stageSwitchStage: LifeStage?
    @State private var stageSwitchBirthDate: Date?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.rafeStage) private var stage
    @Query private var profiles: [WomanProfile]
    /// Badge and gate numbers. A small observer keeps them current, so the
    /// shell (and every tab under it) doesn't redraw for each meal change.
    @State private var mealStats = ShellMealStats()
    /// Her winter switch (You › Appearance); the season decides the rest.
    @AppStorage(WinterTouch.enabledKey) private var winterEnabled = true
    /// Add meal grows out of the + button (Diagnostics can turn it off).
    @Namespace private var growth
    @AppStorage(RafeSheetGrowth.key) private var addMealGrows = true

    var body: some View {
        let knocks = gk.knocksAll()
        TabView(selection: $selection) {
            HomeDashboardView(
                onOpenProfile: { selection = .profile },
                onAddMeal: { isAddMealPresented = true },
                selectedDayOffset: $homeDayOffset,
                waterExperiencePresented: $waterExperiencePresented,
                onRequestStageSwitch: { stage, birthDate in
                    stageSwitchStage = stage
                    stageSwitchBirthDate = birthDate
                    showsStageSwitch = true
                }
            )
            // With two pages Home stays in view beside Add meal, and answers.
            .environment(\.rafeIsCovered, (isAddMealPresented && !stage.isBook) || isTalkToLogPresented)
            .allowsHitTesting(!isAddMealPresented)
            .rafeTabArrival(isActive: selection == .home)
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(Destination.home)
            .toolbar(.hidden, for: .tabBar)
            .hitchScreen("Home")

            InsightsRoot(
                isVisible: selection == .insights,
                openedFromNotification: insightsOpenedFromNotification,
                onNotificationOpenConsumed: { insightsOpenedFromNotification = false }
            )
                .rafeTabArrival(isActive: selection == .insights)
                .tabItem {
                    Label("Insights", systemImage: "chart.bar")
                }
                .tag(Destination.insights)
                .toolbar(.hidden, for: .tabBar)
                .hitchScreen("Insights")

            YouView()
                .environmentObject(settingsData)
                .rafeTabArrival(isActive: selection == .profile)
                .tabItem {
                    Label("You", systemImage: "person")
                }
                .tag(Destination.profile)
                .toolbar(.hidden, for: .tabBar)
                .hitchScreen("You")
        }
        .background(shellObservers)
        .environment(\.rafeWinter, WinterTouch.isOn(enabled: winterEnabled))
        .onAppear {
            HitchMeter.shared.resumeIfEnabled()
            GardenVisitors.beginIfNeeded()
            settingsData.restore()
            if RafeNotes.opensInsights {
                RafeNotes.opensInsights = false
                insightsOpenedFromNotification = true
                selection = .insights
            }
            handleWidgetRequests()
            reconcileWidgetLogs()
        }
        .task {
            guard !RafeRun.isRehearsal else { return }
            RafeCloudSyncEngine.shared.start(container: modelContext.container, settingsData: settingsData)
        }
        .onChange(of: selection) { _, _ in
            RafePerf.event("Navigation.tabSwitch")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                reconcileWidgetLogs()
                RafePerf.event("CloudSync.foreground")
                guard !RafeRun.isRehearsal else { return }
                Task { await RafeCloudSyncEngine.shared.syncNow() }
            }
        }
        .onChange(of: settingsData.showAddRequested) { _, requested in
            guard requested else { return }
            settingsData.showAddRequested = false
            isAddMealPresented = true
        }
        .onChange(of: settingsData.showTalkRequested) { _, requested in
            guard requested else { return }
            handleTalkRequest()
        }
        .onChange(of: settingsData.focusHomeRequested) { _, requested in
            guard requested else { return }
            settingsData.focusHomeRequested = false
            selection = .home
        }
        .onChange(of: settingsData.focusYouRequested) { _, requested in
            guard requested else { return }
            settingsData.focusYouRequested = false
            // "Log weight" cannot present over the Add sheet.
            if isAddMealPresented { isAddMealPresented = false }
            selection = .profile
        }
        .onChange(of: gk.premium) { _, isPremium in
            if isPremium {
                showPaywall = false
                BloomNotifications.reschedule()
            } else {
                BloomNotifications.cancel()
            }
        }
        .gateHost(
            gate: $gk.pendingGate,
            stats: GateStats(
                flowers: mealStats.loggedDayCount,
                bouquets: mealStats.loggedDayCount / 7,
                knocks: knocks
            )
        ) { showPaywall = true }
        .overlay(alignment: .top) {
            if let chip = gk.pendingChip {
                GateChipView(id: chip) {
                    gk.pendingChip = nil
                    gk.pendingGate = chip
                }
                .padding(.top, 60)
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        if gk.pendingChip == chip {
                            gk.pendingChip = nil
                        }
                    }
                }
            }
        }
        .rafePageSheet(isPresented: $showPaywall) {
            PatronPaywallView(coordinator: paywallCoordinator)
                .rafeCenteredContent()
                .presentationDetents([.large])
                .presentationBackground(Color.rafeLinen)
        }
        .modifier(RafeShellBars { axis in glassBar(axis) })
        .rafePageSheet(isPresented: $isAddMealPresented) {
            // The sheet opens preselected to the current-time meal using
            // the app's existing default-by-time logic, and logs into the
            // day the user is looking at (nil = now for Today).
            AddMealSheet(
                initialMealType: MealDraft.guessedMealType(),
                entryDate: addMealEntryDate,
                onTalk: openTalkFromAddMeal
            )
            .rafeCenteredContent()
            .rafeKeepsPageInView()
            .hitchScreen("Add meal")
            .rafeGrows(from: growth, enabled: addMealGrows)
        }
        .rafePageSheet(isPresented: $showsStageSwitch) {
            if let profile = profiles.max(by: { $0.updatedAt < $1.updatedAt }) {
                StageSwitchFlow(
                    profile: profile,
                    preselectedStage: stageSwitchStage,
                    defaultBirthDate: stageSwitchBirthDate
                )
                .rafeCenteredContent()
            }
        }
        .fullScreenCover(isPresented: $isTalkToLogPresented) {
            TalkToLogView(entryDate: addMealEntryDate)
                .rafeBookContent()
        }
        // A tapped life-stage notification lands on Home with the
        // life-stage tab selected (only when a stage is actually active).
        .onReceive(NotificationCenter.default.publisher(for: NotificationRouter.openLifeStageTab)) { _ in
            let stage = profiles.max { $0.updatedAt < $1.updatedAt }?.activeLifeStage ?? .normal
            guard stage != .normal else { return }
            homeDayOffset = 2
            selection = .home
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeOpenInsights)) { _ in
            RafeNotes.opensInsights = false
            insightsOpenedFromNotification = true
            selection = .insights
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeControlWaterQueued)) { _ in
            reconcileWidgetLogs()
        }
    }

    /// The tabs and the + button: across the bottom, or down the side.
    /// The water screen covers the bottom bar on a phone; the side bar has
    /// its own column and stays.
    private func glassBar(_ axis: Axis) -> some View {
        let isCovered = waterExperiencePresented && axis == .horizontal
        return LiquidGlassBar(
            selection: rafeTabBinding,
            onAdd: { isAddMealPresented = true },
            onTalk: requestTalkToLog,
            mealsToday: mealStats.todayCount,
            growthNamespace: growth,
            axis: axis
        )
        .opacity(isCovered ? 0 : 1)
        .allowsHitTesting(!isCovered)
        .accessibilityHidden(isCovered)
    }

    /// Meals opened while Home shows a past day are logged for that day;
    /// Today keeps the previous "now" behavior exactly. Offset 2 is the
    /// life-stage tab for cycle, pregnancy and nursing, so meals added
    /// there belong to today.
    private var addMealEntryDate: Date? {
        guard homeDayOffset != 0 else { return nil }
        let stage = profiles.max { $0.updatedAt < $1.updatedAt }?.activeLifeStage ?? .normal
        if homeDayOffset == 2 && stage != .normal {
            return nil
        }
        return HomePresenter.date(forDayOffset: homeDayOffset)
    }

    /// Listeners with nothing to draw, kept out of `body`.
    private var shellObservers: some View {
        ShellMealStatsObserver(stats: $mealStats)
            .onReceive(NotificationCenter.default.publisher(for: .rafeOpenHomeToday)) { _ in
                homeDayOffset = 0
                selection = .home
            }
            #if DEBUG
            .task { await rehearse() }
            #endif
    }

    #if DEBUG
    /// Opens the screen the cloud check asked for.
    private func rehearse() async {
        guard let screen = RafeRehearsal.screen else { return }
        try? await Task.sleep(for: .seconds(2.2))
        switch screen {
        case .stage: homeDayOffset = 2
        case .water: NotificationCenter.default.post(name: .rafeOpenWaterExperience, object: nil)
        case .add, .typing, .photo, .scanned, .unknownCode, .labelAim, .labelRead, .packWords, .review, .adjust, .rough, .saving: isAddMealPresented = true
        case .insights, .garden, .macros, .weight, .rhythm: selection = .insights
        case .you, .levels: selection = .profile
        case .logWeight:
            settingsData.showLogWeightRequested = true
            selection = .profile
        case .plans: showPaywall = true
        default: break      // Home opens its own, the start has its own
        }
    }
    #endif

    private func handleWidgetRequests() {
        if settingsData.focusHomeRequested {
            settingsData.focusHomeRequested = false
            selection = .home
        }
        if settingsData.focusYouRequested {
            settingsData.focusYouRequested = false
            selection = .profile
        }
        if settingsData.showAddRequested {
            settingsData.showAddRequested = false
            isAddMealPresented = true
        }
        if settingsData.showTalkRequested {
            handleTalkRequest()
        }
    }

    @MainActor
    private func requestTalkToLog() {
        guard TalkToLogGate.open() else { return }
        isTalkToLogPresented = true
    }

    @MainActor
    private func openTalkFromAddMeal() {
        isAddMealPresented = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            requestTalkToLog()
        }
    }

    @MainActor
    private func handleTalkRequest() {
        settingsData.showTalkRequested = false
        if isAddMealPresented {
            openTalkFromAddMeal()
        } else {
            requestTalkToLog()
        }
    }

    private func reconcileWidgetLogs() {
        let signpost = RafePerf.begin("Widget.reconcile")
        defer { RafePerf.end("Widget.reconcile", signpost) }
        if RafeWidgetSync.consumePending(into: modelContext) {
            NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
        }
        if RafeWidgetSync.consumePendingWater(into: modelContext) {
            NotificationCenter.default.post(name: .rafeWaterChanged, object: nil)
        }
    }

    /// Maps the shell's existing destination state onto the glass bar's
    /// tab type — the TabView tags and Home's profile shortcut stay
    /// untouched.
    private var rafeTabBinding: Binding<RafeTab> {
        Binding(
            get: {
                switch selection {
                case .home: return .home
                case .insights: return .insights
                case .profile: return .you
                }
            },
            set: { newValue in
                switch newValue {
                case .home: selection = .home
                case .insights: selection = .insights
                case .you: selection = .profile
                }
            }
        )
    }
}


// MARK: - Badge numbers, kept off the shell's redraws

struct ShellMealStats: Equatable {
    var loggedDayCount = 0
    var todayCount = 0
}

/// Watches the meal list on the shell's behalf and hands up two numbers
/// only when they change.
private struct ShellMealStatsObserver: View {
    @Query(sort: [SortDescriptor<Meal>(\Meal.createdAt, order: .reverse)])
    private var meals: [Meal]
    @Binding var stats: ShellMealStats
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .onAppear(perform: update)
            .onChange(of: signature) { _, _ in update() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { update() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in update() }
    }

    /// Changes when a meal is added, removed or moved to another day.
    private var signature: [Date] {
        Array(meals.prefix(3).map(\.createdAt)) + [Date(timeIntervalSince1970: Double(meals.count))]
    }

    private func update() {
        let all = MealDayStats.calculate(meals: meals, includePantryTemplates: true)
        let next = ShellMealStats(loggedDayCount: all.loggedDayCount, todayCount: all.todayCount)
        if next != stats { stats = next }
    }
}
