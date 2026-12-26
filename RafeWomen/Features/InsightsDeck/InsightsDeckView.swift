//
//  InsightsDeckView.swift
//  RafeWomen
//
//  The deck: horizontal paging, the poster stack, the page dots and the
//  open/close choreography. One progress value drives the zoom, so no
//  content-bearing frame is ever animated (RULES B3).
//
//  State machine: browsing -> (opening -> reading) -> closing -> browsing.
//  Every transition is guarded, so rapid taps and paging during a close
//  are ignored rather than fighting each other.
//
//  Data: one real snapshot, one CardState per poster. A data fingerprint,
//  tab visibility and retry generation drive .task(id:), so hidden tabs do
//  not load and unrelated redraws never reload.
//

import SwiftUI
import SwiftData

struct InsightsDeckView: View {
    private struct ModelLoadTaskKey: Equatable {
        let trigger: InsightsDeckReloadTrigger
        let isVisible: Bool
        let retryRevision: Int
    }

    @EnvironmentObject private var settingsData: RafeOnboardingData
    @EnvironmentObject private var paywall: PaywallCoordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.rafeStage) private var stage

    let isVisible: Bool
    let openedFromNotification: Bool
    let onNotificationOpenConsumed: () -> Void

    @ObservedObject private var gk = Gatekeeper.shared
    @ObservedObject private var weightStore = WeightStore.shared

    @Query private var profiles: [WomanProfile]

    @State private var store: InsightsDeckStore
    @State private var currentIndex = 0
    @State private var openState = InsightsOpenState()
    @State private var openedCard: InsightsCardID?
    @State private var detailPresentation: InsightsCardDetailPresentation?
    @State private var artworkByCard: [InsightsCardID: InsightsCardArtInputs] = [:]
    @State private var faceCopyByCard: [InsightsCardID: InsightsCardFaceCopy] = [:]
    @State private var showsSheetHint = false
    @State private var mealsRevision = 0
    /// The Macros "what if" step. It lives here because the pills sit in
    /// the sheet and the orbs they resize sit on the poster.
    @State private var macroExtraGrams = 0
    @State private var macroRange = MacrosCardRange.sevenDays
    @State private var showingWeightPath = false
    @State private var introDirector = InsightsIntroDirector()
    @State private var wallPlayback = InsightsWallPlayback()
    @State private var premiumResolutionTimedOut = false
    @State private var didPresentInsightsPaywallThisSession = false
    @State private var retryRevision = 0
    @State private var completedRetryRevision = 0
    @State private var isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var deckHeaderIsVisible = false
    @State private var deckIsDealingIn = false
    @State private var lockCardIsVisible = false
    @State private var openTask: Task<Void, Never>?
    @State private var pageDragX: CGFloat = 0
    @AccessibilityFocusState private var cardFocused: InsightsCardID?
    #if DEBUG
    @State private var hitchMonitor = InsightsHitchMonitor()
    @State private var signposts = InsightsDeckSignposts()
    #endif

    private var phase: InsightsDeckPhase {
        get { openState.phase }
        nonmutating set { openState.phase = newValue }
    }

    private var openProgress: Double {
        get { openState.openProgress }
        nonmutating set { openState.openProgress = newValue }
    }

    private var isSheetContentMounted: Bool {
        get { openState.isSheetContentMounted }
        nonmutating set { openState.isSheetContentMounted = newValue }
    }

    private var sheetTopFraction: CGFloat {
        get { openState.sheetTopFraction }
        nonmutating set { openState.sheetTopFraction = newValue }
    }

    private var sheetDetent: InsightsSheetDetent {
        get { openState.sheetDetent }
        nonmutating set { openState.sheetDetent = newValue }
    }

    init(
        isVisible: Bool = true,
        openedFromNotification: Bool = false,
        onNotificationOpenConsumed: @escaping () -> Void = {}
    ) {
        self.isVisible = isVisible
        self.openedFromNotification = openedFromNotification
        self.onNotificationOpenConsumed = onNotificationOpenConsumed
        _store = State(initialValue: InsightsDeckStore())
    }

    private var cards: [InsightsCardID] { InsightsCardID.allCases }

    private var currentCard: InsightsCardID {
        cards.indices.contains(currentIndex) ? cards[currentIndex] : .summary
    }

    private func card(at index: Int) -> InsightsCardID? {
        cards.indices.contains(index) ? cards[index] : nil
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { proxy in
            let deckWidth = stage.firstPageWidth(besideRail: true) ?? proxy.size.width
            let metrics = DeckMetrics(
                canvas: CGSize(width: deckWidth, height: proxy.size.height),
                bottomIsFree: stage.usesRail
            )
            let safeAreaTopInset = proxy.safeAreaInsets.top
            ZStack(alignment: .topLeading) {
                InsightsDeckPalette.page.ignoresSafeArea()

                HStack(spacing: 0) {
                    browseLayer(metrics: metrics, safeAreaTopInset: safeAreaTopInset)
                        .frame(width: deckWidth)
                    Spacer(minLength: 0)
                }

                if stage.usesRail {
                    InsightsOpenStateBoundary(state: openState) { state in
                        deckEdge(deckWidth: deckWidth)
                            .opacity(1 - DeckLayout.clamp01(state.openProgress))
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }

                if stage.isBook {
                    readingPage(size: CGSize(
                        width: max(proxy.size.width - deckWidth - stage.railReserve, 1),
                        height: proxy.size.height
                    ))
                    .padding(.leading, deckWidth)
                }

                if let openedCard, let detailPresentation {
                    InsightsCardDetail(
                        card: openedCard,
                        title: openedCard.title,
                        presentation: detailPresentation,
                        macroExtraGrams: $macroExtraGrams,
                        macroRange: $macroRange,
                        metrics: metrics,
                        safeAreaTopInset: safeAreaTopInset,
                        reduceMotion: reduceMotion,
                        showsSheetHint: showsSheetHint,
                        state: openState,
                        onClose: close,
                        onSheetDrag: applySheetDrag,
                        onSheetRelease: { target in
                            releaseSheet(
                                target,
                                fullTopFraction: InsightsSafeAreaGeometry.fullSheetTopFraction(
                                    safeAreaTopInset: safeAreaTopInset,
                                    canvasHeight: metrics.canvas.height
                                )
                            )
                        },
                        onGrabberTap: {
                            toggleDetent(
                                fullTopFraction: InsightsSafeAreaGeometry.fullSheetTopFraction(
                                    safeAreaTopInset: safeAreaTopInset,
                                    canvasHeight: metrics.canvas.height
                                )
                            )
                        },
                        onRetry: retry,
                        onOpenLightnessPath: { showingWeightPath = true },
                        onSelectSummaryTile: selectSummaryTile
                    )
                    .zIndex(10)
                }

                if isAllProLockout, !stage.isBook {
                    allProGateOverlay(size: proxy.size)
                        .zIndex(20)
                }

                if introDirector.isShowing {
                    InsightsIntroOverlay(
                        director: introDirector,
                        playback: wallPlayback,
                        reduceMotion: reduceMotion,
                        isAppActive: scenePhase == .active,
                        isPro: gk.premium,
                        safeAreaTopInset: safeAreaTopInset
                    )
                    .zIndex(30)
                }
            }
        }
        .background(InsightsDeckPalette.page)
        .onChange(of: stage.isBook) { _, isBook in
            if isBook { settleIntoBook() }
        }
        .fullScreenCover(isPresented: $showingWeightPath) {
            WeightJourneyPage()
                .environmentObject(settingsData)
                .presentationBackground(Color.rafeLinen)
        }
        .task(id: modelLoadTaskKey) {
            let key = modelLoadTaskKey
            guard key.isVisible else { return }
            let isRetry = key.retryRevision != completedRetryRevision
            await loadModel(force: isRetry)
            guard !Task.isCancelled else { return }
            if isRetry { completedRetryRevision = key.retryRevision }
        }
        .task(id: entranceKey) {
            #if DEBUG
            if let card = RafeRehearsal.insightsCard, let index = cards.firstIndex(of: card) {
                currentIndex = index
            }
            #endif
            guard isVisible else {
                openTask?.cancel()
                settleOpenIfNeeded()
                introDirector.cancel()
                wallPlayback.stop()
                deckHeaderIsVisible = false
                deckIsDealingIn = false
                return
            }
            if phase == .reading && openState.isSheetTopSettled {
                settleAmbientMotionAfterDelay()
            }
            decideEntrance()
        }
        .task(id: premiumResolutionKey) {
            guard isVisible else {
                premiumResolutionTimedOut = false
                return
            }
            guard !gk.hasResolvedPremium else {
                premiumResolutionTimedOut = false
                return
            }
            premiumResolutionTimedOut = false
            do {
                try await Task.sleep(for: InsightsLockPagePolicy.premiumResolutionTimeout)
                try Task.checkCancellation()
                guard isVisible, !gk.hasResolvedPremium else { return }
                premiumResolutionTimedOut = true
            } catch {
                return
            }
        }
        .task(id: lockPageContext) {
            let scheduledContext = lockPageContext
            guard InsightsLockPagePolicy.shouldContinue(
                scheduled: scheduledContext,
                current: scheduledContext
            ) else {
                lockCardIsVisible = InsightsLockPagePolicy.shouldKeepLockCardVisible(
                    context: scheduledContext
                )
                return
            }

            lockCardIsVisible = false
            do {
                try await Task.sleep(for: InsightsLockPagePolicy.lockCardDelay)
                try Task.checkCancellation()
                guard InsightsLockPagePolicy.shouldContinue(
                    scheduled: scheduledContext,
                    current: lockPageContext
                ) else { return }
                withAnimation(.easeOut(duration: 0.7)) {
                    lockCardIsVisible = true
                }

                try await Task.sleep(for: InsightsLockPagePolicy.delayAfterLockCard)
                try Task.checkCancellation()
                guard InsightsLockPagePolicy.shouldContinue(
                    scheduled: scheduledContext,
                    current: lockPageContext
                ) else { return }
                didPresentInsightsPaywallThisSession = true
                paywall.present(.insights)
            } catch {
                return
            }
        }
        .task(id: introDirector.blurOn) {
            guard introDirector.blurOn, introDirector.mode == .full else { return }
            do {
                try await Task.sleep(for: .milliseconds(650))
                try Task.checkCancellation()
                guard isVisible, scenePhase == .active, introDirector.blurOn else { return }
                wallPlayback.pause()
            } catch {
                return
            }
        }
        .onChange(of: introDirector.deckVisible) { _, isVisible in
            if isVisible {
                withAnimation(.easeOut(duration: 0.65)) { deckHeaderIsVisible = true }
            }
        }
        .onChange(of: introDirector.isDealing) { _, isDealing in
            if isDealing { deckIsDealingIn = true }
        }
        .onChange(of: introDirector.isShowing) { _, isShowing in
            if !isShowing { wallPlayback.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in
            // A meal was added, edited or removed — including from this
            // deck's own editor, which leaves the count and the latest date
            // untouched.
            mealsRevision &+= 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeWaterChanged)) { _ in
            mealsRevision &+= 1
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onChange(of: store.model) { _, _ in
            rebuildArtworkCache()
        }
        .onChange(of: macroRange) { _, _ in
            refreshMacroArtworkCache()
        }
        .onChange(of: macroExtraGrams) { _, _ in
            refreshMacroArtworkCache()
        }
        .onChange(of: scenePhase) { _, newPhase in
            pageDragX = 0
            if newPhase == .active {
                if phase == .reading && openState.isSheetTopSettled {
                    settleAmbientMotionAfterDelay()
                }
                return
            }
            // A gesture and the timed open are cancelled when the scene leaves
            // the foreground; an in-flight open settles with its sheet.
            openTask?.cancel()
            settleOpenIfNeeded()
            if introDirector.isShowing { introDirector.jumpToHandoff() }
            wallPlayback.stop()
        }
        .onDisappear {
            pageDragX = 0
            openTask?.cancel()
            settleOpenIfNeeded()
            #if DEBUG
            hitchMonitor.stop()
            #endif
            introDirector.cancel()
            wallPlayback.stop()
        }
    }

    // MARK: - Data

    /// Everything the view can know for free. The store turns this into a
    /// fingerprint with two counts and one row, never a full fetch.
    private var reloadTrigger: InsightsDeckReloadTrigger {
        InsightsDeckReloadTrigger(
            revision: mealsRevision,
            weightSaveCount: weightStore.saveCount,
            weightGoalKilograms: weightStore.goalKilograms,
            stage: currentStage,
            isPro: gk.premium
        )
    }

    private var modelLoadTaskKey: ModelLoadTaskKey {
        ModelLoadTaskKey(
            trigger: reloadTrigger,
            isVisible: isVisible,
            retryRevision: retryRevision
        )
    }

    private var currentStage: LifeStage {
        YouLogic.lifeStage(
            settingsData.stage,
            fallback: profiles.max { $0.updatedAt < $1.updatedAt }?.activeLifeStage ?? .normal
        )
    }

    @MainActor
    private func provider() -> SwiftDataSixtyDaysProvider {
        SwiftDataSixtyDaysProvider(modelContext: modelContext, onboardingData: settingsData)
    }

    @MainActor
    private func loadModel(force: Bool = false) async {
        guard isVisible, !Task.isCancelled else { return }
        let trigger = reloadTrigger
        if force {
            await store.retry(
                context: modelContext,
                trigger: trigger,
                provider: provider(),
                weightEntries: weightStore.entries,
                now: .now
            )
        } else {
            await store.load(
                context: modelContext,
                trigger: trigger,
                provider: provider(),
                weightEntries: weightStore.entries,
                now: .now
            )
        }
    }

    private func retry() {
        guard isVisible else { return }
        retryRevision &+= 1
    }

    // MARK: - Card state

    private func state(for card: InsightsCardID) -> CardState<InsightsCardModel> {
        store.model.state(for: card)
    }

    private func gardenModel(for card: InsightsCardID) -> GardenCardModel? {
        if case .ready(.garden(let model)) = state(for: card) { return model }
        return nil
    }

    private func macrosModel(for card: InsightsCardID) -> MacrosCardModel? {
        if case .ready(.macros(let model)) = state(for: card) { return model }
        return nil
    }

    private func weightModel(for card: InsightsCardID) -> WeightCardModel? {
        if case .ready(.weight(let model)) = state(for: card) { return model }
        return nil
    }

    private func rhythmModel(for card: InsightsCardID) -> RhythmCardModel? {
        if case .ready(.rhythm(let model)) = state(for: card) { return model }
        return nil
    }

    private func rhythmArtStyle(for card: InsightsCardID) -> RhythmCardArtStyle {
        rhythmModel(for: card)?.artStyle ?? .forStage(currentStage)
    }

    private func sheetContent(for card: InsightsCardID) -> InsightsSheetContent {
        switch state(for: card) {
        case .ready(.summary(let model)):
            return .summary(model)
        case .ready(.garden(let model)):
            return .garden(model)
        case .ready(.macros(let model)):
            return .macros(model)
        case .ready(.weight(let model)):
            return .weight(model)
        case .ready(.rhythm(let model)):
            return .rhythm(model)
        case .ready(.placeholder(let content)):
            return .placeholder(content)
        case .empty(let reason):
            return .message(
                title: reason.title,
                message: reason.message,
                nextStep: reason.nextStep,
                actionTitle: nil
            )
        case .locked(let reason):
            return .message(
                title: reason.title,
                message: reason.message,
                nextStep: nil,
                actionTitle: nil
            )
        case .loading:
            return .message(
                title: card.title,
                message: "Reading your days…",
                nextStep: nil,
                actionTitle: nil
            )
        case .failed:
            return .message(
                title: "This card could not load",
                message: "Nothing you logged was lost.",
                nextStep: nil,
                actionTitle: "Try again"
            )
        }
    }

    private var todaysVisitor: GardenVisitor? {
        GardenVisitors.visitor(on: .now, loggedDays: HabitMemory.shared.snapshot.days.map(\.day))
    }

    private func makeArtworkInputs(for card: InsightsCardID) -> InsightsCardArtInputs {
        let garden = gardenModel(for: card)
        let macros = macrosModel(for: card)
        let weight = weightModel(for: card)
        return InsightsCardArtInputs(
            gardenTendedDays: garden?.tendedDays ?? GardenCardBuilder.minimumTendedDays,
            gardenColours: garden?.tendedFlowers ?? [],
            macroOrbScales: macros?.orbScales(range: macroRange, extraGrams: macroExtraGrams) ?? [],
            weightTrendPoints: weight?.range(.month).chartEntries ?? [],
            rhythmArtStyle: rhythmArtStyle(for: card)
        )
    }

    private func makeDetailPresentation(for card: InsightsCardID) -> InsightsCardDetailPresentation {
        InsightsCardDetailPresentation(sheetContent: sheetContent(for: card))
    }

    private func cardFaceCopy(for card: InsightsCardID) -> InsightsCardFaceCopy {
        faceCopyByCard[card] ?? InsightsCardFaceCopy.placeholder(for: card)
    }

    private func rebuildArtworkCache() {
        var updatedArtwork: [InsightsCardID: InsightsCardArtInputs] = [:]
        var updatedFaceCopy: [InsightsCardID: InsightsCardFaceCopy] = [:]
        for card in cards {
            updatedArtwork[card] = makeArtworkInputs(for: card)
            updatedFaceCopy[card] = InsightsCardFaceCopy.make(
                card: card,
                state: state(for: card),
                summaryStatistics: summaryStatisticsForFace()
            )
        }
        artworkByCard = updatedArtwork
        faceCopyByCard = updatedFaceCopy
        if let openedCard {
            detailPresentation = makeDetailPresentation(for: openedCard)
        }
    }

    private func refreshMacroArtworkCache() {
        var updated = artworkByCard
        for card in cards {
            let current = updated[card] ?? .placeholder(for: card, stage: currentStage)
            updated[card] = InsightsCardArtInputs(
                gardenTendedDays: current.gardenTendedDays,
                gardenColours: current.gardenColours,
                macroOrbScales: macrosModel(for: card)?.orbScales(
                    range: macroRange,
                    extraGrams: macroExtraGrams
                ) ?? [],
                weightTrendPoints: current.weightTrendPoints,
                rhythmArtStyle: current.rhythmArtStyle
            )
        }
        artworkByCard = updated
    }

    private func cardSubtitle(for card: InsightsCardID) -> String {
        switch state(for: card) {
        case .ready(.summary(let model)):
            return model.subtitle
        case .ready(.garden(let model)):
            return "\(model.tendedDays) of \(model.dayCount) days tended"
        case .ready(.macros(let model)):
            return "\(model.macroDayCount) days with macros"
        case .ready(.weight(let model)):
            return model.subtitle
        case .ready(.rhythm(let model)):
            return model.subtitle
        case .ready(.placeholder(let content)):
            return content.subtitle
        case .empty(let reason):
            return reason.title
        case .locked:
            return "Part of Rafe Pro"
        case .loading:
            return "Reading your days"
        case .failed:
            return "Waiting to try again"
        }
    }

    // MARK: - The second page

    /// Where the deck ends. The next card fades out before the fold, and no
    /// card ever slides behind the tabs, the clock or the camera.
    private func deckEdge(deckWidth: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [InsightsDeckPalette.page.opacity(0), InsightsDeckPalette.page],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 32)
            .frame(width: deckWidth, alignment: .trailing)
            InsightsDeckPalette.page
                .padding(.leading, deckWidth)
                .ignoresSafeArea(edges: [.vertical, .trailing])
            if stage.systemColumn == .leading {
                InsightsDeckPalette.page
                    .frame(width: stage.railColumnWidth)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ignoresSafeArea()
            }
        }
    }

    /// With two pages, the card in the middle of the deck is always open on
    /// the page beside it: the same content its sheet holds on a phone.
    @ViewBuilder
    private func readingPage(size: CGSize) -> some View {
        if isAllProLockout {
            allProGateOverlay(size: size)
                .frame(width: size.width, height: size.height)
        } else {
            let card = currentCard
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(card.title)
                        .font(.rafeSerif(32, .semibold))
                        .foregroundStyle(InsightsDeckPalette.ink)
                        .accessibilityAddTraits(.isHeader)
                    InsightsSheetBody(
                        content: sheetContent(for: card),
                        macroExtraGrams: $macroExtraGrams,
                        macroRange: $macroRange,
                        reduceMotion: reduceMotion,
                        onRetry: retry,
                        onOpenLightnessPath: { showingWeightPath = true },
                        onSelectSummaryTile: selectSummaryTile
                    )
                    .equatable()
                }
                .padding(.horizontal, 22)
                .padding(.top, 8 + stage.topClearance)
                .padding(.bottom, stage.bottomClearance(160))
                .frame(maxWidth: RafeStage.pageContentWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            // The card's color, over the whole page: up to the top edge, and
            // behind the side bar.
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    InsightsDeckPalette.page
                    LinearGradient(
                        colors: [InsightsDeckPalette.sheetTint(for: card), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 264)
                }
                .rafeUnderTheRail()
                .accessibilityHidden(true)
            }
            .id(card)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: card)
            .frame(width: size.width)
            .opacity(deckIsDealingIn || introDirector.isSettled ? 1 : 0)
        }
    }

    /// She unfolded the phone while a card's sheet was up. Its content is now
    /// on the second page, so the sheet and the big poster simply go.
    private func settleIntoBook() {
        guard openedCard != nil else { return }
        openTask?.cancel()
        openTask = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            detailPresentation = nil
            openedCard = nil
            sheetTopFraction = DeckMetrics.closedTopFraction
            openState.finishClosing()
        }
    }

    // MARK: - Browse layer

    private func browseLayer(metrics: DeckMetrics, safeAreaTopInset: CGFloat) -> some View {
        let deckControlsVisible = deckIsDealingIn || introDirector.isSettled
        return ZStack(alignment: .top) {
            InsightsOpenStateBoundary(state: openState) { state in
                header(
                    metrics: metrics,
                    safeAreaTopInset: safeAreaTopInset
                )
                .opacity(deckHeaderIsVisible ? 1 - state.openProgress : 0)
                .offset(y: deckHeaderIsVisible ? -14 * CGFloat(state.openProgress) : -14)
                .accessibilityHidden(state.phase != .browsing)
            }

            InsightsOpenStateBoundary(state: openState) { state in
                cardStack(metrics: metrics, state: state)
                    .allowsHitTesting(state.phase == .browsing && !isAllProLockout && deckIsDealingIn)
                    .accessibilityHidden(state.phase != .browsing)
            }

            InsightsOpenStateBoundary(state: openState) { state in
                pageDots(metrics: metrics)
                    .opacity(deckControlsVisible ? 1 - state.openProgress : 0)
                    .allowsHitTesting(!isAllProLockout && deckControlsVisible && state.phase == .browsing)
                    .accessibilityHidden(state.phase != .browsing)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .simultaneousGesture(pagingGesture())
    }

    private func header(metrics: DeckMetrics, safeAreaTopInset: CGFloat) -> some View {
        let titleOrigin = InsightsDeckHeaderGeometry.headerTitleOrigin(
            canvas: metrics.canvas,
            safeAreaTopInset: safeAreaTopInset
        )
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Insights")
                    .font(.rafeSerif(32, .semibold))
                    .foregroundStyle(InsightsDeckPalette.ink)
                    .accessibilityAddTraits(.isHeader)
                    #if DEBUG
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 1.2)
                            .onEnded { _ in replayIntro() }
                    )
                    #endif
                Text(cardSubtitle(for: currentCard))
                    .font(.rafeSans(14, .medium))
                    .foregroundStyle(InsightsDeckPalette.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Text("\(currentIndex + 1) / \(cards.count)")
                .font(.rafeSans(13, .semibold))
                .foregroundStyle(InsightsDeckPalette.inkSoft)
                .monospacedDigit()
                .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, InsightsDeckHeaderGeometry.horizontalInset(for: metrics.canvas.width))
        .padding(.top, titleOrigin.y)
        .accessibilityElement(children: .combine)
    }

    private func cardStack(metrics: DeckMetrics, state: InsightsOpenState) -> some View {
        let translation = state.phase == .browsing ? pageDragX : 0
        let resisted = DeckLayout.resistedOffset(
            translation,
            current: currentIndex,
            count: cards.count
        )
        let position = Double(currentIndex)
            - DeckLayout.dragFraction(translation: resisted, step: metrics.step)

        return ZStack {
            ForEach(cards.indices, id: \.self) { index in
                if let sideCard = card(at: index) {
                    let offset = Double(index) - position
                    if abs(offset) < 2.4 {
                        cardSlot(card: sideCard, index: index, offset: offset, metrics: metrics, openState: state)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cardSlot(
        card: InsightsCardID,
        index: Int,
        offset: Double,
        metrics: DeckMetrics,
        openState: InsightsOpenState
    ) -> some View {
        let transform = DeckLayout.cardTransform(offset: offset)
        let cardState = state(for: card)
        let parallax = reduceMotion || cardState.isLocked
            ? DeckParallax(back: 0, front: 0)
            : DeckLayout.parallax(offset: offset)
        let isCentred = abs(offset) < 0.35
        let hasEntered = deckIsDealingIn || introDirector.isSettled
        let dealDelay = reduceMotion ? 0 : InsightsDeckDealPolicy.delay(
            for: index,
            settled: introDirector.isSettled
        )
        let dealScale: CGFloat = hasEntered ? 1 : 0.62
        let dealOpacity: Double = hasEntered ? 1 : (index == 0 ? 1 : 0)
        let rendersArt = abs(index - currentIndex) <= 1
        let art = artworkByCard[card] ?? .placeholder(for: card, stage: currentStage)

        return OpenedCardLayer(
            card: card,
            openedCard: openedCard,
            offset: offset,
            step: metrics.step,
            metrics: metrics,
            baseTransform: transform,
            dealScale: dealScale,
            dealOpacity: dealOpacity,
            isCurrent: isCentred,
            isLocked: cardState.isLocked,
            isLockedOut: isAllProLockout,
            rendersArt: rendersArt,
            reduceMotion: reduceMotion,
            isVisible: isVisible,
            sceneIsActive: scenePhase == .active,
            isLowPowerModeEnabled: isLowPowerModeEnabled,
            introIsShowing: introDirector.isShowing,
            state: openState
        ) { progress, isClosing, artIsActive, cornerRadius in
            cardFace(
                card: card,
                metrics: metrics,
                state: cardState,
                rendersArt: rendersArt,
                parallax: DeckParallax(
                    back: DeckLayout.lerp(parallax.back, 0, progress),
                    front: DeckLayout.lerp(parallax.front, 0, progress)
                ),
                isCurrent: isCentred,
                showsClosedLabel: openedCard == nil,
                art: art,
                progress: progress,
                isClosing: isClosing,
                artIsActive: artIsActive,
                cornerRadius: cornerRadius
            )
        }
        .contentShape(Rectangle())
        .onTapGesture {
            handleTap(card: card, isCentred: isCentred, offset: offset)
        }
        .zIndex(transform.zIndex)
        .animation(
            reduceMotion
                ? .easeInOut(duration: 0.22)
                : .timingCurve(0.22, 1, 0.36, 1, duration: 0.85).delay(dealDelay),
            value: deckIsDealingIn
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(cardState.isLocked
            ? Text("\(card.title), Pro feature, double tap to see Rafe Pro")
            : accessibilityLabel(card: card, state: cardState))
        .accessibilityHint(cardState.isLocked
            ? Text("Shows Rafe Pro")
            : Text(stage.isBook ? "Shown on the page beside it" : "Opens the card"))
        .accessibilityAction {
            handleTap(card: card, isCentred: isCentred, offset: offset)
        }
        .accessibilityFocused($cardFocused, equals: card)
        .accessibilityHidden(abs(offset) > 0.5)
    }

    private func cardFace(
        card: InsightsCardID,
        metrics: DeckMetrics,
        state: CardState<InsightsCardModel>,
        rendersArt: Bool,
        parallax: DeckParallax,
        isCurrent: Bool,
        showsClosedLabel: Bool,
        art: InsightsCardArtInputs,
        progress: Double,
        isClosing: Bool,
        artIsActive: Bool,
        cornerRadius: CGFloat
    ) -> some View {
        let faceCopy = cardFaceCopy(for: card)
        let size = metrics.posterSize
        let scale = size.width / 390
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let faceOpacity = isClosing
            ? InsightsOpenFace.closingOpacity(progress: progress)
            : InsightsOpenFace.opacity(progress: progress)
        let closedLabelOpacity = showsClosedLabel ? 1.0 : 0.0
        let closedTitleVerticalCorrection = (
            size.height * metrics.closedCardScale - metrics.cardHeight
        ) / max(metrics.closedCardScale * 2, 0.001)

        return ZStack(alignment: .topLeading) {
            if rendersArt {
                InsightsCardArtView(
                    card: card,
                    isActive: artIsActive && isCurrent && !state.isLocked,
                    backOffset: parallax.back,
                    frontOffset: parallax.front,
                    gardenTendedDays: art.gardenTendedDays,
                    gardenColours: art.gardenColours,
                    gardenVisitor: card == .garden && !state.isLocked ? todaysVisitor : nil,
                    macroOrbScales: art.macroOrbScales,
                    weightTrendPoints: art.weightTrendPoints,
                    rhythmArtStyle: art.rhythmArtStyle
                )
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
            } else {
                LinearGradient(
                    colors: InsightsDeckPalette.gradient(for: card),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
            }

            InsightsCardFaceLayer(
                card: card,
                copy: faceCopy,
                size: size,
                cornerRadius: cornerRadius
            )
            .opacity(faceOpacity)

            Text(card.title)
                .font(.rafeSerif(metrics.titleFontSize, .semibold))
                .tracking(metrics.titleFontSize * -0.025)
                .foregroundStyle(InsightsDeckPalette.ink(for: card))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.leading, 31 * scale)
                .padding(.top, 58 * scale)
                .offset(y: closedTitleVerticalCorrection)
                .opacity(closedLabelOpacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            if state.isLocked {
                lockedCardOverlay
                    .clipShape(shape)
                    .transition(.opacity)
            }

            chip(for: card, state: state)
                .padding(16 / max(metrics.closedCardScale, 0.001))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .opacity(closedLabelOpacity)
        }
        .frame(width: size.width, height: size.height)
        .opacity(state.isLoading ? 0.62 : 1)
    }

    private func summaryStatisticsForFace() -> SummaryWindowStatistics? {
        guard case .ready(.summary(let model)) = state(for: .summary) else { return nil }
        return model.statistics
    }

    @ViewBuilder
    private func chip(for card: InsightsCardID, state: CardState<InsightsCardModel>) -> some View {
        if state.isLocked {
            chipLabel(
                text: "Pro",
                symbol: "lock.fill",
                ink: InsightsDeckPalette.pine,
                background: InsightsDeckPalette.cream
            )
        } else if case .empty = state {
            chipLabel(
                text: "Not enough yet",
                symbol: nil,
                ink: InsightsDeckPalette.ink(for: card),
                background: InsightsDeckPalette.cream.opacity(0.55)
            )
        }
    }

    private func chipLabel(text: String, symbol: String?, ink: Color, background: Color) -> some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
            }
            Text(text)
                .font(.rafeSans(9, .semibold))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(background))
    }

    private func pageDots(metrics: DeckMetrics) -> some View {
        RafeCarouselDots(
            items: cards,
            selection: currentCard,
            activeColor: InsightsDeckPalette.highlight,
            inactiveColor: InsightsDeckPalette.inkSoft.opacity(0.35),
            reduceMotion: reduceMotion
        )
        .padding(.top, metrics.dotsTop)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func accessibilityLabel(card: InsightsCardID, state: CardState<InsightsCardModel>) -> Text {
        let base = "\(card.title), \(cardSubtitle(for: card))"
        return Text(state.isLocked ? "\(base), locked" : base)
    }

    // MARK: - Gestures

    private func pagingGesture() -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                // The first 20 pt of the left edge belong to the system.
                guard phase == .browsing,
                      !isAllProLockout,
                      scenePhase == .active,
                      value.startLocation.x >= 20 else {
                    pageDragX = 0
                    return
                }
                pageDragX = value.translation.width
            }
            .onEnded { value in
                let result = scenePhase == .active
                    ? DeckPagingGesture.resolve(
                        startX: value.startLocation.x,
                        translationX: value.translation.width,
                        velocityX: value.velocity.width / 1000,
                        current: currentIndex,
                        count: cards.count,
                        phase: phase,
                        isLockedOut: isAllProLockout
                    )
                    : .none
                let target: Int
                switch result {
                case .none:
                    target = currentIndex
                case .target(let resolvedTarget):
                    target = resolvedTarget
                    RafeFeedback.haptic(.selection)
                }
                withAnimation(pageAnimation) {
                    currentIndex = target
                    pageDragX = 0
                }
            }
    }

    private func handleTap(card: InsightsCardID, isCentred: Bool, offset: Double) {
        guard phase == .browsing else { return }
        let cardState = state(for: card)
        guard !cardState.isLocked else {
            routeLockedCard(card)
            return
        }
        guard isCentred else {
            let target = min(max(currentIndex + Int(offset.rounded()), 0), cards.count - 1)
            guard target != currentIndex else { return }
            RafeFeedback.haptic(.selection)
            withAnimation(pageAnimation) { currentIndex = target }
            return
        }
        guard !cardState.isLoading else { return }
        // With two pages the card is already open, on the page beside it.
        guard !stage.isBook else { return }
        open(card)
    }

    private func routeLockedCard(_ card: InsightsCardID) {
        guard premiumDecisionReady,
              !introDirector.isShowing,
              state(for: card).isLocked else { return }
        InsightsLockedCardRouter.presentPaywall(using: paywall)
    }

    private func selectSummaryTile(_ tile: SummaryTileModel) {
        guard phase == .reading || stage.isBook else { return }
        if state(for: tile.card).isLocked {
            routeLockedCard(tile.card)
            return
        }
        if stage.isBook {
            guard let target = cards.firstIndex(of: tile.card) else { return }
            RafeFeedback.haptic(.selection)
            withAnimation(pageAnimation) { currentIndex = target }
            return
        }
        openSummaryDestination(tile.card)
    }

    // MARK: - Open and close

    private func open(_ card: InsightsCardID) {
        guard phase == .browsing, scenePhase == .active, !isAllProLockout, !stage.isBook else { return }
        openTask?.cancel()
        pageDragX = 0
        let presentation = makeDetailPresentation(for: card)
        showsSheetHint = InsightsSheetHint.takeOpen()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            openState.beginOpening()
            openedCard = card
            detailPresentation = presentation
        }
        RafeFeedback.haptic(.soft(0.7))

        #if DEBUG
        signposts.beginOpen()
        hitchMonitor.start(state: openState, card: card)
        #endif

        let openingAnimation: Animation = reduceMotion
            ? .easeInOut(duration: 0.25)
            : .timingCurve(0.32, 0.72, 0, 1, duration: InsightsOpenTimeline.posterOpenDuration)
        let mountDelay: Duration = reduceMotion ? .milliseconds(120) : InsightsOpenTimeline.sheetContentMountDelay
        let riseStart: Duration = reduceMotion ? mountDelay : InsightsOpenTimeline.sheetRiseStart
        let layoutDelay: Duration = reduceMotion ? .zero : InsightsOpenTimeline.sheetLayoutSettleDelay

        openTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled,
                  openedCard == card,
                  phase == .opening,
                  isVisible,
                  scenePhase == .active else { return }
            try? await Task.sleep(for: .milliseconds(32))
            guard !Task.isCancelled,
                  openedCard == card,
                  phase == .opening,
                  isVisible,
                  scenePhase == .active else { return }

            withAnimation(openingAnimation, completionCriteria: .logicallyComplete) {
                openProgress = 1
            } completion: {
                guard openedCard == card, phase == .opening else { return }
                openState.finishOpening()
                #if DEBUG
                signposts.endOpen()
                #endif
                if openState.isSheetTopSettled { settleAmbientMotionAfterDelay() }
            }

            try? await Task.sleep(for: mountDelay - .milliseconds(32))
            guard !Task.isCancelled,
                  openedCard == card,
                  phase == .opening || phase == .reading,
                  isVisible,
                  scenePhase == .active else { return }
            #if DEBUG
            signposts.beginSheetMount()
            #endif
            var mountTransaction = Transaction()
            mountTransaction.disablesAnimations = true
            withTransaction(mountTransaction) {
                openState.mountSheetContent()
            }
            #if DEBUG
            DispatchQueue.main.async { signposts.endSheetMount() }
            #endif

            if layoutDelay > .zero {
                try? await Task.sleep(for: layoutDelay)
                guard !Task.isCancelled,
                      openedCard == card,
                      phase == .opening || phase == .reading,
                      isVisible,
                      scenePhase == .active else { return }
            }
            let remainingRiseDelay = riseStart - mountDelay - layoutDelay
            if remainingRiseDelay > .zero {
                try? await Task.sleep(for: remainingRiseDelay)
                guard !Task.isCancelled,
                      openedCard == card,
                      phase == .opening || phase == .reading,
                      isVisible,
                      scenePhase == .active else { return }
            }
            sheetDetent = .half
            animateSheetTop(to: DeckMetrics.halfTopFraction)
        }
    }

    private func openSummaryDestination(_ card: InsightsCardID) {
        guard let target = cards.firstIndex(of: card) else { return }
        close {
            guard phase == .browsing else { return }
            guard target != currentIndex else {
                open(card)
                return
            }
            withAnimation(pageAnimation, completionCriteria: .logicallyComplete) {
                currentIndex = target
            } completion: {
                guard phase == .browsing else { return }
                open(card)
            }
        }
    }

    private func close() {
        closeAfterAnimation {}
    }

    private func close(_ completion: @escaping () -> Void) {
        closeAfterAnimation(completion)
    }

    private func closeAfterAnimation(_ completion: @escaping () -> Void) {
        guard phase == .reading || phase == .opening, let closingCard = openedCard else { return }
        openState.beginClosing()
        openTask?.cancel()
        openTask = nil
        pageDragX = 0
        #if DEBUG
        signposts.endOpen()
        signposts.endSheetRise()
        signposts.beginClose()
        #endif

        withAnimation(.easeInOut(duration: reduceMotion ? 0.18 : 0.28)) {
            sheetTopFraction = DeckMetrics.closedTopFraction
        }

        let animation: Animation = reduceMotion
            ? .easeInOut(duration: 0.25)
            : .timingCurve(0.32, 0.72, 0, 1, duration: InsightsOpenTimeline.posterCloseDuration)

        withAnimation(animation, completionCriteria: .logicallyComplete) {
            openProgress = 0
        } completion: {
            guard phase == .closing, openedCard == closingCard else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                detailPresentation = nil
                openedCard = nil
                sheetTopFraction = DeckMetrics.closedTopFraction
                openState.finishClosing()
                macroExtraGrams = 0
            }
            #if DEBUG
            signposts.endClose()
            hitchMonitor.stop()
            #endif
            cardFocused = closingCard
            completion()
        }
    }

    private func settleOpenIfNeeded() {
        guard phase == .opening || (phase == .reading && !isSheetContentMounted) else {
            openTask?.cancel()
            return
        }
        openTask?.cancel()
        openTask = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            openProgress = 1
            openState.mountSheetContent()
            sheetTopFraction = DeckMetrics.halfTopFraction
            sheetDetent = .half
            openState.isSheetTopSettled = true
            openState.ambientMotionSettled = false
            phase = .reading
        }
        #if DEBUG
        signposts.endOpen()
        signposts.endSheetMount()
        signposts.endSheetRise()
        #endif
        settleAmbientMotionAfterDelay()
    }

    private func animateSheetTop(to target: CGFloat) {
        openState.markSheetTopUnsettled()
        openState.pauseAmbientMotion()
        #if DEBUG
        signposts.beginSheetRise()
        #endif
        withAnimation(sheetAnimation, completionCriteria: .logicallyComplete) {
            sheetTopFraction = target
        } completion: {
            guard abs(sheetTopFraction - target) < 0.001 else {
                #if DEBUG
                signposts.endSheetRise()
                #endif
                return
            }
            openState.markSheetTopSettled()
            #if DEBUG
            signposts.endSheetRise()
            #endif
            settleAmbientMotionAfterDelay()
        }
    }

    private func settleAmbientMotionAfterDelay() {
        Task { @MainActor in
            try? await Task.sleep(for: InsightsOpenTimeline.ambientSettleDelay)
            guard phase == .reading,
                  openState.isSheetTopSettled,
                  sheetTopFraction > DeckMetrics.halfTopFraction * 0.6,
                  isVisible,
                  scenePhase == .active else { return }
            openState.markAmbientMotionSettled()
        }
    }

    // MARK: - Sheet

    private func applySheetDrag(_ fraction: CGFloat) {
        guard phase == .reading || phase == .opening else { return }
        openState.markSheetTopUnsettled()
        openState.pauseAmbientMotion()
        sheetTopFraction = fraction
    }

    private func releaseSheet(_ target: InsightsSheetTarget, fullTopFraction: CGFloat) {
        switch target {
        case .full:
            sheetDetent = .full
            RafeFeedback.haptic(.light())
            animateSheetTop(to: fullTopFraction)
        case .half:
            sheetDetent = .half
            RafeFeedback.haptic(.light())
            animateSheetTop(to: DeckMetrics.halfTopFraction)
        case .close:
            close()
        }
    }

    private func toggleDetent(fullTopFraction: CGFloat) {
        guard phase == .reading || phase == .opening else { return }
        RafeFeedback.haptic(.light())
        switch sheetDetent {
        case .full:
            sheetDetent = .half
            animateSheetTop(to: DeckMetrics.halfTopFraction)
        case .half:
            sheetDetent = .full
            animateSheetTop(to: fullTopFraction)
        }
    }

    // MARK: - Derived

    private var premiumDecisionReady: Bool {
        gk.hasResolvedPremium || premiumResolutionTimedOut
    }

    private var isAllProLockout: Bool {
        premiumDecisionReady && !gk.premium && !PlanConfig.insightsDeckSummaryFree
    }

    private var lockPageContext: InsightsLockPageContext {
        InsightsLockPageContext(
            isPro: gk.premium,
            summaryFree: PlanConfig.insightsDeckSummaryFree,
            alreadyPresented: didPresentInsightsPaywallThisSession,
            isVisible: isVisible,
            sceneIsActive: scenePhase == .active,
            hasResolvedPremium: gk.hasResolvedPremium,
            premiumResolutionTimedOut: premiumResolutionTimedOut,
            introShowing: introDirector.isShowing
        )
    }

    private var entranceKey: String {
        "\(isVisible)-\(openedFromNotification)"
    }

    private var premiumResolutionKey: String {
        "\(isVisible)-\(gk.hasResolvedPremium)"
    }

    private func decideEntrance() {
        if openedFromNotification {
            introDirector.cancel()
            wallPlayback.stop()
        }
        let mode = InsightsIntroPolicy.shouldPlay(
            reduceMotion: reduceMotion,
            openedFromNotification: openedFromNotification,
            defaults: .standard
        )
        #if DEBUG
        InsightsIntroDiagnostics.decision(
            resolved: gk.hasResolvedPremium,
            premium: gk.premium,
            seen: InsightsIntroPolicy.hasSeen(defaults: .standard),
            notification: openedFromNotification,
            reduceMotion: reduceMotion,
            mode: mode,
            videoPresent: Bundle.main.url(forResource: "insights_wall", withExtension: "mp4") != nil
        )
        #endif
        beginEntrance(mode)
        if openedFromNotification { onNotificationOpenConsumed() }
    }

    private func beginEntrance(_ mode: InsightsIntroMode) {
        if mode == .none {
            introDirector.cancel()
            wallPlayback.stop()
        } else {
            introDirector.start(mode)
        }
        deckHeaderIsVisible = mode == .none || mode == .short
        deckIsDealingIn = mode == .none || mode == .short
        if mode == .full { wallPlayback.start() }
    }

    #if DEBUG
    private func replayIntro() {
        guard isVisible else { return }
        InsightsIntroPolicy.reset()
        introDirector.cancel()
        wallPlayback.stop()
        let mode: InsightsIntroMode = reduceMotion ? .short : .full
        InsightsIntroDiagnostics.decision(
            resolved: gk.hasResolvedPremium,
            premium: gk.premium,
            seen: InsightsIntroPolicy.hasSeen(defaults: .standard),
            notification: false,
            reduceMotion: reduceMotion,
            mode: mode,
            videoPresent: Bundle.main.url(forResource: "insights_wall", withExtension: "mp4") != nil,
            replay: true
        )
        beginEntrance(mode)
    }
    #endif

    private func presentInsightsPaywall() {
        guard premiumDecisionReady, !gk.premium, !introDirector.isShowing else { return }
        didPresentInsightsPaywallThisSession = true
        paywall.present(.insights)
    }

    private func allProGateOverlay(size: CGSize) -> some View {
        let scale = min(max(size.width, 1) / 390, 1.2)
        let horizontalFitWidth = max(size.width - 44 * scale, 1)
        return ZStack(alignment: .top) {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(InsightsDeckPalette.lockScrim)
                .frame(height: size.height * 740 / 844)
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: InsightsDeckPalette.lockMaskOpaque, location: 0),
                            .init(color: InsightsDeckPalette.lockMaskOpaque, location: 0.88),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                Image(systemName: "lock")
                    .font(.system(size: 30 * scale, weight: .regular))
                    .foregroundStyle(InsightsDeckPalette.cream)
                    .frame(width: 68 * scale, height: 68 * scale)
                    .background(InsightsDeckPalette.lockCardGlass, in: Circle())
                    .overlay(Circle().strokeBorder(InsightsDeckPalette.lockCardStroke, lineWidth: 1))
                    .background(.ultraThinMaterial, in: Circle())
                    .accessibilityHidden(true)

                Text("Subscribe to Pro to unlock")
                    .font(.rafeSerif(36 * scale, .semibold))
                    .tracking(-0.72 * scale)
                    .foregroundStyle(InsightsDeckPalette.cream)
                    .multilineTextAlignment(.center)
                    .frame(width: min(horizontalFitWidth, 300 * scale))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22 * scale)

                Text("Insights, drawn from your own days.")
                    .font(.rafeSans(16 * scale, .medium))
                    .foregroundStyle(InsightsDeckPalette.lockBody)
                    .multilineTextAlignment(.center)
                    .frame(width: min(horizontalFitWidth, 280 * scale))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12 * scale)

                Button(action: presentInsightsPaywall) {
                    Text("Subscribe to Pro").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.rafeSans(17 * scale, .bold))
                        .foregroundStyle(InsightsDeckPalette.lockButtonInk)
                        .frame(width: min(horizontalFitWidth, 268 * scale), height: 56 * scale)
                        .background(InsightsDeckPalette.mintGlow, in: Capsule())
                        .shadow(color: InsightsDeckPalette.lockButtonShadow, radius: 18 * scale, y: 8 * scale)
                }
                .buttonStyle(.rafePress)
                .padding(.top, 28 * scale)
                .accessibilityLabel("Subscribe to Pro")
                .accessibilityHint("Opens Rafe Pro plans")
            }
            .frame(maxWidth: .infinity)
            .padding(.top, size.height * 268 / 844)
            .opacity(lockCardIsVisible ? 1 : 0)
            .offset(y: lockCardIsVisible ? 0 : 18 * scale)
            .accessibilityHidden(!lockCardIsVisible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    private var lockedCardOverlay: some View {
        ZStack {
            Rectangle().fill(InsightsDeckPalette.lockScrim)
            VStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 22, weight: .medium))
                Text("Pro")
                    .font(.rafeSans(15, .semibold))
            }
            .foregroundStyle(InsightsDeckPalette.cream)
        }
        .accessibilityHidden(true)
    }

    private var pageAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.18) : .spring(response: 0.42, dampingFraction: 0.86)
    }

    private var sheetAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.46, dampingFraction: 0.88)
    }

}
