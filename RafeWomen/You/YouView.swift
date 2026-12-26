import SwiftUI
import SwiftData
import WidgetKit

enum YouRoute: String, Identifiable {
    case card, numbers, logWeight, clinician, activity, goal, reminders, premium, stage, account, window, learned
    var id: String { rawValue }
    var title: String {
        switch self {
        case .card: "Your card"
        case .numbers: "Your numbers"
        case .logWeight: "Log weight"
        case .clinician: "Clinician target"
        case .activity: "Activity"
        case .goal: "Goal"
        case .reminders: "Reminders"
        case .premium: "Rafe Premium"
        case .stage: "Switch life stage"
        case .account: "Account"
        case .window: "Home screen window"
        case .learned: "What Rafe learned"
        }
    }
}

/// The level a celebration sheet is showing.
private struct LevelCelebration: Identifiable {
    let level: Int
    var id: Int { level }
}

/// Shared detents for the You sheets. The card editor measures its own
/// content and sets a `.height` detent, so it is left untouched here.
private struct RouteDetents: ViewModifier {
    let route: YouRoute?

    @ViewBuilder
    func body(content: Content) -> some View {
        switch route {
        case .premium, .learned, .reminders:
            content.presentationDetents([.large])
        case .card:
            content
        default:
            content.rafeHalfSheet(canGrow: true)
        }
    }
}

struct YouView: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @EnvironmentObject private var paywall: PaywallCoordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.rafeStage) private var stage
    @ObservedObject private var gk = Gatekeeper.shared
    @ObservedObject private var weightStore = WeightStore.shared
    /// Meal numbers for the identity row, counted on a background context
    /// each time You opens and when meals change, so opening You never
    /// loads the whole journal on the main thread.
    @State private var mealSummary = YouMealSummary.cached
    @Query private var periodLogModels: [PeriodLog]
    @Query private var profiles: [WomanProfile]
    @State private var route: YouRoute? = nil
    @State private var showAppearancePicker = false
    @State private var showWaterDiagnostics = false
    @State private var showLevels = false
    @State private var celebrationLevel: Int?
    @State private var themeStore = ThemeStore.shared
    @ObservedObject private var levelStore = LevelStore.shared
    @ObservedObject private var proGift = ProGiftStore.shared
    @State private var calcOpen = false
    @State private var deletionConfirmation: YouDataDeletion? = nil
    @State private var shareURL: ExportShareItem? = nil
    @State private var sheetEcho: String? = nil
    /// Set while she is on the App Store from the kind-word card, so Rafe
    /// can thank her when she comes back.
    @State private var kindWordAwaitingReturn = false
    /// A long press on the kind-word card shows the sheet, for a look at it.
    @State private var showKindWordPreview = false
    @State private var widgetUsed = false
    @AppStorage("rafe.you.appleIDMigration.v1") private var appleIDMigrationDone = false
    @AppStorage("rafe.ai.consent.v1") private var aiConsentGranted = false
    @AppStorage(TalkToLogSettings.companionVoiceKey) private var companionVoiceEnabled = true
    @AppStorage("rafe.donate.consent") private var donationConsent = false
    @AppStorage("rafe.donate.optOut") private var donationOptOut = false
    @AppStorage(RafeFeedback.enabledKey) private var feedbackEnabled = true

    var body: some View {
        RafeBookSpread(besideRail: true) {
            ScrollView(showsIndicators: false) {
                aboutHer
                if !stage.isBook {
                    youDivider
                    herSettings
                }
            }
        } second: {
            ScrollView(showsIndicators: false) {
                herSettings
            }
        }
        .background(Color.rafeLinen.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: .rafeSheetEcho)) { notification in
            guard let line = notification.object as? String else { return }
            withAnimation(.rafeFade) { sheetEcho = line }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.rafeFade) { sheetEcho = nil }
            }
        }
        .overlay(alignment: .top) {
            if let echo = sheetEcho {
                Text(echo)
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
        .onAppear {
            RafePerf.event("You.open")
            #if DEBUG
            if RafeRehearsal.screen == .levels {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showLevels = true }
            }
            #endif
            if levelStore.needsBackfill {
                levelStore.backfillIfNeeded(meals: allMeals())
            }
            DispatchQueue.main.async { presentPendingLevelCelebration() }
            refreshWidgetUsed()
            if data.showWindowRequested {
                data.showWindowRequested = false
                openWidgetCard()
            }
            if data.showLogWeightRequested {
                data.showLogWeightRequested = false
                openLogWeightFromControl()
            }
            guard !appleIDMigrationDone else { return }
            if data.appleID == nil, let legacyID = AuthService.shared.session?.appleUserID {
                data.appleID = legacyID
                data.persist()
            }
            appleIDMigrationDone = true
        }
        .onChange(of: data.showWindowRequested) { _, requested in
            guard requested else { return }
            data.showWindowRequested = false
            openWidgetCard()
        }
        .onChange(of: data.showLogWeightRequested) { _, requested in
            guard requested else { return }
            data.showLogWeightRequested = false
            openLogWeightFromControl()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshWidgetUsed()
                proGift.refreshExpiry()
                Task { await SubscriptionCenter.shared.refresh() }
                if kindWordAwaitingReturn {
                    kindWordAwaitingReturn = false
                    NotificationCenter.default.post(name: .rafeSheetEcho,
                                                    object: "Thank you — kind words travel far")
                }
            }
        }
        .task { await SubscriptionCenter.shared.configureOnce() }
        .task { await reloadMealSummary() }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in
            Task { await reloadMealSummary() }
        }
        .rafePageSheet(item: $route) { selectedRoute in
            Group {
                switch selectedRoute {
                case .card: CardEditor()
                case .numbers: NumbersEditor()
                case .logWeight: LogWeightSheet()
                case .clinician: ClinicianSheet()
                case .activity: ActivitySheet()
                case .goal: GoalSheet()
                case .reminders: RemindersSheet()
                case .stage: StageSheet()
                case .premium: PremiumGate(onClose: { route = nil })
                case .account: AccountSheet()
                case .learned: LearnedSheet()
                case .window: WidgetCard(onGate: { route = .premium }, onDismiss: { route = nil })
                }
            }
            .rafeCenteredContent()
            .environmentObject(data)
            .modifier(RouteDetents(route: selectedRoute))
            .presentationBackground(Color.rafeSurf)
        }
        .rafePageSheet(item: $shareURL) { item in
            ActivityView(url: item.url)
                .rafeCenteredContent()
                .rafeHalfSheet(canGrow: true)
        }
        .kindWordHost(show: $showKindWordPreview, register: false)
        .rafePageSheet(isPresented: $showAppearancePicker) {
            AppearancePickerView()
                .rafeCenteredContent()
        }
        .rafePageSheet(isPresented: $showWaterDiagnostics) {
            WaterDiagnosticsSheet()
                .environmentObject(data)
                .rafeCenteredContent()
                .rafeHalfSheet(canGrow: true)
                .presentationBackground(Color.rafeLinen)
        }
        .fullScreenCover(isPresented: $showLevels) {
            LevelsView(
                onLogMeal: {
                    showLevels = false
                    data.showAddRequested = true
                },
                onPro: {
                    showLevels = false
                    DispatchQueue.main.async { route = .premium }
                }
            )
            .rafeBookContent()
        }
        // Level-up is a Rafe bottom sheet (DesignSystem/RafeSheet.swift).
        // Swiping it down counts as Continue: the level is marked celebrated.
        .rafeSheet(item: Binding<LevelCelebration?>(
            get: { celebrationLevel.map(LevelCelebration.init(level:)) },
            set: { if $0 == nil { finishLevelCelebration() } }
        )) { celebration in
            CelebrationView(level: celebration.level) {
                finishLevelCelebration()
            }
        }
    }

    // MARK: - The two pages

    /// Her: the picture, the name, the numbers.
    @ViewBuilder
    private var aboutHer: some View {
        mirror
            .padding(.top, stage.topClearance)
        if proGift.announcementPending && !SubscriptionCenter.shared.paidSubscriptionActive {
            proGiftAnnouncement
        }
        youDivider
        numbersCard
    }

    /// Everything she can change, below her on a phone and beside her with
    /// two pages.
    @ViewBuilder
    private var herSettings: some View {
        targetCard
            .padding(.top, stage.isBook ? 8 + stage.topClearance : 0)
        youDivider
        kindWordCard
        youDivider
        prefsCard
        youDivider
        dataCard
        Text("iCloud sync is optional. Meal descriptions and photos are sent to Google Gemini only with your consent.")
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Color.rafeSub.opacity(0.7))
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 8)
    }

    private var youDivider: some View {
        SectionDivider(variant: .you)
            .padding(.horizontal, 36)
            .padding(.vertical, 14)
    }

    private func finishLevelCelebration() {
        guard let level = celebrationLevel else { return }
        levelStore.markCelebrated(level)
        celebrationLevel = nil
    }

    private var proGiftAnnouncement: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "gift.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Theme.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 5) {
                Text("500 meals, a month on us")
                    .font(.themeSerif(size: 16, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text(proGift.expirationDate.map { expirationDate in
                    "\(proGift.isActive ? "Your 30-day Rafe Pro gift is active through " : "Your Rafe Pro gift ended on ")\(expirationDate.formatted(date: .abbreviated, time: .omitted))"
                } ?? "Your 30-day Rafe Pro gift is ready.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
                Button("Got it") { proGift.acknowledgeAnnouncement() }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color.rafeBrand)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Theme.hairline.opacity(0.75), lineWidth: 1))
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private var mirror: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle().stroke(Theme.track.opacity(0.75), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: CGFloat(LevelEngine.litTicks(levelStore.count)) / 50)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Button { route = .card } label: {
                        ProfileAvatarView(size: 104)
                            .overlay(Circle().strokeBorder(Color.rafeAccent,
                                                           style: .init(lineWidth: 2, dash: [6, 8])))
                    }
                    .buttonStyle(.rafePress)
                    .accessibilityLabel("Edit your picture and name")
                }
                .frame(width: 112, height: 112)
                Button { route = .card } label: {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.rafeBrand))
                        .overlay(Circle().strokeBorder(Color.rafeLinen, lineWidth: 3))
                }
                .buttonStyle(.rafePress)
            }
            HStack(spacing: 8) {
                Text(YouLogic.displayName(data))
                    .font(.system(size: 31, weight: .bold, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                Button { showLevels = true } label: {
                    HStack(spacing: 5) {
                        LevelGlyphView(glyph: .bloom, color: Theme.accent).frame(width: 14, height: 14)
                        Text("L\(LevelEngine.level(for: levelStore.count)) · \(currentLevelName)")
                            .font(.themeSans(size: 9.5, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.brandTint))
                }
                .buttonStyle(.rafePress)
                Button { route = .card } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                }
                .buttonStyle(.rafePress)
            }
            Button { route = .stage } label: {
                if shouldUsePearlLocket, let day = currentCycleDay {
                    HStack(spacing: 8) {
                        ZStack {
                            Ellipse().fill(Theme.surfaceInset)
                            Ellipse().stroke(Theme.locket.opacity(0.72), lineWidth: 1)
                            Image(systemName: "moon.stars.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.pendant)
                        }
                        .frame(width: 24, height: 28)
                        Text("Cycle day \(day)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.surface))
                    .overlay(Capsule().stroke(Theme.locket.opacity(0.35), lineWidth: 1))
                } else {
                    Text(cycleAwareStageLabel).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.rafeAccent))
                }
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel(Text(data.stage == .cycle ? cycleAwareStageLabel : stageLabel))
            Text(voiceLine)
                .font(.themeSerif(size: 14, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
            Button { showLevels = true } label: {
                IdentityStatsView(stats: identityStats)
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel("Open Levels and meal rewards")
            .padding(.top, 6)
        }
        .padding(.top, 12)
    }

    private var stageLabel: String {
        YouLogic.stageTitle(data.stage, week: data.week)
    }

    private var currentCycleDay: Int? {
        guard data.stage == .cycle else { return nil }
        let repository = PersistentLifeStageRepository(modelContext: modelContext)
        let settings = repository.cycleSettings()
        let logs = periodLogModels.map {
            PeriodLogRecord(id: $0.id, startDate: $0.startDate, endDate: $0.endDate)
        }
        if !logs.isEmpty {
            return CycleEngine.snapshot(now: .now, logs: logs, settings: settings).dayOfCycle
        }
        guard let cycleStart = data.cycleStart else { return nil }
        return HomePresenter.cycleDay(from: cycleStart, on: .now, length: settings.typicalCycleLength)
    }

    private var cycleAwareStageLabel: String {
        if data.stage == .cycle, let currentCycleDay {
            return "Cycle day \(currentCycleDay)"
        }
        return stageLabel
    }

    private var shouldUsePearlLocket: Bool {
        themeStore.selectedThemeID == .pearlPeony && currentCycleDay != nil
    }

    private var voiceLine: String {
        switch data.stage {
        case .pregnant: "We’ll keep it gentle, always."
        case .breast: "You feed them; we make sure you’re fed."
        case .cycle: "Your rhythm, honored week by week."
        default: "Small choices, a bigger tomorrow."
        }
    }

    private var totalMealsCount: Int { mealSummary.mealsCount }

    private func reloadMealSummary() async {
        let loaded = await YouMealSummary.load(container: modelContext.container)
        guard loaded != mealSummary else { return }
        mealSummary = loaded
        loaded.saveAsCache()
    }

    /// The whole journal, newest first, for the rare moments that need
    /// every meal (the report, the one-time levels backfill).
    private func allMeals() -> [Meal] {
        let descriptor = FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    private var currentLevelName: String {
        LevelConfig.stages[LevelEngine.level(for: levelStore.count) - 1].name
    }

    private func presentPendingLevelCelebration() {
        guard celebrationLevel == nil, let pending = levelStore.pendingCelebrationLevel else { return }
        celebrationLevel = pending
    }

    private var identityStats: IdentityStats {
        IdentityStatsBuilder.build(
            firstMealDate: mealSummary.firstMealDate,
            loggedDayDates: mealSummary.loggedDayDates,
            mealsCount: totalMealsCount
        )
    }

    private var numbersCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Your numbers")
                    .font(.themeSerif(size: 16, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Button("Edit") { route = .numbers }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                    .buttonStyle(.rafePress)
            }
            HStack(spacing: 7) {
                numberPill("\(Int(data.age))", detail: "years")
                numberPill("\(Int(data.height))", detail: "cm")
                weightPill
            }
            .padding(.top, 10)
            Rectangle()
                .fill(Color.rafeTrack.opacity(0.4))
                .frame(height: 1)
                .padding(.vertical, 12)
            WeightStripView()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    private func numberPill(_ value: String, detail: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.themeSerif(size: 20, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(detail)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.rafeSub.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.rafeSurf))
    }

    private var weightPill: some View {
        let kilograms = weightStore.currentKilograms ?? data.weight
        return VStack(spacing: 2) {
            Text(WeightDisplayUnit.preferred.formatted(kilograms: kilograms))
                .font(.themeSerif(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Color.rafeBrand)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Group {
                if let delta = weightStore.delta30 {
                    ViewThatFits(in: .horizontal) {
                        Text("\(signedWeightDelta(delta)) · 30d")
                            .fixedSize(horizontal: true, vertical: false)
                        Text(signedWeightDelta(delta))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                } else {
                    Text("the path is listening")
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Color.rafeBrand)
            .lineLimit(1)
        }
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.rafeBrand.opacity(0.12)))
    }

    private func signedWeightDelta(_ value: Double) -> String {
        let shown = WeightDisplayUnit.preferred.value(fromKilograms: value)
        let amount = shown.formatted(.number.precision(.fractionLength(1)))
        return "\(shown > 0 ? "+" : "")\(amount)"
    }

    private var profileSnapshot: WomanProfileSnapshot? {
        profiles.max { $0.updatedAt < $1.updatedAt }?.makeSnapshot()
    }

    private var dailyTargetSnapshot: WomanProfileSnapshot {
        var snapshot = DailyTargetService.snapshot(from: data, fallback: profileSnapshot)
        if snapshot.activeLifeStage == .breastfeeding,
           let birthDate = PersistentLifeStageRepository(modelContext: modelContext)
            .nursingSettings().babyBirthDate {
            snapshot.babyAgeWeeks = NursingEngine.snapshot(now: .now, birthDate: birthDate).ageWeeks
        }
        return snapshot
    }

    private var dailyTargetCalories: Int {
        Int(DailyTargetService.target(for: dailyTargetSnapshot).estimatedCalories.rounded())
    }

    /// The same three numbers Home counts toward.
    private var dailyMacrosLine: String {
        let target = DailyTargetService.target(for: dailyTargetSnapshot)
        return "kcal/day · P \(Int(target.proteinTargetGrams.rounded()))g"
            + " · C \(Int(target.carbohydrateTargetGrams.rounded()))g"
            + " · F \(Int(target.fatTargetGrams.rounded()))g"
    }

    private var targetCard: some View {
        card {
            HStack {
                Text("Daily target")
                    .font(.themeSerif(size: 18, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Button {
                    updateWithMotion { calcOpen.toggle() }
                } label: {
                    Text("How it’s calculated ▾")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.rafeBrand)
                }
                .buttonStyle(.rafePress)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(dailyTargetCalories)")
                    .font(.system(size: 34, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.rafeBrand)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(dailyTargetCalories)))
                Text(dailyMacrosLine)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            .padding(.top, 6)
            if calcOpen {
                VStack(alignment: .leading, spacing: 4) {
                    Text("· Resting energy × activity \(data.multiplier.formatted(.number.precision(.fractionLength(2))))")
                    Text("· Stage care adjusts gently, never aggressively")
                    Text("· A clinician target always overrides Rafe’s")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .padding(.top, 8)
                .transition(reduceMotion ? .identity : .opacity)
            }
            HStack(spacing: 9) {
                rowIcon(.clinician)
                Text("Clinician target: \(clinicianTargetLabel)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Add") { route = .clinician }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.rafeAccentSoft))
            }
            .padding(.top, 10)
        }
        .animation(reduceMotion ? nil : .rafeSpring, value: calcOpen)
    }

    private var prefsCard: some View {
        card {
            prow(.appearance, "Appearance", value: themeStore.selectedThemeTitle) {
                showAppearancePicker = true
            }
            AppIconRow()
                .highPriorityGesture(
                    LongPressGesture(minimumDuration: 0.8)
                        .onEnded { _ in showWaterDiagnostics = true }
                )
            prow(.activity, "Activity", value: actName) { route = .activity }
            prow(.goal, "Goal", value: goalName) { route = .goal }
            prow(.reminders, "Reminders", value: data.remindersEnabled ? "On" : nil) { route = .reminders }
            learnedRow
            Toggle(isOn: $feedbackEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haptics & sounds")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(feedbackEnabled
                         ? "Gentle taps and soft chimes. Sounds follow your silent switch."
                         : "Rafe stays silent and still.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
            }
            .tint(Color.rafeBrand)
            .padding(.vertical, 8)
            .onChange(of: feedbackEnabled) { _, enabled in
                if enabled { RafeFeedback.haptic(.light(1)) }
            }
            Toggle(isOn: $aiConsentGranted) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI meal estimates (Google Gemini)")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(aiConsentGranted
                         ? "Meal details may be sent to Google to estimate nutrition."
                         : "Gemini estimates are off until you allow them.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
            }
            .tint(Color.rafeBrand)
            .padding(.vertical, 8)
            Toggle(isOn: $companionVoiceEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rafe speaks back")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(companionVoiceEnabled
                         ? "Hear the companion's voice during Talk to log."
                         : "Read Rafe's short replies instead of hearing them.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
            }
            .tint(Color.rafeBrand)
            .padding(.vertical, 8)
            if DonationService.isEnabled {
                Toggle(isOn: $donationOptOut) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Stop anonymous estimate sharing")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Text(donationOptOut
                             ? "Future sharing and prompts are turned off."
                             : (donationConsent
                                ? "Estimates are shared after you say yes. Turn this on to stop."
                                : "Rafe asks before sharing. Turn this on to stop future prompts."))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                    }
                }
                .tint(Color.rafeBrand)
                .padding(.vertical, 8)
                .onChange(of: donationOptOut) { _, optedOut in
                    DonationService.setOptOut(optedOut)
                    if optedOut { donationConsent = false }
                }
            }
            if proGift.isPending {
                Text("Your 30-day Pro gift will begin when your paid subscription ends.")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .padding(.leading, 48)
                    .padding(.vertical, 3)
            } else if !SubscriptionCenter.shared.paidSubscriptionActive,
                      proGift.isActive,
                      let expiry = proGift.expirationDate {
                Text("Pro gift active · through \(expiry.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .padding(.leading, 48)
                    .padding(.vertical, 3)
            }
            prow(.premium, "Rafe Premium", value: nil) { route = .premium }
            prow(.account, "Account", value: data.appleID == nil ? nil : "Synced") { route = .account }
            legalLinkRow("Privacy Policy", symbol: "hand.raised", url: RafeLegal.privacyURL)
            legalLinkRow("Support", symbol: "questionmark.circle", url: RafeLegal.supportURL)
            legalLinkRow("Terms of Use", symbol: "doc.text", url: RafeLegal.termsURL)
            legalLinkRow("Product data: Open Food Facts (ODbL)", symbol: "barcode", url: RafeLegal.openFoodFactsURL)
            prow(.widget, "Rafe on your Home Screen",
                 value: gk.premium ? (widgetUsed ? "On" : "3 taps") : "Premium") {
                openWidgetCard()
            }
        }
    }

    private var dataCard: some View {
        VStack(spacing: 0) {
            card {
                Text("Your data, your hands")
                    .font(.themeSerif(size: 18, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text("Private exports, ready when you are.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .padding(.top, 2)
                exportRow(.docLine, title: "PDF meal report",
                          detail: "A print-ready report of your meals") {
                    exportMealReport()
                }
                exportRow(.bracesLine, title: "JSON data export",
                          detail: "Your profile and weight history") {
                    exportJSON()
                }
            }
            dangerArea
        }
    }

    private var dangerArea: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                compactIcon(.warningLeaf, tint: Theme.berryAlert)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Danger area")
                        .font(.themeSerif(size: 17, weight: .bold))
                        .foregroundStyle(Theme.berryAlert)
                    Text("These changes cannot be undone.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
            }
            .padding(.bottom, 4)
            destructiveRow("Delete life-stage data", detail: "Keep meals, weight and profile") {
                deletionConfirmation = .lifeStage
            }
            Rectangle().fill(Theme.berryAlert.opacity(0.18)).frame(height: 1)
            destructiveRow("Delete all local data", detail: "iCloud copy is kept") {
                deletionConfirmation = .everything
            }
            Rectangle().fill(Theme.berryAlert.opacity(0.18)).frame(height: 1)
            destructiveRow("Delete account & iCloud data", detail: "Remove cloud data and sign out") {
                deletionConfirmation = .accountAndCloud
            }
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(Theme.berryAlert.opacity(0.075)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(Theme.berryAlert.opacity(0.24), lineWidth: 1))
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .rafePageSheet(item: $deletionConfirmation) { request in
            DeleteConfirmationSheet(request: request) {
                completeDeletion(request)
            }
            .rafeCenteredContent()
        }
    }

    private func exportRow(_ icon: RafeIcon.Kind, title: String, detail: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                compactIcon(icon, tint: Color.rafeBrand)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(detail)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
                Spacer(minLength: 4)
                Text("PRO").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(Color.rafeBrand)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.rafeBrand.opacity(0.12)))
                Image(systemName: "chevron.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.65))
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
    }

    private func destructiveRow(_ title: String, detail: String,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                compactIcon(.warningLeaf, tint: Theme.berryAlert)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.berryAlert)
                    Text(detail)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.berryAlert.opacity(0.7))
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
    }

    private func compactIcon(_ kind: RafeIcon.Kind, tint: Color) -> some View {
        ZStack {
            Circle().fill(tint.opacity(0.12))
            RafeIcon(kind: kind, color: tint)
        }
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }

    private func exportJSON() {
        guard requireProForExport() else { return }
        if let url = ExportKit.fileURL(data, weightStore: .shared) {
            shareURL = ExportShareItem(url: url)
        } else {
            NotificationCenter.default.post(name: .rafeSheetEcho, object: "The export could not be prepared.")
        }
    }

    private func exportMealReport() {
        guard requireProForExport() else { return }
        if let url = MealReportPDF.fileURL(meals: allMeals(), name: YouLogic.displayName(data)) {
            shareURL = ExportShareItem(url: url)
        } else {
            NotificationCenter.default.post(name: .rafeSheetEcho, object: "The meal report could not be prepared.")
        }
    }

    private func requireProForExport() -> Bool {
        if case .allowed = Gate.require(.diaryExport) { return true }
        paywall.evaluate(.exportReport, isPro: false)
        return false
    }

    @discardableResult
    @MainActor
    private func completeDeletion(_ request: YouDataDeletion) -> Bool {
        do {
            switch request {
            case .lifeStage:
                try modelContext.delete(model: PeriodLog.self)
                try modelContext.delete(model: CycleSettings.self)
                try modelContext.delete(model: PregnancySettings.self)
                try modelContext.delete(model: NursingSettings.self)
                try modelContext.delete(model: DailyFlag.self)
                for profile in try modelContext.fetch(FetchDescriptor<WomanProfile>()) {
                    profile.activeLifeStage = .normal
                    profile.cycleLengthDays = nil
                    profile.lastPeriodStartDate = nil
                    profile.pregnancyWeek = nil
                    profile.babyAgeMonths = nil
                    profile.breastfeedingMode = nil
                    profile.clinicianProvidedTarget = nil
                    profile.updatedAt = .now
                }
                try modelContext.save()
                YouLogic.resetStageData(data)
                LifeStageReminderScheduler.cancelAll()
                NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)

            case .everything:
                try modelContext.delete(model: Meal.self)
                try modelContext.delete(model: WaterLog.self)
                try modelContext.delete(model: DailyTargetRecord.self)
                try modelContext.delete(model: WomanProfile.self)
                try modelContext.delete(model: WeightEntry.self)
                try modelContext.delete(model: MealReminder.self)
                try modelContext.delete(model: PeriodLog.self)
                try modelContext.delete(model: CycleSettings.self)
                try modelContext.delete(model: PregnancySettings.self)
                try modelContext.delete(model: NursingSettings.self)
                try modelContext.delete(model: DailyFlag.self)
                try modelContext.save()
                ImageStorageService().deleteAll()
                ReminderScheduler.center.removeAllPendingNotificationRequests()
                LifeStageReminderScheduler.cancelAll()
                BloomNotifications.setEnabled(false)
                RafeCloudSyncEngine.shared.pauseForLocalDataReset()
                AuthService.shared.signOut()
                YouLogic.resetAll(data)
                RootIndex.shared.clear()
                HabitMemory.shared.clear()
                GardenVisitors.reset()
                GardenVisitors.beginIfNeeded()
                RafeNotes.reset()
                BarcodeMemory.clear()
                Task { await BarcodeLookupService.shared.clearCache() }
                DonationService.clearPendingCandidate()
                clearWidgetData()
                NotificationCenter.default.post(name: .rafeMealsChanged, object: nil)
                NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)

            case .accountAndCloud:
                Task { @MainActor in
                    do {
                        try await RafeCloudSyncEngine.shared.deleteAllCloudData()
                        guard completeDeletion(.everything) else { return }
                        data.appleID = nil
                        data.persist()
                    } catch {
                        NotificationCenter.default.post(
                            name: .rafeDataDeletionComplete,
                            object: "Your iCloud data could not be deleted. You are still signed in; please try again."
                        )
                    }
                }
                return false
            }

            NotificationCenter.default.post(name: .rafeDataDeletionComplete,
                                            object: "done — the room is empty.")
            return true
        } catch {
            modelContext.rollback()
            NotificationCenter.default.post(name: .rafeDataDeletionComplete,
                                            object: "The data could not be cleared. Please try again.")
            return false
        }
    }

    private func clearWidgetData() {
        let defaults = RafeWidgetKit.defaults
        let keys = defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix("rafe.widget.") || $0.hasPrefix("rafe.water.")
        }
        keys.forEach { defaults.removeObject(forKey: $0) }
        RafePerf.event("Widget.reload")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeOat))
            .padding(.horizontal, 20)
            .padding(.top, 14)
    }

    private func rowIcon(_ kind: RafeIcon.Kind) -> some View {
        let premium = kind == .premium
        let tint = premium ? Theme.berryAlert : Color.rafeBrand
        return ZStack {
            Circle()
                .fill(premium ? Theme.berryAlert.opacity(0.18) : Color.rafeBrand.opacity(0.12))
            if premium {
                Circle().strokeBorder(Theme.berryAlert, lineWidth: 1)
            }
            RafeIcon(kind: kind, color: tint)
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
    }

    private func legalLinkRow(_ title: String, symbol: String, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.rafeBrand)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.rafeBrand.opacity(0.12)))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.6))
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var learnedRow: some View {
        let count = HabitMemory.shared.snapshot.learned.count
        return prow(.learned, "What Rafe learned", value: count > 0 ? "\(count)" : nil) { route = .learned }
    }

    private func prow(_ icon: RafeIcon.Kind, _ name: String, value: String?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                rowIcon(icon)
                Text(name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let value {
                    Text(value).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.rafeAccentSoft))
                        .fixedSize()
                }
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.6))
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
    }

    /// One tap from You to the App Store's review page, any day.
    private var kindWordCard: some View {
        card {
            Button { leaveKindWord() } label: {
                HStack(spacing: 14) {
                    AppIconThumb(option: AppIconStore.shared.current, size: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Give Rafe a kind word")
                            .font(.themeSerif(size: 17, weight: .bold))
                            .foregroundStyle(Color.rafeStroke)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("A review on the App Store helps another woman find her way here.")
                            .font(.themeSans(size: 13, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeBrand)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 54)
                .contentShape(Rectangle())
            }
            .buttonStyle(.rafePress)
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.8)
                    .onEnded { _ in showKindWordPreview = true }
            )
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens the App Store review page")
        }
    }

    private func leaveKindWord() {
        RafeFeedback.haptic(.soft())
        RatingMoments.registerChoice("store")
        kindWordAwaitingReturn = true
        openURL(RatingMoments.writeReviewURL)
    }

    private func openWidgetCard() {
        if !gk.premium { _ = gk.knock(.window) }
        route = .window
    }

    /// Control Center "Log weight": the same sheet the weight journey opens.
    private func openLogWeightFromControl() {
        if route != nil {
            route = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { route = .logWeight }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { route = .logWeight }
        }
    }

    private func refreshWidgetUsed() {
        widgetUsed = RafeWidgetKit.defaults.bool(forKey: "rafe.widget.used")
    }

    private var clinicianTargetLabel: String {
        data.clinicianTarget.map { String($0) } ?? "not set"
    }

    private var actName: String {
        ["Mostly resting", "Lightly active", "Moderately active", "Very active"][min(max(data.activity, 0), 3)]
    }

    private var goalName: String {
        YouLogic.goalName(
            data.goal,
            stage: dailyTargetSnapshot.activeLifeStage,
            babyAgeWeeks: RafeGoalPolicy.effectiveBabyAgeWeeks(from: dailyTargetSnapshot)
        )
    }

    private func updateWithMotion(_ updates: () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(.rafeSpring, updates)
        }
    }
}


