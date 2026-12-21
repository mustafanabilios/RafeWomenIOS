//
//  HomeDashboardView.swift
//  RafeWomen
//
//  The real Home dashboard, redesigned to the v2 spec: greeting header,
//  life-stage pill, three-day switcher, a combined progress card, and
//  a per-meal-type row list. The daily target is still computed through
//  the versioned nutrition calculator and persisted for today; meals
//  come from the repository; past days read their stored target. All
//  numbers remain educational estimates. Logic lives in
//  HomePresentationModel — this file only presents it.
//
// STAGE RELINK AUDIT: RafeOnboardingData() had 3 constructions (OnboardingV2Container,
// MainShellView, HomeDashboardView); the extra instances are removed and RootView now
// owns the sole shared store. Home had @StateObject paywallData plus cached @State
// DailyTarget snapshots (todaysTarget/pastTarget); paywallData is now the shared
// EnvironmentObject, today's target is recomputed from it, and past targets are
// direct date reads. No stage-derived model is cached across profile commits.
// There were no @State copies of stage, goal, activity, cycleStart, week, computed
// stage-card models, or note text, and no onAppear snapshots of those values.

import SwiftUI
import SwiftData
import UIKit

struct HomeDashboardView: View {

    private final class HomeMemo {
        var mealsKey: Int?
        var flowerCount = 0
        var loggedDayDates: [Date] = []

        func refreshMeals(_ meals: [Meal]) {
            var hasher = Hasher()
            hasher.combine(meals.count)
            for meal in meals {
                hasher.combine(meal.id)
                hasher.combine(meal.createdAt)
                hasher.combine(meal.isPantryTemplate)
            }
            let key = hasher.finalize()
            guard mealsKey != key else { return }

            let days = Set(meals.map { Calendar.current.startOfDay(for: $0.createdAt) })
            flowerCount = days.count
            loggedDayDates = Array(days)
            mealsKey = key
        }
    }

    private struct HomeHydrationCardHost: View {
        let store: WaterStore
        let celebrateToken: Int
        let glowToken: Int
        let isSource: Bool
        let heroAtScreen: Bool
        let heroNamespace: Namespace.ID
        let onOpen: () -> Void
        let onAdd: (Int) -> Void
        let onSqueeze: () -> Void

        var body: some View {
            WaterHomeCard(
                consumed: store.consumedToday,
                goal: store.goal,
                visualLevel: store.visualLevel,
                celebrateToken: celebrateToken,
                glowToken: glowToken,
                isSource: isSource,
                heroAtScreen: heroAtScreen,
                heroNamespace: heroNamespace,
                onOpen: onOpen,
                onAdd: onAdd,
                onSqueeze: onSqueeze
            )
            .onAppear { WaterDiagnostics.markHomeRendered() }
            .onDisappear { WaterDiagnostics.clearHomeRendered() }
        }
    }

    var onOpenProfile: () -> Void
    var onAddMeal: () -> Void
    /// Lives in the shell so the floating Add button can log into the
    /// day Home is currently showing. 0 = Today, 1 = Yesterday, 2 = 2
    /// days ago.
    @Binding var selectedDayOffset: Int
    @Binding var waterExperiencePresented: Bool
    /// Opens the stage-switch flow (e.g. from the baby-arrival card).
    /// The date defaults the new stage's missing-date ask.
    var onRequestStageSwitch: (LifeStage, Date?) -> Void = { _, _ in }

    @Environment(\.rafeWinter) private var isWinter
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthService.self) private var authService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var data: RafeOnboardingData
    @ObservedObject private var gk = Gatekeeper.shared

    @Query private var profiles: [WomanProfile]
    @Query(sort: [SortDescriptor(\Meal.createdAt, order: .reverse)])
    private var allMeals: [Meal]

    @Query private var periodLogModels: [PeriodLog]

    @State private var isExplanationPresented = false
    @State private var editingMeal: Meal?
    @State private var expandedPeriods: Set<MealType> = []
    @State private var plotCascadeToken = UUID()
    @State private var portionMeal: Meal?
    @AppStorage("rafe.portion.hintShown") private var portionHintShown = false
    @State private var homeEcho: String? = nil
    @State private var showHistory = false
    @AppStorage(WaterGate.key) private var waterEnabled = true
    @Namespace private var waterHeroNamespace
    @State private var waterStore: WaterStore?
    @State private var heroAtScreen = false
    @State private var waterCelebrateToken = 0
    @State private var waterGlowToken = 0
    @State private var waterToast: String?
    @State private var waterToastToken = UUID()
    @State private var showWaterUndo = false
    @State private var waterUndoToken = UUID()
    @State private var milestone: SeedMilestone?
    @State private var showHarvest = false
    @State private var showGrace = false
    @State private var showPlans = false
    @State private var showKind = false
    @State private var memo = HomeMemo()

    private var profile: WomanProfile? {
        profiles.max { $0.updatedAt < $1.updatedAt }
    }

    /// "Your first plate" shows on Today until her first meal is logged.
    private var showsFirstPlateCard: Bool {
        selectedDayOffset == 0 && !allMeals.contains { !$0.isPantryTemplate }
    }

    private var lifeStage: LifeStage {
        YouLogic.lifeStage(data.stage, fallback: profile?.activeLifeStage ?? .normal)
    }

    private var liveProfileSnapshot: WomanProfileSnapshot? {
        guard let profile else { return nil }
        return YouLogic.liveSnapshot(from: data, fallback: profile.makeSnapshot())
    }

    private var stageChipTitle: String {
        YouLogic.stageTitle(data.stage, week: data.week) + " · " +
            YouLogic.goalName(data.goal, stage: lifeStage, babyAgeWeeks: currentNursingWeeks)
    }

    private var stageChipIcon: String {
        switch lifeStage {
        case .normal: "leaf.fill"
        case .cycle: "arrow.2.circlepath"
        case .pregnant: "heart"
        case .breastfeeding: "leaf"
        }
    }

    /// True when the third slot is the life-stage mini-app tab and it
    /// is the one showing. Normal users never see this.
    private var isLifeStageTab: Bool {
        selectedDayOffset == 2 && lifeStage != .normal
    }

    private var dayTabs: [HomeDayTabOption] {
        HomePresenter.dayTabOptions(for: lifeStage, now: .now)
    }

    private var lifeStageRepository: LifeStageRepository {
        PersistentLifeStageRepository(modelContext: modelContext)
    }

    /// The real current pregnancy week: from the card's due date when
    /// the user has set one, otherwise the stored onboarding week.
    private var currentPregnancyWeek: Int? {
        guard lifeStage == .pregnant else { return nil }
        if let dueDate = lifeStageRepository.pregnancySettings().dueDate {
            return PregnancyEngine.snapshot(now: .now, dueDate: dueDate).week
        }
        return Int(data.week.rounded())
    }

    /// The baby's real age in weeks: from the card's birth date when
    /// set, otherwise derived from the stored onboarding month estimate.
    private var currentNursingWeeks: Int? {
        guard lifeStage == .breastfeeding else { return nil }
        if let birthDate = lifeStageRepository.nursingSettings().babyBirthDate {
            return NursingEngine.snapshot(now: .now, birthDate: birthDate).ageWeeks
        }
        if let months = liveProfileSnapshot?.babyAgeMonths {
            return Int((Double(months) * 30.44 / 7.0).rounded(.down))
        }
        return nil
    }

    /// One calculation feeds the Home summary and the life-stage tab,
    /// including the stage extra used by its explanatory note.
    private var todayTargetCalculation: DailyTargetCalculation? {
        guard let profile else { return nil }
        var snapshot = YouLogic.liveSnapshot(from: data, fallback: profile.makeSnapshot())
        if lifeStage == .pregnant, let week = currentPregnancyWeek {
            snapshot.pregnancyWeek = week
        }
        if lifeStage == .breastfeeding {
            snapshot.babyAgeWeeks = currentNursingWeeks
        }
        return DailyTargetService.calculate(for: snapshot, date: .now)
    }

    private var adjustedStageTarget: (total: Int, extra: Int)? {
        guard let calculation = todayTargetCalculation else { return nil }
        return (Int(calculation.target.estimatedCalories.rounded()), calculation.stageExtra)
    }

    /// The cycle day the card shows — recomputed from the logged
    /// period starts, so the pill matches the card the moment a period
    /// is logged or edited. Nil when nothing is logged yet.
    private var currentCycleDay: Int? {
        guard lifeStage == .cycle else { return nil }
        let logs = periodLogModels.map {
            PeriodLogRecord(id: $0.id, startDate: $0.startDate, endDate: $0.endDate)
        }
        if logs.isEmpty, let cycleStart = data.cycleStart {
            let length = liveProfileSnapshot?.cycleLengthDays ?? 28
            return HomePresenter.cycleDay(from: cycleStart, on: .now, length: max(length, 1))
        }
        guard !logs.isEmpty else { return nil }
        return CycleEngine.snapshot(
            now: .now,
            logs: logs,
            settings: lifeStageRepository.cycleSettings()
        ).dayOfCycle
    }

    private var selectedDate: Date {
        HomePresenter.date(forDayOffset: selectedDayOffset)
    }

    private func refreshMealMemo() {
        let signpost = RafePerf.begin("Home.mealMemo")
        memo.refreshMeals(allMeals)
        RafePerf.end("Home.mealMemo", signpost)
    }

    private var seedFlowerCount: Int { memo.flowerCount }

    private var seedMealCount: Int { allMeals.count }

    private var seedProgramActive: Bool {
        !gk.premium && gk.seedDay <= 14
    }

    private var loggedDayDates: [Date] { memo.loggedDayDates }

    private var mostKnockedGate: (title: String, count: Int)? {
        GateID.allCases
            .map { (id: $0, count: gk.knocksTotal($0)) }
            .filter { $0.count > 0 }
            .max { $0.count < $1.count }
            .map { (title: GateSpec.spec($0.id).title, count: $0.count) }
    }

    private var gardenPatternLine: String {
        let grouped = Dictionary(grouping: allMeals) {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let favorite = grouped.filter({ !$0.key.isEmpty }).max(by: { $0.value.count < $1.value.count })?.key {
            return "Your most-loved plate: \(favorite)."
        }
        return "Every flower here grew from a day you chose to log."
    }

    /// The meals and totals the life-stage tab's section shows —
    /// always today's, regardless of which slot is selected.
    private var todaysMeals: [Meal] {
        HomePresenter.meals(on: HomePresenter.date(forDayOffset: 0), from: allMeals)
    }

    private var todaysMealTotals: HomeDayTotals {
        HomePresenter.totals(for: todaysMeals)
    }

    private var stageRemainingCalories: Double {
        guard let adjusted = adjustedStageTarget else { return 0 }
        return Double(adjusted.total) - todaysMealTotals.calories
    }

    private var stageIsOverTarget: Bool {
        stageRemainingCalories < 0
    }

    private var trimesterOrdinal: String {
        guard let week = currentPregnancyWeek else { return "first" }
        switch LifeStageClinicalConfig.Pregnancy.trimester(forWeek: week) {
        case .first: return "first"
        case .second: return "second"
        case .third: return "third"
        }
    }

    private var stageMealsNote: String {
        switch lifeStage {
        case .pregnant:
            if let extra = adjustedStageTarget?.extra, extra > 0 {
                return "Includes +\(extra) kcal for your \(trimesterOrdinal) trimester"
            }
            return "Meals for today"
        case .breastfeeding:
            if let extra = adjustedStageTarget?.extra, extra > 0 {
                return "Includes +\(extra) kcal for nursing"
            }
            return "Meals for today"
        case .normal, .cycle:
            return "Meals for today"
        }
    }

    private var isToday: Bool {
        selectedDayOffset == 0
    }

    private var todaysTarget: DailyTarget? {
        todayTargetCalculation?.target
    }

    /// Past days read the saved target for that date; the current target
    /// is always recalculated from the shared profile store.
    private var pastTarget: DailyTarget? {
        guard !isToday else { return nil }
        return (try? DailyTargetRepository(modelContext: modelContext).target(on: selectedDate)) ?? nil
    }

    private var displayTarget: DailyTarget? {
        isToday ? todaysTarget : (pastTarget ?? todaysTarget)
    }

    private var selectedMeals: [Meal] {
        HomePresenter.meals(on: selectedDate, from: allMeals)
    }

    var body: some View {
        let _ = refreshMealMemo()
        ZStack {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let target = displayTarget
                let mealsForDay = selectedMeals
                let totals = HomePresenter.totals(for: mealsForDay)
                let flowers = seedFlowerCount

                GeometryReader { proxy in
                    Color.clear
                        .preference(
                            key: ScrollOffsetKey.self,
                            value: proxy.frame(in: .named("pullspace")).minY
                        )
                        .background(PullScrollBounceDisabler().frame(width: 0, height: 0))
                }
                .frame(height: 1)
                .opacity(0)
                .accessibilityHidden(true)

                HomeHeader(
                    name: YouLogic.displayName(data),
                    action: onOpenProfile
                )

                // Paywall test, B: while her free trial runs.
                if PaywallModel.assigned == .test || PaywallModel.forced == .test {
                    TrialCountdownCard()
                }

                if seedProgramActive {
                    SeedTickerView(seedDay: gk.seedDay, flowers: flowers)
                        .padding(.top, 10)
                    GardenValueStrip(
                        flowers: flowers,
                        meals: seedMealCount,
                        bouquets: flowers / 7
                    )
                    .padding(.top, 10)
                }

                LifeStagePill(
                    model: HomeStagePillModel(
                        text: stageChipTitle,
                        iconName: stageChipIcon,
                        isCycleDayUnknown: lifeStage == .cycle && currentCycleDay == nil
                    ),
                    action: onOpenProfile
                )
                .padding(.top, 14)

                DaySwitcher(selection: $selectedDayOffset, options: dayTabs)
                    .padding(.top, 22)

                Group {
                    if isLifeStageTab {
                        if showsBabyArrivalCard {
                            babyArrivalCard
                                .padding(.top, 18)
                                .transition(.opacity)
                        }

                        LifeStageCardContainer(stage: lifeStage, profile: profile)
                            .padding(.top, 6)
                            .transition(.opacity)

                        graceCard
                            .padding(.top, 16)
                            .transition(.opacity)

                        stageMealsSection
                            .padding(.top, 24)
                            .transition(.opacity)
                    } else {
                        if showsFirstPlateCard {
                            FirstPlateCard(
                                onType: { onAddMeal() },
                                onSnap: {
                                    data.addOpenCameraRequested = true
                                    onAddMeal()
                                },
                                onSay: { data.showTalkRequested = true }
                            )
                            .padding(.top, 18)
                            .transition(.opacity)
                        }

                        DailySummaryCard(
                            totals: totals,
                            target: target,
                            onInfo: { isExplanationPresented = true },
                            isInfoEnabled: target != nil,
                            hasMeals: !mealsForDay.isEmpty,
                            growthMeals: allMeals
                        )
                        .padding(.top, 18)
                        .transition(.opacity)

                        graceCard
                            .padding(.top, 16)
                            .transition(.opacity)

                        VStack(alignment: .leading, spacing: 4) {
                            mealListControl(for: mealsForDay)
                            mealPlots(for: mealsForDay)
                        }
                        .padding(.top, 12)
                        .transition(.opacity)
                    }
                }
                .overlay(alignment: .top) {
                    if seedProgramActive, let m = milestone {
                        MilestoneToast(m: m) {
                            SeedMilestones.mark(m)
                            SeedMilestones.lastToastDay = SeedMilestones.dayKey()
                            if m == .day10 { BloomForecast.scheduleOnce() }
                            milestone = nil
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .zIndex(1)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isLifeStageTab)

                if WaterGate.enabled, waterEnabled, let waterStore {
                    HomeHydrationCardHost(
                        store: waterStore,
                        celebrateToken: waterCelebrateToken,
                        glowToken: waterGlowToken,
                        isSource: !heroAtScreen,
                        heroAtScreen: heroAtScreen,
                        heroNamespace: waterHeroNamespace,
                        onOpen: openWaterExperience,
                        onAdd: { _ = addWater($0) },
                        onSqueeze: squeezeWaterBottle
                    )
                    .padding(.top, 24)
                }
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 160)
        }
        .reportsScrollActivity()
        .modifier(PullToSearch(showHistory: $showHistory))
        .pullToSearchDepth(progress: showHistory ? 1 : 0, reduceMotion: reduceMotion)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .background {
            // In winter a cooler light and the day's first snow sit behind
            // the greeting; the content scrolls over them, still.
            ZStack(alignment: .top) {
                Theme.background
                if isWinter {
                    HomeWinterSky()
                        .frame(height: 250)
                }
            }
            .ignoresSafeArea()
        }
        .accessibilityHidden(waterExperiencePresented)

        if WaterGate.enabled, waterEnabled, let waterStore, waterExperiencePresented {
            WaterExperienceView(
                store: waterStore,
                celebrateToken: waterCelebrateToken,
                glowToken: waterGlowToken,
                heroAtScreen: heroAtScreen,
                heroNamespace: waterHeroNamespace,
                onClose: closeWaterExperience,
                onAddWater: addWater,
                onUndoWater: undoLastWater,
                onGoalChanged: refreshWidgetSnapshot,
                showUndo: $showWaterUndo
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .zIndex(40)
        }

        if WaterGate.enabled, waterEnabled, let waterToast {
            WaterToast(text: waterToast)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .zIndex(80)
        }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeOpenWaterExperience)) { _ in
            guard WaterGate.enabled, waterEnabled else { return }
            openWaterExperience()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeWidgetAddWater)) { notification in
            guard let milliliters = notification.object as? Int else { return }
            _ = addWater(milliliters)
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeWaterChanged)) { _ in
            // Rows are already saved by the drain: refresh, never re-insert.
            waterStore?.refresh()
            refreshWidgetSnapshot()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeWidgetRepublish)) { _ in
            refreshWidgetSnapshot()
        }
        // The kind word is a bottom sheet now, so it is asked only after the
        // harvest cover has fully gone (a sheet cannot open mid-dismissal).
        .fullScreenCover(isPresented: $showHarvest, onDismiss: presentPendingHarvestKindWord) {
            HarvestMomentView(
                days: min(gk.seedDay, 21),
                flowers: seedFlowerCount,
                meals: seedMealCount,
                bouquets: seedFlowerCount / 7,
                streak: HarvestLogic.longestStreak(loggedDayDates),
                patternLine: gardenPatternLine,
                topKnock: mostKnockedGate,
                onOpenGate: {
                    HarvestLogic.choice = "premium"
                    GraceLogic.registerOpen()
                    showHarvest = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        showPlans = true
                    }
                },
                onKeepFree: {
                    // No kind-word ask here: right after a choice about Pro is
                    // the wrong moment. It comes after a meal lands instead.
                    HarvestLogic.choice = "free"
                    GraceLogic.registerOpen()
                    showHarvest = false
                }
            )
            .rafeCenteredContent()
        }
        .sheet(isPresented: $showPlans) {
            PaywallV2View(
                onBack: { showPlans = false },
                onFinish: { showPlans = false },
                stats: {
                    GateStats(
                        flowers: seedFlowerCount,
                        bouquets: seedFlowerCount / 7,
                        knocks: gk.knocksAll()
                    )
                }
            )
            .environmentObject(data)
            .rafeCenteredContent()
            .presentationDetents([.large])
            .presentationBackground(Color.rafeSurf)
        }
        .sheet(isPresented: $isExplanationPresented) {
            TargetExplanationSheet(explanation: displayTarget?.explanation ?? "")
                .rafeCenteredContent()
        }
        .sheet(item: $editingMeal) { meal in
            MealQuickEditSheet(meal: meal) {
                try? MealRepository(modelContext: modelContext).update(meal)
            }
            .rafeCenteredContent()
        }
        .sheet(item: $portionMeal) { meal in
            PortionAdjustSheet(meal: meal)
                .rafeCenteredContent()
        }
        .task(id: portionHintType) {
            guard portionHintType != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            portionHintShown = true
        }
        .task(id: profile?.updatedAt) {
            if WaterGate.enabled, waterEnabled {
                connectWaterStore()
            }
            refreshRootIndex()
            refreshTarget(for: profile)
            refreshWidgetSnapshot()
        }
        .onChange(of: waterExperiencePresented) { _, presented in
            guard !presented, heroAtScreen else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                heroAtScreen = false
            }
        }
        .onChange(of: waterEnabled) { _, enabled in
            guard WaterGate.enabled == enabled else { return }
            if enabled {
                connectWaterStore()
            } else {
                waterExperiencePresented = false
                heroAtScreen = false
                waterStore = nil
                waterToast = nil
                showWaterUndo = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeProfileChanged)) { _ in
            selectedDayOffset = 0
            refreshTarget(for: profile)
            data.objectWillChange.send()
            refreshWidgetSnapshot()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in
            DispatchQueue.main.async {
                refreshRootIndex()
                refreshWidgetSnapshot()
            }
        }
        .onChange(of: lifeStage) { _, newStage in
            if WaterGate.enabled, waterEnabled {
                connectWaterStore(defaultGoal: Int(HydrationGoal.milliliters(for: newStage).rounded()))
            }
            refreshWidgetSnapshot()
            // The stage tab only exists for cycle, pregnancy and
            // nursing; switching to normal returns Home to Today.
            guard newStage == .normal, selectedDayOffset == 2 else { return }
            if reduceMotion {
                selectedDayOffset = 0
            } else {
                withAnimation(.easeInOut(duration: 0.25)) {
                    selectedDayOffset = 0
                }
            }
        }
        .onChange(of: currentCycleDay) { _, _ in refreshWidgetSnapshot() }
        .onAppear {
            snapWaterHero()
            RafePerf.event("Home.appear")
            evaluateHarvestState()
            evaluateSeedMilestone()
            presentPendingHarvestKindWord()
            refreshWidgetSnapshot()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                evaluateHarvestState()
                evaluateSeedMilestone()
                refreshWidgetSnapshot()
            } else if phase == .background {
                snapWaterHero()
                WaterDiagnostics.clearHomeRendered()
            }
        }
        .onChange(of: seedFlowerCount) { _, _ in
            evaluateHarvestState()
            evaluateSeedMilestone()
        }
        .onChange(of: gk.premium) { _, isPremium in
            refreshWidgetSnapshot()
            if isPremium {
                showHarvest = false
                showGrace = false
            } else {
                evaluateHarvestState()
            }
        }
        .kindWordHost(show: $showKind)
        .overlay(alignment: .top) {
            if let echo = homeEcho {
                Text(echo)
                    .font(.themeSerif(size: 12.5, weight: .semibold).italic())
                    .foregroundStyle(Color.rafeOnBrand)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background {
                        Capsule()
                            .fill(Color.rafeBrand)
                            .shadow(color: Color.rafeStroke.opacity(0.14), radius: 12, y: 6)
                    }
                    .padding(.top, 58)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            if showHistory {
                HistoryPanel(show: $showHistory)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(reduceMotion ? .opacity : .move(edge: .top))
                    .zIndex(50)
            }
        }
    }

    @ViewBuilder
    private var graceCard: some View {
        if showGrace && !gk.premium {
            GraceCardView(
                flowers: seedFlowerCount,
                knockTitle: mostKnockedGate?.title,
                onOpen: {
                    GraceLogic.registerOpen()
                    showGrace = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        showPlans = true
                    }
                },
                onDismiss: {
                    GraceLogic.registerDismiss()
                    withAnimation(.rafeFade) { showGrace = false }
                }
            )
            .padding(.horizontal, 20)
            .padding(.top, 10)
        }
    }

    private func presentPendingHarvestKindWord() {
        guard UserDefaults.standard.bool(forKey: "rafe.rate.harvestPending"),
              RatingMoments.shouldAskHarvest() else { return }
        UserDefaults.standard.set(false, forKey: "rafe.rate.harvestPending")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showKind = true }
    }

    private func evaluateHarvestState() {
        guard !gk.premium, !showHarvest, !showPlans else {
            if gk.premium { showGrace = false }
            return
        }
        if HarvestLogic.shouldTrigger(seedDay: gk.seedDay, loggedDays: seedFlowerCount) {
            showGrace = false
            showHarvest = true
            return
        }
        guard HarvestLogic.choice != nil,
              GraceLogic.shouldAsk(free: true) else { return }
        showGrace = true
    }

    private func evaluateSeedMilestone() {
        guard seedProgramActive, !showHarvest, !showGrace, !showPlans, milestone == nil,
              let next = SeedMilestones.pending(
                flowers: seedFlowerCount,
                bouquets: seedFlowerCount / 7,
                seedDay: gk.seedDay
              ) else { return }
        milestone = next
    }

    // MARK: - Meals list

    private func mealPlots(for meals: [Meal]) -> some View {
        let byType = Dictionary(grouping: meals, by: \.mealType)
        return VStack(spacing: 10) {
            ForEach(MealType.allCases) { type in
                plotCard(for: type, from: byType[type] ?? [])
            }
        }
    }

    /// Quiet section label with the pill that opens or closes every plot.
    private func mealListControl(for meals: [Meal]) -> some View {
        let open = plotsAllExpanded(in: meals)
        return HStack(alignment: .center, spacing: 8) {
            Text("Meals")
                .rafeEyebrow()
                .foregroundStyle(Theme.textSecondary)

            Spacer(minLength: 8)

            Button { setAllPlots(open: !open) } label: {
                HStack(spacing: 6) {
                    RafeDoubleChevron()
                        .stroke(Theme.accent,
                                style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                        .frame(width: 13, height: 13)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .animation(reduceMotion ? nil
                                   : .spring(response: 0.35, dampingFraction: 0.72), value: open)
                        .accessibilityHidden(true)

                    Text(open ? "Collapse all" : "Expand all").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.rafeSans(11.5, .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.interpolate)
                        .animation(.easeInOut(duration: 0.18), value: open)
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(Theme.surfaceInset))
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(RafePillButtonStyle())
            .accessibilityLabel(Text(open ? "Collapse all meals" : "Expand all meals"))
        }
    }

    /// True once every plot that has something logged is open.
    private func plotsAllExpanded(in meals: [Meal]) -> Bool {
        let logged = Set(meals.map(\.mealType))
        return !logged.isEmpty && logged.isSubset(of: expandedPeriods)
    }

    /// Opens or closes all four plots, cascading gently top to bottom.
    private func setAllPlots(open: Bool) {
        RafeFeedback.haptic(.light(0.7))
        guard !reduceMotion else {
            withAnimation(.easeInOut(duration: 0.18)) {
                expandedPeriods = open ? Set(MealType.allCases) : []
            }
            return
        }
        let token = UUID()
        plotCascadeToken = token
        for (index, type) in MealType.allCases.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.04) {
                guard plotCascadeToken == token else { return }
                withAnimation(.rafeSpring) {
                    if open {
                        expandedPeriods.insert(type)
                    } else {
                        expandedPeriods.remove(type)
                    }
                }
            }
        }
    }

    private func plotCard(for type: MealType, from meals: [Meal]) -> some View {
        PlotCard(
            title: type == .snack ? "Snacks" : type.title,
            mealType: type,
            meals: entries(from: meals),
            expanded: expandedPeriods.contains(type),
            onToggle: {
                RafeFeedback.haptic(.light(0.7))
                withAnimation(reduceMotion ? nil : .rafeSpring) {
                    if expandedPeriods.contains(type) {
                        expandedPeriods.remove(type)
                    } else {
                        expandedPeriods.insert(type)
                    }
                }
            },
            onEdit: { entry in
                if let meal = storedMeal(for: entry) { editingMeal = meal }
            },
            onPantry: saveToPantry,
            onDelete: { entry in
                guard let meal = storedMeal(for: entry) else { return }
                RafeFeedback.haptic(.medium(0.7))
                delete(meal)
                echo("the stem returns to soil — totals updated")
            },
            onAdjustPortion: { entry in
                guard let meal = storedMeal(for: entry) else { return }
                portionHintShown = true
                portionMeal = meal
            },
            onPlant: {
                data.addPresetType = type
                onAddMeal()
            },
            showsPortionHint: portionHintType == type
        )
    }

    /// The first open plot, while the one-time portion hint is still unread.
    private var portionHintType: MealType? {
        guard !portionHintShown else { return nil }
        return MealType.allCases.first { expandedPeriods.contains($0) }
    }

    private static let hhmm: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private func entries(from meals: [Meal]) -> [MealEntry] {
        meals
            .sorted { $0.createdAt > $1.createdAt }
            .map { meal in
                let grams = RootNorm.grams(in: meal.notes ?? "") ?? RootNorm.grams(in: meal.title)
                let leaves = meal.breakdown.map {
                    MealBreakdownMath.leaves(
                        items: $0.items,
                        multiplier: meal.portionMultiplier,
                        totalCalories: meal.calories
                    )
                } ?? []
                return MealEntry(
                    id: meal.id,
                    name: meal.title,
                    time: Self.hhmm.string(from: meal.createdAt),
                    kcal: meal.calories,
                    p: meal.proteinGrams,
                    c: meal.carbohydrateGrams,
                    f: meal.fatGrams,
                    grams: grams,
                    multiplier: meal.portionMultiplier,
                    portionLabel: grams.map { "\(Int($0)) g" } ?? "",
                    date: meal.createdAt,
                    leaves: leaves,
                    sourceNote: StemSourceNote.make(
                        source: meal.source,
                        status: meal.analysisStatus,
                        editedByUser: meal.userEditedAfterAnalysis,
                        hasBreakdown: !leaves.isEmpty
                    )
                )
            }
    }

    private func storedMeal(for entry: MealEntry) -> Meal? {
        allMeals.first { $0.id == entry.id }
    }

    private func saveToPantry(_ entry: MealEntry) {
        guard let meal = storedMeal(for: entry) else { return }
        let draft = MealDraft(from: meal)
        gk.gated(.savedMeals) {
            do {
                try MealRepository(modelContext: modelContext).saveToPantry(
                    draft, countSlot: !gk.premium
                )
                RafeFeedback.haptic(.rigid(0.3))
                echo("pressed into your pantry 🌿")
            } catch { }
        }
    }

    private func echo(_ line: String) {
        withAnimation(.rafeSpring) { homeEcho = line }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.rafeFade) { homeEcho = nil }
        }
    }

    // MARK: - Life-stage tab section

    /// The section shown under the stage card: "Today's meals" header
    /// with the stage calorie note, the adjusted-target pill, then the
    /// same meal rows as Today — always today's data.
    private var stageMealsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today's meals")
                        .font(.homeSerif(.title2, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(stageMealsNote)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                stageRemainingPill
            }

            mealPlots(for: todaysMeals)
        }
    }

    /// A small surface pill with today's calories against the
    /// stage-adjusted target. Calm in both directions.
    private var stageRemainingPill: some View {
        HStack(spacing: 6) {
            Image(systemName: "target")
                .font(.caption.weight(.bold))
                .foregroundStyle(stageIsOverTarget ? Theme.overGoal : Theme.accent)
            Text(stageRemainingText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background {
            Capsule()
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 8, y: 3)
        }
    }

    private var stageRemainingText: String {
        let value = Int(abs(stageRemainingCalories).rounded()).formatted()
        return stageIsOverTarget ? "\(value) kcal over" : "\(value) kcal left"
    }

    // MARK: - Baby arrival card

    /// The due date from the pregnancy card, if set.
    private var pregnancyDueDate: Date? {
        guard lifeStage == .pregnant else { return nil }
        return lifeStageRepository.pregnancySettings().dueDate
    }

    /// Shown once the due date has passed by seven days or more, and
    /// hidden for seven days after a "Not yet" tap. Never switches on
    /// its own.
    private var showsBabyArrivalCard: Bool {
        guard lifeStage == .pregnant, let dueDate = pregnancyDueDate else { return false }
        let snoozedUntil = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "babyArrivalCardSnoozedUntil"))
        if Date.now < snoozedUntil { return false }
        let duePlusSeven = Calendar.current.date(byAdding: .day, value: 7, to: dueDate) ?? dueDate
        return Date.now >= duePlusSeven
    }

    private func snoozeBabyArrivalCard() {
        let until = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
        UserDefaults.standard.set(until.timeIntervalSince1970, forKey: "babyArrivalCardSnoozedUntil")
    }

    /// One quiet inline card. "Yes" opens the existing change flow with
    /// nursing preselected and the birth date defaulting to the due
    /// date; nothing switches automatically.
    private var babyArrivalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LifeStageClinicalConfig.ArrivalCard.title)
                .font(.homeSerif(.title3, .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(LifeStageClinicalConfig.ArrivalCard.message)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    onRequestStageSwitch(.breastfeeding, pregnancyDueDate)
                } label: {
                    Text(LifeStageClinicalConfig.ArrivalCard.yes).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 34)
                        .background(Theme.primaryFill, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(RafePillButtonStyle())

                Button {
                    snoozeBabyArrivalCard()
                } label: {
                    Text(LifeStageClinicalConfig.ArrivalCard.notYet).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 34)
                        .background(Theme.surface, in: Capsule())
                        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(RafePillButtonStyle())
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 10, y: 4)
        }
    }

    // MARK: - Stage context (kept for reuse outside Home)

    /// Stage-aware contextual messaging. Cycle phasing is a coarse
    /// educational approximation; pregnancy and breastfeeding copy never
    /// frames the target as a weight-loss prescription. The card itself
    /// moved out of the Home layout — the copy stays available here so it
    /// can be placed in Insights later without being rewritten.
    private var stageContext: (title: String, message: String) {
        let snapshot = liveProfileSnapshot
        switch lifeStage {
        case .normal:
            let activity = snapshot?.activityLevel.title.lowercased() ?? "usual"
            let goal = snapshot?.nutritionGoal.title.lowercased() ?? "balance"
            return (
                YouLogic.stageTitle(data.stage, week: data.week),
                "Your target reflects your body data, \(activity) days and your goal to \(goal)."
            )
        case .cycle:
            if let day = currentCycleDay {
                return (
                    "Cycle day \(day) · \(cyclePhase(day: day)) phase",
                    "Appetite and energy often shift across your cycle. Your target stays steady; patterns will surface in Insights."
                )
            }
            return (
                "Cycle context",
                "Add your last period start in Profile to see day-by-day cycle context."
            )
        case .pregnant:
            let week = currentPregnancyWeek ?? 1
            let trimester = week < 14 ? "first" : week < 28 ? "second" : "third"
            return (
                YouLogic.stageTitle(data.stage, week: Double(week)),
                "Your \(trimester)-trimester target includes a conservative pregnancy addition — never a weight-loss goal."
            )
        case .breastfeeding:
            let mode = snapshot?.breastfeedingMode ?? .combination
            let baby = snapshot?.babyAgeMonths.map { ", baby \($0) months" } ?? ""
            return (
                YouLogic.stageTitle(data.stage, week: data.week) + baby,
                "\(mode.title) adds gentle, conservative nourishment on top of your base target."
            )
        }
    }

    private func cycleDay(from start: Date, length: Int) -> Int {
        HomePresenter.cycleDay(from: start, on: .now, length: length)
    }

    private func cyclePhase(day: Int) -> String {
        switch day {
        case ...5: return "menstrual"
        case 6...13: return "follicular"
        case 14...16: return "ovulatory"
        default: return "luteal"
        }
    }

    // MARK: - Hydration

    private func connectWaterStore(defaultGoal: Int? = nil) {
        guard WaterGate.enabled, waterEnabled else { return }
        let store: WaterStore
        if let waterStore {
            store = waterStore
        } else {
            store = WaterStore()
            waterStore = store
        }
        store.connect(modelContext: modelContext,
                      defaultGoal: defaultGoal ?? Int(HydrationGoal.milliliters(for: lifeStage).rounded()))
    }

    // MARK: - Actions

    private func delete(_ meal: Meal) {
        try? MealRepository(modelContext: modelContext).delete(meal)
    }

    @discardableResult
    private func addWater(_ milliliters: Int) -> WaterAddOutcome {
        guard WaterGate.enabled, waterEnabled, let waterStore else { return .ignored }
        let outcome = waterStore.addWater(milliliters)
        guard outcome.accepted else { return outcome }
        RafePerf.event("Water.add")
        revealWaterUndo()

        if outcome.crossedHalf { waterGlowToken &+= 1 }
        if outcome.crossedGoal { waterCelebrateToken &+= 1 }
        if outcome.crossedGoal {
            RafeFeedback.celebrate(.waterGoal, key: "waterGoal")
            if outcome.crossedHalf {
                showWaterWhisper("Halfway — a quiet glow for you 🌿")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    showWaterWhisper("Full bloom — every cell says thank you 🌿")
                }
            } else {
                showWaterWhisper("Full bloom — every cell says thank you 🌿")
            }
        } else if outcome.crossedHalf {
            RafeFeedback.haptic(.light(0.7))
            showWaterWhisper("Halfway — a quiet glow for you 🌿")
        } else {
            RafeFeedback.haptic(.light(0.7))
        }
        refreshWidgetSnapshot()
        return outcome
    }

    private func undoLastWater() -> Bool {
        guard WaterGate.enabled, waterEnabled, let waterStore,
              waterStore.undoLastAdd() else { return false }
        RafeFeedback.haptic(.medium(0.6))
        RafePerf.event("Water.undo")
        waterUndoToken = UUID()
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
            showWaterUndo = false
        }
        refreshWidgetSnapshot()
        return true
    }

    private func revealWaterUndo() {
        waterUndoToken = UUID()
        let token = waterUndoToken
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82)) {
            showWaterUndo = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            guard waterUndoToken == token else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                showWaterUndo = false
            }
        }
    }

    private func openWaterExperience() {
        guard WaterGate.enabled, waterEnabled, !waterExperiencePresented else { return }
        // Start the hero on the next run loop, outside the tap/long-press
        // gesture transaction, so the spring is not merged with the
        // squeeze release and the card bottle's last frame is committed.
        DispatchQueue.main.async {
            guard WaterGate.enabled, waterEnabled, !waterExperiencePresented else { return }
            withAnimation(WaterHero.animation(reduceMotion: reduceMotion)) {
                heroAtScreen = true
                waterExperiencePresented = true
            }
        }
    }

    private func closeWaterExperience() {
        guard waterExperiencePresented else { return }
        withAnimation(WaterHero.animation(reduceMotion: reduceMotion)) {
            heroAtScreen = false
            waterExperiencePresented = false
        }
    }

    private func snapWaterHero() {
        guard heroAtScreen != waterExperiencePresented else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            heroAtScreen = waterExperiencePresented
        }
    }

    private func squeezeWaterBottle() {
        guard WaterGate.enabled, waterEnabled else { return }
        RafeFeedback.haptic(.soft())
        openWaterExperience()
    }

    private func showWaterWhisper(_ message: String) {
        waterToastToken = UUID()
        let token = waterToastToken
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
            waterToast = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
            guard waterToastToken == token else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.9)) {
                waterToast = nil
            }
        }
    }

    private var widgetWeekFlowers: [Bool] {
        let calendar = Calendar(identifier: .iso8601)
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: .now) else {
            return Array(repeating: false, count: 7)
        }
        let start = calendar.startOfDay(for: interval.start)
        let logged = Set(allMeals.filter { !$0.isPantryTemplate }
            .map { calendar.startOfDay(for: $0.createdAt) })
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            return logged.contains(calendar.startOfDay(for: date))
        }
    }

    private var widgetPhaseName: String? {
        guard lifeStage == .cycle, let currentCycleDay else { return nil }
        return cyclePhase(day: currentCycleDay)
    }

    private var widgetTopRoot: MealMemory? {
        RootIndex.shared.roots.max { $0.count < $1.count }
    }

    private func refreshRootIndex() {
        RootIndex.shared.refresh(container: modelContext.container)
    }

    private func refreshWidgetSnapshot() {
        let signpost = RafePerf.begin("Home.refreshWidgetSnapshot")
        defer { RafePerf.end("Home.refreshWidgetSnapshot", signpost) }
        let waterValues: (goal: Int, consumed: Double, goalMilliliters: Double)
        if WaterGate.enabled, waterEnabled, let waterStore {
            let goal = waterStore.goal
            waterValues = (max(1, Int((Double(goal) / 250).rounded())),
                           Double(waterStore.consumedToday), Double(goal))
        } else {
            waterValues = (8, 0, 2000)
        }
        RafeWidgetSync.publish(
            meals: todaysMeals,
            target: todaysTarget,
            premium: gk.premium,
            waterGoal: waterValues.goal,
            waterMilliliters: waterValues.consumed,
            waterGoalMilliliters: waterValues.goalMilliliters,
            weekFlowers: widgetWeekFlowers,
            cycleDay: widgetPhaseName == nil ? nil : currentCycleDay,
            phase: widgetPhaseName,
            topRoot: widgetTopRoot
        )
    }

    // MARK: - Target computation

    /// Computes today's target through the versioned calculator and
    /// persists it. The snapshot carries the real pregnancy week and
    /// baby age (from the card's due/birth dates) so the stage extras
    /// and guardrails follow the true dates. A changed profile
    /// recalculates today's record; past days keep what produced them.
    private func refreshTarget(for profile: WomanProfile?) {
        guard let profile else { return }
        let babyAgeWeeks = profile.activeLifeStage == .breastfeeding ? currentNursingWeeks : nil
        let safeGoal = RafeGoalPolicy.normalized(
            profile.nutritionGoal,
            for: profile.activeLifeStage,
            babyAgeWeeks: babyAgeWeeks
        )
        if safeGoal != profile.nutritionGoal {
            profile.nutritionGoal = safeGoal
            try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
            data.goal = RafeGoalPolicy.value(for: safeGoal)
        }
        var snapshot = YouLogic.liveSnapshot(from: data, fallback: profile.makeSnapshot())
        if lifeStage == .pregnant, let week = currentPregnancyWeek {
            snapshot.pregnancyWeek = week
        }
        if lifeStage == .breastfeeding {
            snapshot.babyAgeWeeks = currentNursingWeeks
        }
        let calculated = DailyTargetService.target(for: snapshot, date: .now)
        do {
            try DailyTargetRepository(modelContext: modelContext).save(calculated)
        } catch {
            // The estimate still displays even if persistence failed.
        }
    }

}

// MARK: - Header

/// Greeting on the leading edge, profile picture on the trailing edge.
struct HomeHeader: View {
    let name: String
    let action: () -> Void

    private var greeting: AttributedString {
        var hello = AttributedString("Hello ")
        hello.font = .system(size: 15, weight: .medium)
        hello.foregroundColor = Color.rafeSub

        var displayName = AttributedString(name)
        displayName.font = Font.themeSerif(size: 16, weight: .bold)
        displayName.foregroundColor = Color.rafeStroke
        return hello + displayName
    }

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer()

            Button(action: action) {
                ProfileAvatarView(size: 52)
                    .background {
                        Circle()
                            .fill(Theme.background)
                            .shadow(color: Theme.shadow, radius: 8, y: 3)
                    }
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 2))
            }
            .accessibilityLabel(Text("Profile"))
        }
        .frame(minHeight: 44)
    }
}

// MARK: - Life-stage pill

/// Capsule showing "<life stage> · <goal>"; tappable because stage and
/// cycle context are managed in the existing profile flow.
struct LifeStagePill: View {
    let model: HomeStagePillModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: model.iconName)
                    .font(.subheadline.weight(.semibold))
                Text(model.text)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.onPetal)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(Theme.petal, in: Capsule())
        }
        .accessibilityLabel(Text("Life stage and goal"))
        .accessibilityValue(Text(model.text))
    }
}

// MARK: - Day switcher

/// Today / Yesterday / and the stage-resolved third slot, with a light
/// haptic on selection. The selected day is a Petal capsule with bold
/// onPetal text; unselected days are quiet textSecondary (never Moss).
/// The life-stage slot carries a small leading icon. Labels stay on one
/// line, scaling down slightly under width pressure instead of wrapping.
struct DaySwitcher: View {
    @Binding var selection: Int
    let options: [HomeDayTabOption]

    var body: some View {
        HStack(spacing: 0) {
            // The roomiest row that fits this iPhone and text size: full
            // spacing, then tighter, then short names ("Sat" for
            // "2 days ago"). Never a truncated "2 days a…".
            ViewThatFits(in: .horizontal) {
                row(spacing: 20, padding: 14, compact: false)
                row(spacing: 8, padding: 12, compact: false)
                row(spacing: 4, padding: 10, compact: true)
            }
            Spacer(minLength: 0)
        }
        .sensoryFeedback(trigger: selection) { _, _ in
            RafeFeedback.isEnabled ? .impact(weight: .light) : nil
        }
    }

    private func row(spacing: CGFloat, padding: CGFloat, compact: Bool) -> some View {
        HStack(spacing: spacing) {
            ForEach(options) { option in
                dayButton(option, padding: padding, compact: compact)
            }
        }
    }

    /// A shorter name for narrow screens: the weekday for "2 days ago".
    private func title(for option: HomeDayTabOption, compact: Bool) -> String {
        guard compact, !option.isLifeStage, option.dayOffset >= 2,
              case .date(let date) = option.target else { return option.title }
        return date.formatted(.dateTime.weekday(.abbreviated))
    }

    private func dayButton(_ option: HomeDayTabOption, padding: CGFloat, compact: Bool) -> some View {
        let isSelected = selection == option.dayOffset
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selection = option.dayOffset
            }
        } label: {
            HStack(spacing: 6) {
                if let iconName = option.iconName {
                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(title(for: option, compact: compact))
                    .font(.callout.weight(isSelected ? .bold : .medium))
                    // One line, always: scale down slightly instead of
                    // wrapping ("Yester-day").
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(isSelected ? Theme.onPetal : Theme.textSecondary)
            .padding(.horizontal, padding)
            .frame(minHeight: 34)
            .background {
                if isSelected {
                    RafeAdaptiveDayMarkerShape().fill(Theme.petal)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(option.accessibilityLabel))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [.isButton])
    }
}

// MARK: - Summary card

/// The main card: target row, ring with logged calories, remaining chip
/// and the three macro columns. Reads as one combined element for
/// VoiceOver.
struct DailySummaryCard: View {
    let totals: HomeDayTotals
    let target: DailyTarget?
    let onInfo: () -> Void
    var isInfoEnabled = true
    var hasMeals = false
    /// The journal, handed in by Home so the first-meal plant can remember
    /// itself without this card ever touching the model context.
    var growthMeals: [Meal] = []

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(GrowthPlantStore.Key.enabled) private var gardenEnabled = true
    @State private var growthStore = GrowthPlantStore.shared
    @State private var isPlantCardPresented = false
    /// True on narrow layouts (iPhone SE, mini, Display Zoom, large text):
    /// a smaller ring leaves the numbers room to stay on one line.
    @State private var isCompact = false

    private var percent: Int {
        HomePresenter.percentLogged(totals, target: target)
    }

    private var remaining: Double {
        HomePresenter.remainingCalories(totals, target: target)
    }

    private var isOverTarget: Bool {
        remaining < 0
    }

    var body: some View {
        ZStack(alignment: .growthPlant) {
            summaryContent
                .onGeometryChange(for: Bool.self) { $0.size.width < 300 } action: { isCompact = $0 }

            growthPlant
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Theme.summaryCardCornerRadius)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 14, y: 6)
        }
        .overlay(alignment: Alignment(horizontal: .leading, vertical: .growthBandTop)) {
            growthToast
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: gardenEnabled)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: growthStore.toastVisible)
        .task(id: gardenEnabled) {
            guard gardenEnabled else { return }
            growthStore.sync(meals: growthMeals)
        }
        .onChange(of: growthMeals.count) { _, _ in
            guard gardenEnabled else { return }
            growthStore.sync(meals: growthMeals)
        }
        // A Rafe bottom sheet (DesignSystem/RafeSheet.swift); swipe down or
        // tap above it closes it, like the old scrim tap did.
        .rafeSheet(isPresented: $isPlantCardPresented) {
            plantCard
        }
    }

    /// The daily numbers, still read as one element by VoiceOver.
    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    Text("Daily target · \(Int((target?.estimatedCalories ?? 0).rounded()).formatted()) kcal")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .monospacedDigit()

                Spacer()

                if hasMeals, ThemeStore.shared.selectedThemeID == .velvetVerdigris {
                    VelvetWaxSeal(size: 24)
                }

                Button(action: onInfo) {
                    Image(systemName: "info.circle")
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(!isInfoEnabled)
                .accessibilityLabel(Text("How was this calculated?"))
            }

            HStack(spacing: isCompact ? 12 : 20) {
                DayGaugeView(
                    fraction: ringFraction,
                    percent: percent,
                    isOverGoal: isOverTarget,
                    reduceMotion: reduceMotion
                )
                .frame(width: isCompact ? 92 : 112, height: isCompact ? 92 : 112)

                VStack(alignment: .leading, spacing: 8) {
                    Text(Int(totals.calories.rounded()), format: .number)
                        .font(.homeSerif(.largeTitle, .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9), value: Int(totals.calories.rounded()))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)

                    Text("of \(Int((target?.estimatedCalories ?? 0).rounded()).formatted()) kcal logged")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    remainingChip
                }
                Spacer(minLength: 0)
            }
            // The ring sits inside the meadow band with room around it, never
            // flush against (or past) the band's leading edge.
            .padding(.leading, gardenEnabled ? (isCompact ? 12 : 22) : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: gardenEnabled ? GrowthPlantMetrics.bandHeight : nil)
            .background {
                if gardenEnabled { HomeMeadowBackdrop() }
            }
            .alignmentGuide(.growthBandBottom) { $0[.bottom] }
            .alignmentGuide(.growthBandTop) { $0[.top] }

            SectionDivider(variant: .summary)

            HStack(spacing: 14) {
                if let target {
                    ForEach(Array(HomePresenter.macroReadouts(totals, target: target).enumerated()), id: \.element.id) { index, macro in
                        MacroColumn(
                            title: macro.title,
                            iconName: macro.iconName,
                            tint: macroTint(for: macro.id),
                            iconTint: macroIconTint(for: macro.id),
                            consumedGrams: macro.consumedGrams,
                            targetGrams: macro.targetGrams,
                            reduceMotion: reduceMotion
                        )
                        if index < 2 {
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilitySummary))
    }

    // MARK: - First-meal plant

    /// Rendered only while the Garden switch is on and a first meal has
    /// been remembered: no placeholder, no tap target, nothing.
    @ViewBuilder
    private var growthPlant: some View {
        if gardenEnabled, growthStore.isPlanted {
            GrowthPlantView(
                stage: growthStore.stage,
                reduceMotion: reduceMotion,
                isDropping: growthStore.pendingDrop,
                accessibilityText: growthStore.accessibilityLabelText,
                onLanded: { growthStore.completeDrop() },
                onTap: { isPlantCardPresented = true }
            )
            .frame(width: GrowthPlantMetrics.width, height: GrowthPlantMetrics.height)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var growthToast: some View {
        if gardenEnabled, growthStore.toastVisible {
            Text("Your first seed is planted").lineLimit(1).minimumScaleFactor(0.8)
                .font(.themeSerif(size: 13, weight: .semibold, italic: true))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Theme.surface))
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.8))
                .shadow(color: Theme.shadow, radius: 10, y: 4)
                .padding(.leading, 2)
                .padding(.top, 4)
                .transition(.opacity.combined(with: .offset(y: -6)))
        }
    }

    @ViewBuilder
    private var plantCard: some View {
        if let plantedAt = growthStore.plantedAt {
            GrowthPlantCard(
                plantedAt: plantedAt,
                firstMealTitle: growthStore.firstMealTitle,
                ageText: growthStore.ageText,
                stage: growthStore.stage,
                onClose: { isPlantCardPresented = false }
            )
        }
    }

    private var ringFraction: Double {
        guard let target, target.estimatedCalories > 0 else { return 0 }
        return min(max(totals.calories / target.estimatedCalories, 0), 1)
    }

    @ViewBuilder
    private var remainingChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "target")
                .font(.caption.weight(.bold))
            Text(remainingText).lineLimit(1).minimumScaleFactor(0.8)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(Theme.surfaceInset, in: Capsule())
        .contentTransition(.numericText())
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9), value: Int(remaining.rounded()))
    }

    /// Calm wording in both directions — never alarming for someone
    /// pregnant or breastfeeding.
    private var remainingText: String {
        let value = Int(abs(remaining).rounded()).formatted()
        return isOverTarget ? "\(value) kcal over" : "\(value) kcal left"
    }

    private var accessibilitySummary: String {
        guard let target else {
            return "Daily summary is loading."
        }
        let targetCalories = Int(target.estimatedCalories.rounded())
        let remainingWord = isOverTarget ? "over" : "remaining"
        var text = "\(percent) percent of daily target logged. "
        text += "\(Int(totals.calories.rounded()).formatted()) of \(targetCalories.formatted()) calories. "
        text += "\(Int(abs(remaining).rounded()).formatted()) \(remainingWord). "
        for macro in HomePresenter.macroReadouts(totals, target: target) {
            text += "\(macro.title) \(macro.consumedGrams) of \(macro.targetGrams) grams. "
        }
        return text
    }

    private func macroTint(for id: String) -> Color {
        switch id {
        case "protein": return Theme.protein
        case "carbs": return Theme.butter
        default: return Theme.periwinkle
        }
    }

    /// Icon color inside the macro circle: onPrimary on the protein
    /// fill, onSupport on butter and periwinkle.
    private func macroIconTint(for id: String) -> Color {
        id == "protein" ? Theme.onPrimary : Theme.onSupport
    }
}

// MARK: - Ring

/// The theme's ring gauge, with proportional stroke and compact center
/// label so it remains legible in 32pt placements. The filled arc is
/// capped at full while the center keeps the true percentage; over-goal
/// uses the theme's warm tokens and never an alert red.
struct HomeRing: View {
    let fraction: Double
    let percent: Int
    let isOverGoal: Bool
    let reduceMotion: Bool
    let diameter: CGFloat

    private var lineWidth: CGFloat { max(2.5, diameter * 0.09) }

    @State private var animatedFraction: Double = 0

    @Environment(\.colorScheme) private var colorScheme

    private var gradient: AngularGradient {
        let colors = isOverGoal
            ? Theme.ringGradientOverGoal
            : (colorScheme == .dark ? Theme.ringGradientDark : Theme.ringGradientLight)
        let end = -90 + Double(min(max(animatedFraction, 0), 1)) * 360
        return AngularGradient(colors: colors, center: .center,
                               startAngle: .degrees(-90), endAngle: .degrees(end))
    }

    private var glowColor: Color {
        isOverGoal ? Theme.overGoal : Theme.accent
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: animatedFraction)
                .stroke(
                    Theme.trackEdge,
                    style: StrokeStyle(lineWidth: lineWidth + 2, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            if colorScheme == .dark {
                Circle()
                    .trim(from: 0, to: animatedFraction)
                    .stroke(
                        glowColor,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .blur(radius: diameter < 56 ? 2 : 7)
                    .opacity(0.3)
            }

            Circle()
                .trim(from: 0, to: animatedFraction)
                .stroke(
                    gradient,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: diameter < 56 ? 0 : 2) {
                Text("\(percent)%")
                    .font(diameter < 56
                          ? .system(size: max(8, diameter * 0.27), weight: .bold, design: .rounded)
                          : .homeSerif(.title2, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                if diameter >= 56 {
                    Text("logged")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        // Strokes are centred on the circle's edge, so inset by half the widest
        // one: the ring's visible outer edge then equals `diameter` and never
        // spills past the frame it is laid out in.
        .padding((lineWidth + 2) / 2)
        .onAppear {
            animateToCurrent()
        }
        .onChange(of: fraction) {
            animateToCurrent()
        }
        .animation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.85), value: animatedFraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Progress"))
        .accessibilityValue(Text("\(percent) percent"))
    }

    private func animateToCurrent() {
        let target = min(max(fraction, 0), 1)
        if reduceMotion {
            animatedFraction = target
        } else {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) {
                animatedFraction = target
            }
        }
    }
}

// MARK: - Macro column

/// Icon + label, consumed/target grams and a 6pt progress bar in the
/// macro color. Bars cap at full when over target. The icon circle is
/// filled with the macro color (onPrimary/onSupport content); every
/// fill gets a 1pt trackEdge outline in light mode so Butter stays
/// visible — the token is clear in dark, so it applies unconditionally.
struct MacroColumn: View {
    let title: String
    let iconName: String
    let tint: Color
    var iconTint: Color = Theme.onSupport
    let consumedGrams: Int
    let targetGrams: Int
    let reduceMotion: Bool

    private var fraction: Double {
        guard targetGrams > 0 else { return 0 }
        return min(Double(consumedGrams) / Double(targetGrams), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(iconTint)
                    .frame(width: 26, height: 26)
                    .background(tint, in: Circle())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }

            Text("\(consumedGrams.formatted()) / \(targetGrams.formatted()) g")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.track)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(6, geometry.size.width * fraction))
                        .overlay(
                            Capsule().stroke(Theme.trackEdge, lineWidth: 1)
                        )
                }
            }
            .frame(height: 6)
            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85), value: fraction)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title) \(consumedGrams) of \(targetGrams) grams"))
    }
}

// MARK: - Explanation sheet

/// Shows the transparent calculation explanation stored with the target.
private struct TargetExplanationSheet: View {
    let explanation: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "How your target is calculated",
                subtitle: "An educational estimate, not medical advice.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.m) {
                    Text(explanation)
                        .font(.rafeBody)
                        .foregroundStyle(RafeColor.textPrimary)
                        .lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    RafeInfoNote(
                        iconName: "leaf",
                        text: "Rafe never replaces medical advice. A clinician-provided target, if you added one, always takes precedence over this estimate."
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }
}

// MARK: - Previews

#Preview("Home dashboard") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {}, selectedDayOffset: .constant(0), waterExperiencePresented: .constant(false))
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
}

#Preview("Empty day") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {}, selectedDayOffset: .constant(0), waterExperiencePresented: .constant(false))
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
}

#Preview("Dynamic Type XXL") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {}, selectedDayOffset: .constant(0), waterExperiencePresented: .constant(false))
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Right to left") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {}, selectedDayOffset: .constant(0), waterExperiencePresented: .constant(false))
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
        .environment(\.layoutDirection, .rightToLeft)
}

#Preview("Header") {
    HomeHeader(name: "Rana", action: {})
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .environmentObject(RafeOnboardingData())
}

#Preview("Stage pill, unknown cycle day") {
    LifeStagePill(
        model: HomeStagePillModel(
            text: "Cycle · Maintain health",
            iconName: "moon",
            isCycleDayUnknown: true
        ),
        action: {}
    )
    .padding(Theme.screenPadding)
    .background(Theme.background)
}

#Preview("Summary card, partially logged") {
    DailySummaryCard(
        totals: HomeDayTotals(calories: 672, proteinGrams: 50, carbohydrateGrams: 75, fatGrams: 19),
        target: DailyTarget(
            date: .now,
            estimatedCalories: 2224,
            minimumCalories: nil,
            proteinTargetGrams: 167,
            carbohydrateTargetGrams: 222,
            fatTargetGrams: 74,
            activeLifeStage: .cycle,
            explanation: "",
            isEducationalEstimate: true,
            calculationVersion: "1"
        ),
        onInfo: {}
    )
    .padding(Theme.screenPadding)
    .background(Theme.background)
}

#Preview("Summary card, over target") {
    DailySummaryCard(
        totals: HomeDayTotals(calories: 2540, proteinGrams: 180, carbohydrateGrams: 240, fatGrams: 90),
        target: DailyTarget(
            date: .now,
            estimatedCalories: 2224,
            minimumCalories: nil,
            proteinTargetGrams: 167,
            carbohydrateTargetGrams: 222,
            fatTargetGrams: 74,
            activeLifeStage: .cycle,
            explanation: "",
            isEducationalEstimate: true,
            calculationVersion: "1"
        ),
        onInfo: {}
    )
    .padding(Theme.screenPadding)
    .background(Theme.background)
}

#Preview("Summary card, empty day") {
    DailySummaryCard(
        totals: HomeDayTotals(),
        target: nil,
        onInfo: {}
    )
    .padding(Theme.screenPadding)
    .background(Theme.background)
}

#Preview("Home dashboard, dark") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {}, selectedDayOffset: .constant(0), waterExperiencePresented: .constant(false))
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
        .environment(\.colorScheme, .dark)
}

#Preview("Summary card, dark") {
    DailySummaryCard(
        totals: HomeDayTotals(calories: 672, proteinGrams: 50, carbohydrateGrams: 75, fatGrams: 19),
        target: DailyTarget(
            date: .now,
            estimatedCalories: 2224,
            minimumCalories: nil,
            proteinTargetGrams: 167,
            carbohydrateTargetGrams: 222,
            fatTargetGrams: 74,
            activeLifeStage: .cycle,
            explanation: "",
            isEducationalEstimate: true,
            calculationVersion: "1"
        ),
        onInfo: {}
    )
    .padding(Theme.screenPadding)
    .background(Theme.background)
    .environment(\.colorScheme, .dark)
}

#Preview("Summary card, over target, dark") {
    DailySummaryCard(
        totals: HomeDayTotals(calories: 2540, proteinGrams: 180, carbohydrateGrams: 240, fatGrams: 90),
        target: DailyTarget(
            date: .now,
            estimatedCalories: 2224,
            minimumCalories: nil,
            proteinTargetGrams: 167,
            carbohydrateTargetGrams: 222,
            fatTargetGrams: 74,
            activeLifeStage: .cycle,
            explanation: "",
            isEducationalEstimate: true,
            calculationVersion: "1"
        ),
        onInfo: {}
    )
    .padding(Theme.screenPadding)
    .background(Theme.background)
    .environment(\.colorScheme, .dark)
}

#Preview("Day switcher, light and dark") {
    VStack(spacing: 20) {
        DaySwitcher(
            selection: .constant(0),
            options: HomePresenter.dayTabOptions(for: .normal, now: .now)
        )
        DaySwitcher(
            selection: .constant(2),
            options: HomePresenter.dayTabOptions(for: .cycle, now: .now)
        )
        .environment(\.colorScheme, .dark)
    }
    .padding(Theme.screenPadding)
    .background(Theme.background)
}
