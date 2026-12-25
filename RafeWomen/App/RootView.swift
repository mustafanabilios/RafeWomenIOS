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
    @StateObject private var paywall = PaywallCoordinator()
    @ObservedObject private var gatekeeper = Gatekeeper.shared
    @State private var themeStore = ThemeStore.shared
    @State private var deletionToast: String?
    @State private var launchCurtainHasLifted = LaunchCurtainState.hasLifted
    @State private var showWhatsNew = false
    @State private var recordWhatsNewOnDismiss = false
    /// A route handed over by a Control Center or Siri intent.
    @State private var pendingControlURL: URL?
    @State private var controlRouteHandledAt: Date?
    /// "See Rafe Pro" on the soft ask: open the full plans page once the
    /// soft sheet has fully gone.
    @State private var softAskWantsPlans = false
    @State private var softAskMealCount = FirstPaywallPolicy.mealsBeforeFirstAsk
    @State private var showKindWord = false
    @AppStorage("rafe.whatsNew.lastSeenCatalogID") private var lastSeenWhatsNewID = ""
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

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

    /// Paywall test, B: once her trial or plan has ended, the garden rests
    /// until she opens it again. Only her saved assignment counts, and only
    /// once premium status is known, so nobody else is ever locked out.
    private var isGardenResting: Bool {
        #if DEBUG
        if RafeRehearsal.screen == .resting { return true }
        #endif
        return hasOnboarded
            && PaywallModel.locksApp
            && gatekeeper.hasResolvedPremium
            && !gatekeeper.premium
    }

    private func presentWhatsNewIfReady() {
        let routeHasSettled = controlRouteHandledAt.map { Date().timeIntervalSince($0) > 10 } ?? true
        guard launchCurtainHasLifted,
              hasOnboarded,
              !isGardenResting,
              paywall.activeTrigger == nil,
              !softAskWantsPlans,
              pendingControlURL == nil,
              routeHasSettled,
              lastSeenWhatsNewID != WhatsNewContent.presentationID else { return }
        DispatchQueue.main.async {
            let routeHasSettled = controlRouteHandledAt.map { Date().timeIntervalSince($0) > 10 } ?? true
            guard launchCurtainHasLifted,
                  hasOnboarded,
                  paywall.activeTrigger == nil,
                  !softAskWantsPlans,
                  pendingControlURL == nil,
                  routeHasSettled,
                  lastSeenWhatsNewID != WhatsNewContent.presentationID else { return }
            showWhatsNew = true
        }
    }

    /// Control Center and Siri hand over a route through the App Group, so a
    /// cold launch still lands where the tap asked — never under What's New.
    private func drainControlRoute() {
        if let url = RafeControlStore.takeRoute() { pendingControlURL = url }
        guard let url = pendingControlURL else { return }
        guard hasOnboarded else { pendingControlURL = nil; return } // ignore during onboarding
        guard launchCurtainHasLifted, paywall.activeTrigger == nil else { return } // retry when clear
        pendingControlURL = nil
        controlRouteHandledAt = .now
        let delay: Double
        if showWhatsNew { // What's New waits for the next normal launch
            recordWhatsNewOnDismiss = false
            showWhatsNew = false
            delay = 0.45
        } else {
            delay = 0.05
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { handleIncomingURL(url) }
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

    private func migrateWeightHistory() {
        do {
            let legacyEntries = try modelContext.fetch(FetchDescriptor<WeightEntry>())
            let records = legacyEntries.map {
                WeightRecord(id: $0.id, date: $0.loggedAt, kg: $0.weightKilograms)
            }
            WeightStore.shared.migrateLegacyOnce(
                onboardingEntries: onboardingData.legacyWeightsForMigration,
                swiftDataEntries: records
            )
            onboardingData.legacyWeightsForMigration = []
            for entry in legacyEntries { modelContext.delete(entry) }
            if modelContext.hasChanges { try modelContext.save() }
            onboardingData.persist()
        } catch {
            // Keep legacy rows intact so a later launch can retry migration.
        }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if isGardenResting {
                GardenRestingView()
                    .rafeCenteredContent()
                    .transition(.opacity)
            } else if hasOnboarded {
                MainShellView()
                    .transition(.opacity)
            } else {
                OnboardingV2Container()
                    .rafeBookContent()
                    .transition(.opacity)
            }
        }
        #if DEBUG
        .background { RafeRehearsalNote() }
        #endif
        .animation(.easeInOut(duration: 0.25), value: hasOnboarded)
        .animation(.easeInOut(duration: 0.25), value: isGardenResting)
        .environmentObject(onboardingData)
        .environmentObject(paywall)
        .environment(themeStore)
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealLogged)) { _ in
            // Let the review sheet close and the meal land on Home first.
            // FirstPaywallPolicy decides whether Pro may be mentioned at all.
            Task {
                try? await Task.sleep(for: .seconds(2))
                await offerFirstPaywallIfDue()
                offerKindWordIfDue()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeWeeklyAnalysisLimitReached)) { _ in
            // Never in the first session: the Add meal whisper explains it.
            guard !RafeSession.isFirstSession, !isGardenResting else { return }
            Task { await evaluatePaywall(.weeklyLimit) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafePremiumChanged)) { notification in
            guard notification.object as? Bool == true else { return }
            paywall.activeTrigger = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeLaunchCurtainLifted)) { _ in
            launchCurtainHasLifted = true
            presentWhatsNewIfReady()
            Task { await offerFirstPaywallIfDue() }
        }
        // The full plans page. The first mention of Pro (.firstBloom) is
        // never this cover; it is the soft sheet below.
        .fullScreenCover(item: plansCoverItem) { trigger in
            PatronPaywallView(coordinator: paywall)
                .rafeBookContent()
                .onAppear {
                    RafeAnalytics.capture("paywall_viewed", ["screen": "patron", "source": trigger.rawValue])
                }
        }
        // The first mention of Pro: a calm Rafe bottom sheet after 3 meals.
        .rafeSheet(item: softAskSheetItem, onDismiss: { softAskDismissed() }) { _ in
            softAskSheetContent
        }
        // A kind word, right after a meal lands on her 3rd, 10th and 30th day.
        .kindWordHost(show: $showKindWord)
        .rafePageSheet(isPresented: $showWhatsNew, onDismiss: {
            if recordWhatsNewOnDismiss {
                lastSeenWhatsNewID = WhatsNewContent.presentationID
            }
            recordWhatsNewOnDismiss = false
            if paywall.activeTrigger == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    presentWhatsNewIfReady()
                }
            }
        }) {
            WhatsNewView {
                recordWhatsNewOnDismiss = true
                showWhatsNew = false
            }
            .presentationDetents([.large])
            .presentationBackground(Theme.background)
        }
        .onChange(of: hasOnboarded) { _, isOnboarded in
            if isOnboarded { presentWhatsNewIfReady() }
        }
        .onChange(of: launchCurtainHasLifted) { _, hasLifted in
            if hasLifted {
                drainControlRoute()
                presentWhatsNewIfReady()
            }
        }
        .onChange(of: paywall.activeTrigger) { _, trigger in
            if trigger != nil {
                if showWhatsNew {
                    recordWhatsNewOnDismiss = false
                    showWhatsNew = false
                }
            } else {
                drainControlRoute()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    presentWhatsNewIfReady()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeDataDeletionComplete)) { notification in
            guard let message = notification.object as? String else { return }
            withAnimation(.rafeFade) { deletionToast = message }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.rafeFade) { deletionToast = nil }
            }
        }
        .overlay(alignment: .top) {
            if let deletionToast {
                Text(deletionToast)
                    .font(.themeSerif(size: 13, weight: .semibold).italic())
                    .foregroundStyle(Color.rafeOnBrand)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.rafeBrand))
                    .shadow(color: Color.rafeStroke.opacity(0.14), radius: 12, y: 6)
                    .padding(.top, 60)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .task {
            RafeFeedback.warmUp()
            await refreshEntitlements()
            await RafeSubscriptionPulse.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            handleScenePhase(phase)
        }
        .onChange(of: themeStore.selectedThemeID) { _, _ in
            NotificationCenter.default.post(name: .rafeWidgetRepublish, object: nil)
        }
        .onAppear {
            // A fresh install never sees What's New for the build it
            // installed; only people who already had Rafe do.
            if !hasOnboarded, lastSeenWhatsNewID.isEmpty {
                lastSeenWhatsNewID = WhatsNewContent.presentationID
            }
            _ = KeyboardMetrics.shared
            onboardingData.restore()
            migrateWeightHistory()
            drainControlRoute()
            presentWhatsNewIfReady()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeControlRoute)) { _ in
            drainControlRoute()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeReset)) { _ in
            profiles.first?.isOnboardingComplete = false
        }
        .onOpenURL(perform: handleOpenURL)
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
        .launchCurtain()
    }

    /// The full plans page. `.firstBloom` is the soft sheet, never this cover.
    private var plansCoverItem: Binding<PaywallTrigger?> {
        Binding(
            get: { launchCurtainHasLifted && paywall.activeTrigger != .firstBloom ? paywall.activeTrigger : nil },
            set: { newValue in if newValue == nil { paywall.activeTrigger = nil } }
        )
    }

    /// The soft sheet's item, driven by the coordinator's trigger.
    private var softAskSheetItem: Binding<PaywallTrigger?> {
        Binding(
            get: { launchCurtainHasLifted && paywall.activeTrigger == .firstBloom ? paywall.activeTrigger : nil },
            set: { newValue in
                guard newValue == nil, paywall.activeTrigger == .firstBloom else { return }
                // A swipe down counts as "Not now".
                if softAskWantsPlans { paywall.activeTrigger = nil } else { paywall.declined() }
            }
        )
    }

    private var softAskSheetContent: PaywallSoftAskSheet {
        PaywallSoftAskSheet(
            mealCount: softAskMealCount,
            onSeePro: {
                softAskWantsPlans = true
                paywall.activeTrigger = nil
            },
            onLater: { paywall.declined() }
        )
    }

    /// After the soft sheet has fully gone: "See Rafe Pro" opens the plans.
    private func softAskDismissed() {
        guard softAskWantsPlans else { return }
        softAskWantsPlans = false
        paywall.activeTrigger = .upgradeFromSoftAsk
    }

    private func refreshEntitlements() async {
        await Gatekeeper.shared.refresh()
        await PatronStore.shared.refresh()
    }

    private func evaluatePaywall(_ trigger: PaywallTrigger) async {
        await refreshEntitlements()
        paywall.evaluate(trigger, isPro: Gatekeeper.shared.premium)
    }

    private func handleScenePhase(_ phase: ScenePhase) {
        if phase == .background { RafeSession.noteBackgrounded() }
        guard phase == .active else { return }
        RafeSession.noteActive()
        drainControlRoute()
        Task {
            await refreshEntitlements()
            await RafeSubscriptionPulse.refresh()
            await offerFirstPaywallIfDue(entitlementsRefreshed: true)
        }
    }

    private func loggedMealCount() -> Int {
        (try? modelContext.fetchCount(
            FetchDescriptor<Meal>(predicate: #Predicate<Meal> { !$0.isPantryTemplate })
        )) ?? 0
    }

    /// Distinct days with a logged meal, from her latest 300 meals.
    private func loggedDayCount() -> Int {
        var descriptor = FetchDescriptor<Meal>(
            predicate: #Predicate<Meal> { !$0.isPantryTemplate },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 300
        let meals = (try? modelContext.fetch(descriptor)) ?? []
        let calendar = Calendar.current
        return Set(meals.map { calendar.startOfDay(for: $0.createdAt) }).count
    }

    /// The kind-word moment: a meal has just landed on Home and nothing else
    /// is on screen. It never stacks on Pro, What's New or a widget route,
    /// and RatingMoments keeps it to her 3rd, 10th and 30th day at most.
    private func offerKindWordIfDue() {
        let routeHasSettled = controlRouteHandledAt.map { Date().timeIntervalSince($0) > 10 } ?? true
        guard hasOnboarded,
              !isGardenResting,
              launchCurtainHasLifted,
              paywall.activeTrigger == nil,
              !showWhatsNew,
              !softAskWantsPlans,
              !showKindWord,
              pendingControlURL == nil,
              routeHasSettled,
              RafePresentation.isClear,
              RatingMoments.shouldAskAfterMeal(loggedDays: loggedDayCount()) else { return }
        showKindWord = true
    }

    /// The first mention of Pro, only when FirstPaywallPolicy allows it and
    /// nothing else is on screen. If the moment isn't calm, it waits for the
    /// next return to Rafe or the next meal.
    private func offerFirstPaywallIfDue(entitlementsRefreshed: Bool = false) async {
        guard FirstPaywallPolicy.isDue(loggedMeals: loggedMealCount()) else { return }
        if !entitlementsRefreshed { await refreshEntitlements() }
        let routeHasSettled = controlRouteHandledAt.map { Date().timeIntervalSince($0) > 10 } ?? true
        let count = loggedMealCount()
        guard FirstPaywallPolicy.isDue(loggedMeals: count),
              launchCurtainHasLifted,
              hasOnboarded,
              !isGardenResting,
              paywall.activeTrigger == nil,
              !showWhatsNew,
              !softAskWantsPlans,
              pendingControlURL == nil,
              routeHasSettled,
              RafePresentation.isClear else { return }
        softAskMealCount = count
        paywall.evaluate(.firstBloom, isPro: Gatekeeper.shared.premium)
    }

    private func handleOpenURL(_ url: URL) {
        handleIncomingURL(url)
    }

    /// The app's one router for `rafe://` links, shared by the widgets and the
    /// rest of the app. The widgets never write data: they hand over a route.
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "rafe" else { return }
        switch url.host?.lowercased() {
        case "home":
            onboardingData.focusHomeRequested = true
        case "water":
            onboardingData.focusHomeRequested = true
            if url.path.lowercased() == "/add" {
                let milliliters = widgetWaterMilliliters(from: url)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .rafeWidgetAddWater,
                                                    object: milliliters)
                }
            } else {
                NotificationCenter.default.post(name: .rafeOpenWaterExperience, object: nil)
            }
        case "add", "meal":
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if queryItems.contains(where: { $0.name == "talk" && $0.value == "1" }) {
                guard hasOnboarded else { return }
                onboardingData.showTalkRequested = true
                return
            }
            let rawType = queryItems.first(where: { $0.name == "type" })?.value
            onboardingData.addPresetType = widgetMealType(rawType)
            onboardingData.addOpenCameraRequested = queryItems.first(where: { $0.name == "camera" })?.value == "1"
            onboardingData.showAddRequested = true
        case "weight":
            onboardingData.focusYouRequested = true
            onboardingData.showLogWeightRequested = true
        case "window":
            onboardingData.focusYouRequested = true
            onboardingData.showWindowRequested = true
        default:
            break
        }
    }

    private func widgetWaterMilliliters(from url: URL) -> Int {
        let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "ml" })?
            .value
        let requested = raw.flatMap { Int($0) } ?? 250
        return min(max(requested, 1), 2000)
    }
}