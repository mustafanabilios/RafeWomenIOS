import SwiftUI
import SwiftData
import UIKit

@MainActor
struct TalkToLogView: View {
    var entryDate: Date?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Query private var profiles: [WomanProfile]

    @State private var store: TalkToLogDraftStore?
    @State private var session: TalkToLogSession?
    @State private var showAIConsent = false
    @State private var didCheckEntry = false
    @State private var isStarting = false
    @State private var showsHoldTip = false
    @State private var confirmDiscard = false

    init(entryDate: Date? = nil) {
        self.entryDate = entryDate
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let store, let session {
                TalkToLogConversationView(
                    store: store,
                    session: session,
                    entryDate: entryDate,
                    isStarting: isStarting,
                    showsHoldTip: showsHoldTip,
                    onClose: close,
                    onRestart: startListening,
                    onOpenSettings: openSettings
                )
            } else {
                TalkToLogWelcomeView(isStarting: isStarting, onClose: close, onStart: startFromWelcome)
                    .rafeCenteredContent()
            }
        }
        .task { beginEntry() }
        .rafePageSheet(isPresented: $showAIConsent) {
            AIConsentSheet(onAllow: startListening)
        }
        .onDisappear { session?.end(reason: .userEnded) }
        .confirmationDialog("Discard this meal?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { closeNow() }
            Button("Keep logging", role: .cancel) {}
        } message: {
            Text("The foods on your plate haven't been saved yet.")
        }
        .interactiveDismissDisabled()
        .presentationBackground(Theme.background)
    }

    private func beginEntry() {
        guard !didCheckEntry else { return }
        didCheckEntry = true
        guard TalkToLogGate.open() else {
            dismiss()
            return
        }
        if AIConsent.granted {
            startListening()
        } else {
            showAIConsent = true
        }
    }

    private func startFromWelcome() {
        if AIConsent.granted { startListening() }
        else { showAIConsent = true }
    }

    private func startListening() {
        guard !isStarting else { return }
        let draftStore = TalkToLogDraftStore.live(modelContext: modelContext, entryDate: entryDate)
        let stage = profiles.max(by: { $0.updatedAt < $1.updatedAt })?.activeLifeStage ?? .normal
        let context = TalkToLogContext.make(lifeStage: stage)
        let liveSession = TalkToLogSession(
            store: draftStore,
            config: .init(
                companionVoice: TalkToLogSettings.companionVoiceEnabled,
                context: context,
                isPro: Gatekeeper.shared.premium
            )
        )
        store = draftStore
        session = liveSession
        isStarting = true

        Task { @MainActor in
            let started = await liveSession.start()
            isStarting = false
            guard started else { return }
            UserDefaults.standard.set(true, forKey: TalkToLogSettings.sawFirstSessionKey)
            guard TalkToLogSettings.holdTipsRemaining > 0 else { return }
            showsHoldTip = true
            TalkToLogSettings.consumeHoldTip()
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func close() {
        // Closing with unsaved foods used to drop them silently.
        if let store, store.hasItems, store.phase != .saved {
            confirmDiscard = true
            return
        }
        closeNow()
    }

    private func closeNow() {
        session?.end(reason: .userEnded)
        dismiss()
    }
}

@MainActor
private struct TalkToLogWelcomeView: View {
    let isStarting: Bool
    var onClose: () -> Void
    var onStart: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(Text("Close Talk to log"))
                Spacer()
                Text("Talk to log")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)

            Spacer(minLength: 14)
            TalkToLogOrb(phase: .idle, inputLevel: 0, outputLevel: 0, isStarting: false, compact: false)
                .frame(height: 214)
            Text("Say it in your own words.")
                .font(.homeSerif(.title2, .bold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            Text("Rafe will build your meal from the foods you mention. You can review it before saving.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 34)
                .padding(.top, 8)

            Spacer(minLength: 18)
            Button(action: onStart) {
                HStack(spacing: 9) {
                    if isStarting { ProgressView().tint(Theme.onPrimary) }
                    else { Image(systemName: "mic") }
                    Text(isStarting ? "Opening the microphone…" : "Start listening").lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(Capsule().fill(Theme.primaryFill))
            }
            .buttonStyle(.plain)
            .disabled(isStarting)
            .padding(.horizontal, 24)
            Text("Your voice is streamed for this estimate; Rafe never keeps the audio or a transcript.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .padding(.top, 12)
                .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

@MainActor
private struct TalkToLogConversationView: View {
    @ObservedObject var store: TalkToLogDraftStore
    let session: TalkToLogSession
    let entryDate: Date?
    let isStarting: Bool
    let showsHoldTip: Bool
    var onClose: () -> Void
    var onRestart: () -> Void
    var onOpenSettings: () -> Void

    @ObservedObject private var gatekeeper = Gatekeeper.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.rafeStage) private var stage
    @AppStorage("rafe.talk.rowHintSeen") private var rowHintSeen = false
    @State private var selectedMealType: MealType
    @State private var companionVoice: Bool
    @State private var openItemID: UUID?
    @State private var removingIDs: Set<UUID> = []
    @State private var chipsVisible = false
    @State private var selectedChip: String?
    @State private var saveMessage: String?
    @State private var showSavedBloom = false
    @State private var didPresentSavedBloom = false
    @State private var savedMealType: MealType = .breakfast
    @State private var savedKcal = 0
    @State private var savedItemCount = 0
    @State private var savedExcludedCount = 0
    @State private var freeLogsAfterSave: Int?
    @State private var isSaving = false
    @State private var awaitingResultID: UUID?

    /// On a phone the orb steps aside for the plate. With two pages the plate
    /// has a page of its own and the orb keeps its size.
    private var isCompact: Bool { store.hasItems && !stage.isBook }
    private var layoutAnimation: Animation { reduceMotion ? .linear(duration: 0.01) : .timingCurve(0.22, 1, 0.36, 1, duration: 0.7) }

    init(
        store: TalkToLogDraftStore,
        session: TalkToLogSession,
        entryDate: Date?,
        isStarting: Bool,
        showsHoldTip: Bool,
        onClose: @escaping () -> Void,
        onRestart: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.store = store
        self.session = session
        self.entryDate = entryDate
        self.isStarting = isStarting
        self.showsHoldTip = showsHoldTip
        self.onClose = onClose
        self.onRestart = onRestart
        self.onOpenSettings = onOpenSettings
        _selectedMealType = State(initialValue: MealDraft.guessedMealType(for: entryDate ?? .now))
        _companionVoice = State(initialValue: session.config.companionVoice)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                backgroundWash(size: geometry.size)
                RafeBookSpread {
                    VStack(spacing: 0) {
                        header
                        scrollContent
                    }
                } second: {
                    platePage
                }

                // Footer and toast each animate in their own small container.
                ZStack(alignment: .bottom) {
                    if store.hasItems && !showSavedBloom {
                        TalkPlateFooter(
                            store: store,
                            mealType: $selectedMealType,
                            excludedCount: store.excludedCount,
                            isAddingUp: store.isAddingUp,
                            isSaving: store.isAddingUp || isSaving,
                            saveMessage: saveMessage,
                            reduceMotion: reduceMotion,
                            onSave: saveMeal
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(layoutAnimation, value: store.hasItems)
                // The keyboard (editing a food) slides over the footer instead of
                // pushing it up on top of the editor's Re-analyze button.
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .rafeOverSecondPage(besideRail: false)
                .zIndex(1)

                ZStack(alignment: .bottom) {
                    if let removed = store.lastRemoved, !showSavedBloom {
                        TalkUndoToast(name: removed.item.name, onUndo: undoRemoved)
                            .padding(.bottom, geometry.safeAreaInsets.bottom + 190)
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    }
                }
                .animation(reduceMotion ? .linear(duration: 0.01) : .spring(response: 0.45, dampingFraction: 0.78), value: store.lastRemoved?.item.id)
                .rafeOverSecondPage(besideRail: false)
                .zIndex(2)

                if showSavedBloom {
                    TalkSavedBloom(
                        mealType: savedMealType,
                        calories: savedKcal,
                        itemCount: savedItemCount,
                        excludedCount: savedExcludedCount,
                        freeLogsLeft: freeLogsAfterSave,
                        reduceMotion: reduceMotion
                    )
                    .transition(.opacity)
                    .zIndex(5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(layoutAnimation, value: isCompact)
            .onChange(of: store.clarification?.prompt) { _, prompt in
                showClarification(after: prompt)
            }
            .onChange(of: store.phase) { _, phase in
                if phase == .saved { presentSavedBloom() }
            }
            .onChange(of: selectedMealType) { _, type in store.setPreferredMealType(type) }
            .onChange(of: store.items) { _, items in
                // Close the editor only when the Re-analyze she tapped finishes. The old
                // code closed any open editor whenever *any* item changed, and the row
                // toggled it again on top, so the editor flickered shut / reopened.
                guard let id = awaitingResultID else { return }
                guard let item = items.first(where: { $0.id == id }) else {
                    awaitingResultID = nil
                    return
                }
                switch item.state {
                case .analyzing:
                    break
                case .ready, .manual:
                    awaitingResultID = nil
                    if openItemID == id { withAnimation(layoutAnimation) { openItemID = nil } }
                case .failed:
                    // Keep the editor open so she sees "Couldn't reach Rafe" and can retry.
                    awaitingResultID = nil
                }
            }
        }
        .background(Theme.background)
        .onAppear {
            store.setPreferredMealType(selectedMealType)
            if let prompt = store.clarification?.prompt { showClarification(after: prompt) }
        }
    }

    private func backgroundWash(size: CGSize) -> some View {
        ZStack(alignment: .top) {
            Theme.background
            RadialGradient(
                colors: [Theme.brandTint.opacity(0.5), Theme.brandTint.opacity(0.18), .clear],
                center: UnitPoint(x: 0.5, y: 0.08),
                startRadius: 0,
                endRadius: max(size.width * 0.82, size.height * 0.58)
            )
            .frame(height: size.height * 0.6)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Theme.surface.opacity(0.7), in: Circle())
            }
            .buttonStyle(TalkPressStyle())
            .frame(width: 44, height: 44)
            .accessibilityLabel(Text("Close Talk to log"))

            Spacer(minLength: 4)
            VStack(spacing: 4) {
                Text("Talk to log")
                    .font(.themeSerif(size: 25, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                headerAllowance
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 4)
            Button {
                companionVoice.toggle()
                TalkToLogSettings.companionVoiceEnabled = companionVoice
                session.setCompanionVoice(companionVoice)
                RafeFeedback.haptic(.light())
            } label: {
                Image(systemName: companionVoice ? "speaker.wave.2" : "speaker.slash")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Theme.textPrimary.opacity(companionVoice ? 1 : 0.45))
                    .frame(width: 40, height: 40)
                    .background(Theme.surface.opacity(0.7), in: Circle())
            }
            .buttonStyle(TalkPressStyle())
            .frame(width: 44, height: 44)
            .accessibilityLabel(Text(companionVoice ? "Turn companion voice off" : "Turn companion voice on"))
            .accessibilityValue(Text(companionVoice ? "On" : "Off"))
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .padding(.top, 4 + stage.topClearance)
    }

    @ViewBuilder
    private var headerAllowance: some View {
        if let remaining = TalkToLogGate.freeLogsLeft() {
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(index < remaining ? Theme.petal : Theme.track)
                        .frame(width: 5, height: 5)
                }
                Text("\(remaining) free log\(remaining == 1 ? "" : "s") left")
                    .font(.themeSans(size: 11.5, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 3)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("\(remaining) of 3 free logs left"))
        } else if gatekeeper.premium {
            Text("Your companion is here")
                .font(.themeSans(size: 11.5, weight: .medium))
                .tracking(0.35)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var scrollContent: some View {
        followingThePlate {
            VStack(spacing: 0) {
                hero
                if store.hasItems, !stage.isBook {
                    plate
                        .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, store.hasItems && !stage.isBook ? 230 : 26)
        }
    }

    /// With two pages: she talks on one side and watches her plate fill on
    /// the other.
    private var platePage: some View {
        followingThePlate {
            VStack(spacing: 0) {
                if store.hasItems {
                    plate
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "leaf")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(Theme.accent)
                            .accessibilityHidden(true)
                        Text("Your plate")
                            .font(.themeSerif(size: 21, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                        Text("The foods you say land here.")
                            .font(.themeSans(size: 13.5, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 150)
                    .accessibilityElement(children: .combine)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18 + stage.topClearance)
            .padding(.bottom, store.hasItems ? 230 : 26)
        }
        .animation(layoutAnimation, value: store.hasItems)
    }

    /// Scrolls to each new food, and to the one she opens.
    private func followingThePlate<Page: View>(@ViewBuilder _ page: () -> Page) -> some View {
        let content = page()
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                content
            }
            .onChange(of: store.items.last?.id) { _, id in
                guard let id else { return }
                withAnimation(layoutAnimation) { proxy.scrollTo(id, anchor: .bottom) }
            }
            .onChange(of: openItemID) { _, id in
                guard let id else { return }
                withAnimation(layoutAnimation) { proxy.scrollTo(id, anchor: .center) }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Button(action: tapOrb) {
                TalkToLogOrb(
                    phase: store.phase,
                    inputLevel: store.inputLevel,
                    outputLevel: store.outputLevel,
                    isStarting: isStarting,
                    compact: isCompact
                )
                .frame(width: 240, height: 240)
                .scaleEffect(isCompact ? 0.6 : 1, anchor: .top)
                .frame(height: isCompact ? 146 : 240, alignment: .top)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(TalkPressStyle())
            .disabled(isStarting || store.phase == .saved || (isCompact && isFailed))
            .accessibilityLabel(Text(orbAccessibilityLabel))
            .padding(.top, isCompact ? 0 : 8)

            TalkPhasePill(phase: store.phase, isStarting: isStarting, reduceMotion: reduceMotion)
                .padding(.top, isCompact ? 2 : 12)

            if isFailed {
                TalkCaptionView(
                    text: failureMessage,
                    compact: isCompact,
                    reduceMotion: reduceMotion
                )
                .padding(.top, 14)
                if failureNeedsSettings {
                    Button("Open Settings", action: onOpenSettings)
                        .font(.themeSans(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 4)
                }
            } else if !store.caption.isEmpty {
                TalkCaptionView(text: store.caption, compact: isCompact, reduceMotion: reduceMotion)
                    .padding(.top, 14)
            } else {
                Color.clear.frame(height: isCompact ? 28 : 56)
                    .padding(.top, 14)
            }

            if let clarification = store.clarification, chipsVisible {
                TalkClarificationChips(
                    options: clarification.options,
                    selected: selectedChip,
                    reduceMotion: reduceMotion,
                    onSelect: chooseClarification
                )
                .padding(.top, 12)
                .transition(.opacity.combined(with: .offset(y: 6)))
            }

            if showsHoldTip && !store.hasItems {
                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                    Text("Next time, hold the + on Home to start talking right away.")
                }
                .font(.themeSans(size: 12.5, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .transition(.opacity)
            }

            if store.phase == .paused && store.hasItems {
                TalkPausedDraftLine(date: store.draftStartedAt)
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }

            if !store.hasItems && !isFailed {
                VStack(spacing: 4) {
                    Text("Say it the way you'd tell a friend, like")
                        .font(.themeSans(size: 13.5, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                    Text("فول وخبز وبندورة وخيارة")
                        .font(.themeSans(size: 15, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .environment(\.layoutDirection, .rightToLeft)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 22)
                .transition(.opacity)
            }
        }
        .animation(layoutAnimation, value: isCompact)
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82), value: chipsVisible)
    }

    private var plate: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your plate")
                    .font(.themeSerif(size: 21, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(store.items.count) item\(store.items.count == 1 ? "" : "s")")
                    .font(.themeSans(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 6)
            .opacity(isCompact ? 1 : 0)
            .frame(height: isCompact ? nil : 0)
            .clipped()
            .animation(layoutAnimation, value: isCompact)

            VStack(spacing: 0) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { pair in
                    let item = pair.element
                    if removingIDs.contains(item.id) {
                        Color.clear.frame(height: 0)
                    } else {
                        TalkItemRow(
                            item: item,
                            isExpanded: openItemID == item.id,
                            reduceMotion: reduceMotion,
                            onEdit: { toggleEditor(for: item.id) },
                            onDelete: { remove(item.id) },
                            onInteraction: { rowHintSeen = true },
                            onAnalyze: { text in
                                // The field includes the chosen household quantity, so the
                                // analyzer estimates that amount directly rather than scaling it twice.
                                awaitingResultID = item.id
                                store.reanalyze(id: item.id, text: text, multiplier: 1)
                            },
                            onManualCalories: { calories in
                                store.setManualCalories(id: item.id, kcal: min(3000, max(0, calories)))
                            },
                            onRetryItem: { store.retry(id: item.id) }
                        )
                        .id(item.id)
                        .transition(.asymmetric(
                            insertion: .offset(y: -10).combined(with: .scale(scale: 0.97)).combined(with: .opacity),
                            removal: .opacity
                        ))
                    }
                    if pair.offset < store.items.count - 1 {
                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 1)
                            .padding(.leading, 66)
                            .padding(.trailing, 16)
                    }
                }
            }
            .background(Theme.surfaceInset)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.hairline, lineWidth: 1))
            .shadow(color: Theme.textPrimary.opacity(0.05), radius: 30, y: 10)
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white, location: 0.06),
                    .init(color: .white, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }

            if !rowHintSeen {
                Text("Tap an item to edit · swipe left to remove")
                    .font(.themeSans(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary.opacity(0.85))
                    .padding(.top, 2)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .animation(layoutAnimation, value: store.items.map(\.id))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: rowHintSeen)
    }

    private var isFailed: Bool {
        if case .failed = store.phase { return true }
        return false
    }

    /// The real reason (microphone denied vs. offline), not one generic line.
    private var failureMessage: String {
        guard case .failed(let message) = store.phase, !message.isEmpty else {
            return "I can't hear you right now. Tap the mic to try again."
        }
        return message
    }

    private var failureNeedsSettings: Bool {
        guard case .failed(let message) = store.phase else { return false }
        return message.localizedCaseInsensitiveContains("microphone")
    }

    private var orbAccessibilityLabel: String {
        switch store.phase {
        case .listening, .thinking, .speaking: "Pause listening"
        case .paused, .idle, .failed: "Start listening"
        case .saved: "Meal saved"
        }
    }

    private func tapOrb() {
        RafeFeedback.haptic(.light())
        switch store.phase {
        case .listening, .thinking, .speaking:
            session.pause()
        case .paused:
            Task { @MainActor in _ = await session.resume() }
        case .idle, .failed:
            if !store.hasItems { onRestart() }
        case .saved:
            break
        }
    }

    private func toggleEditor(for id: UUID) {
        rowHintSeen = true
        RafeFeedback.haptic(.light())
        withAnimation(layoutAnimation) {
            openItemID = openItemID == id ? nil : id
        }
    }

    private func remove(_ id: UUID) {
        guard !removingIDs.contains(id) else { return }
        rowHintSeen = true
        RafeFeedback.haptic(.rigid(0.7))
        _ = withAnimation(layoutAnimation) { removingIDs.insert(id) }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            withAnimation(layoutAnimation) {
                _ = store.removeItem(id: id.uuidString)
                removingIDs.remove(id)
                if openItemID == id { openItemID = nil }
            }
        }
    }

    private func undoRemoved() {
        withAnimation(layoutAnimation) {
            _ = store.undoRemove()
        }
        RafeFeedback.haptic(.light())
    }

    private func showClarification(after prompt: String?) {
        guard let prompt else {
            withAnimation(layoutAnimation) { chipsVisible = false }
            selectedChip = nil
            return
        }
        chipsVisible = false
        selectedChip = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard store.clarification?.prompt == prompt else { return }
            withAnimation(layoutAnimation) { chipsVisible = true }
        }
    }

    private func chooseClarification(_ option: String) {
        guard selectedChip == nil else { return }
        selectedChip = option
        RafeFeedback.haptic(.light())
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard selectedChip == option else { return }
            withAnimation(layoutAnimation) { chipsVisible = false }
            session.sendText(option)
            selectedChip = nil
        }
    }

    private func saveMeal() {
        guard !isSaving, !store.isAddingUp, !store.savableItems.isEmpty else { return }
        isSaving = true
        saveMessage = nil
        Task { @MainActor in
            let result = await store.confirm(mealType: selectedMealType)
            isSaving = false
            switch result.status {
            case .saved, .alreadySaved:
                presentSavedBloom()
            case .empty:
                saveMessage = "Nothing was ready to save yet. You can retry an item or keep talking."
            case .saveFailed:
                saveMessage = "Couldn't save this meal. Please try again."
            }
        }
    }

    private func presentSavedBloom() {
        guard !didPresentSavedBloom else { return }
        didPresentSavedBloom = true
        session.finishSaved()
        savedMealType = store.draft.mealType
        savedKcal = Int(store.draft.calories.rounded())
        savedItemCount = store.savableItems.count
        savedExcludedCount = store.excludedCount
        freeLogsAfterSave = TalkToLogGate.freeLogsLeft()
        RafeFeedback.moment(.success, .save)
        withAnimation(reduceMotion ? .linear(duration: 0.01) : .easeInOut(duration: 0.5)) { showSavedBloom = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            onClose()
        }
    }
}

private struct TalkPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct TalkPhasePill: View {
    let phase: TalkToLogDraftStore.Phase
    let isStarting: Bool
    let reduceMotion: Bool

    private var isListening: Bool { phase == .listening }

    private var title: String {
        if isStarting { return "Connecting…" }
        switch phase {
        case .idle, .failed: return "Tap to talk"
        case .listening: return "Listening"
        case .thinking: return "Thinking"
        case .speaking: return "Rafe is talking"
        case .paused: return "Paused · tap to talk"
        case .saved: return "Saved"
        }
    }

    private var dotColor: Color {
        switch phase {
        case .listening: Theme.accent
        case .thinking, .speaking: Theme.accentWarm
        case .idle, .paused, .failed, .saved: Theme.track
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !isListening || reduceMotion)) { context in
            let blink = isListening && !reduceMotion
                ? 0.25 + 0.75 * (0.5 + 0.5 * sin(context.date.timeIntervalSinceReferenceDate * (.pi / 0.7)))
                : 1.0
            HStack(spacing: 7) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                    .opacity(blink)
                Text(title)
                    .font(.themeSans(size: 12.5, weight: .medium))
                    .tracking(0.3)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Theme.surface.opacity(0.8), in: Capsule())
            .accessibilityElement(children: .combine)
        }
    }
}

private struct TalkCaptionView: View {
    let text: String
    let compact: Bool
    let reduceMotion: Bool

    @State private var displayedText = ""
    @State private var isVisible = false
    @State private var animationTask: Task<Void, Never>?

    private var isArabic: Bool { TalkTextDirection.containsArabic(text) }

    var body: some View {
        Group {
            if displayedText.isEmpty {
                Color.clear
            } else {
                TalkWordFlow(text: displayedText, reduceMotion: reduceMotion)
                    .id(displayedText)
            }
        }
        .frame(maxWidth: 320)
        .frame(minHeight: compact ? 28 : 56)
        .opacity(isVisible ? 1 : 0)
        .scaleEffect(isVisible || reduceMotion ? 1 : 0.99)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: isVisible)
        .environment(\.layoutDirection, isArabic ? .rightToLeft : .leftToRight)
        .onAppear {
            guard !text.isEmpty else { return }
            displayedText = text
            isVisible = true
        }
        .onChange(of: text) { _, newValue in
            animationTask?.cancel()
            guard !newValue.isEmpty else {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { isVisible = false }
                return
            }
            if reduceMotion {
                displayedText = newValue
                isVisible = true
            } else {
                withAnimation(.easeOut(duration: 0.35)) { isVisible = false }
                animationTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    guard !Task.isCancelled else { return }
                    displayedText = newValue
                    isVisible = true
                }
            }
        }
        .accessibilityLabel(Text(text))
    }
}

private struct TalkWordFlow: View {
    let text: String
    let reduceMotion: Bool
    @Environment(\.layoutDirection) private var layoutDirection

    private var words: [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    var body: some View {
        TalkFlowLayout(direction: layoutDirection, lineSpacing: 7, wordSpacing: 5) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                TalkCaptionWord(word: word, index: index, reduceMotion: reduceMotion)
            }
        }
        .font(.themeSans(size: reduceMotion ? 18 : 21, weight: .regular))
        .foregroundStyle(Theme.textPrimary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 320)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct TalkCaptionWord: View {
    let word: String
    let index: Int
    let reduceMotion: Bool
    @State private var visible = false

    var body: some View {
        Text(word)
            .opacity(visible || reduceMotion ? 1 : 0)
            .blur(radius: visible || reduceMotion ? 0 : 6)
            .offset(y: visible || reduceMotion ? 0 : 4)
            .task {
                if reduceMotion {
                    visible = true
                    return
                }
                try? await Task.sleep(nanoseconds: UInt64(index) * 70_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.55)) { visible = true }
            }
    }
}

private struct TalkFlowLayout: Layout {
    let direction: LayoutDirection
    let lineSpacing: CGFloat
    let wordSpacing: CGFloat

    private func layout(in width: CGFloat, subviews: Subviews) -> (positions: [CGPoint], height: CGFloat) {
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var lineWidths: [CGFloat] = [0]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let current = lines.count - 1
            let nextWidth = lineWidths[current] + (lines[current].isEmpty ? 0 : wordSpacing) + size.width
            if !lines[current].isEmpty && nextWidth > width {
                lines.append([(index, size)])
                lineWidths.append(size.width)
            } else {
                lines[current].append((index, size))
                lineWidths[current] = nextWidth
            }
        }

        var positions = Array(repeating: CGPoint.zero, count: subviews.count)
        var y: CGFloat = 0
        for lineIndex in lines.indices {
            let line = lines[lineIndex]
            let lineHeight = line.map(\.size.height).max() ?? 0
            let totalWidth = lineWidths[lineIndex]
            var x = direction == .rightToLeft ? width - totalWidth : 0
            for entry in line {
                if direction == .rightToLeft { x += entry.size.width }
                positions[entry.index] = CGPoint(x: x, y: y + (lineHeight - entry.size.height) / 2)
                if direction == .rightToLeft {
                    x -= entry.size.width + wordSpacing
                } else {
                    x += entry.size.width + wordSpacing
                }
            }
            y += lineHeight + lineSpacing
        }
        return (positions, max(0, y - lineSpacing))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = max(1, proposal.width ?? 320)
        let result = layout(in: width, subviews: subviews)
        return CGSize(width: width, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(in: bounds.width, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + result.positions[index].x, y: bounds.minY + result.positions[index].y),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }
}

private enum TalkTextDirection {
    static func containsArabic(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) || (0x0750...0x077F).contains($0.value) }
    }
}

private struct TalkClarificationChips: View {
    let options: [String]
    let selected: String?
    let reduceMotion: Bool
    var onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                Button { onSelect(option) } label: {
                    Text(option)
                        .font(.themeSans(size: 15, weight: .medium))
                        .foregroundStyle(selected == option ? Theme.onPrimary : Theme.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(selected == option ? Theme.accent : Theme.surfaceInset, in: Capsule())
                        .overlay(Capsule().stroke(selected == option ? Theme.accent : Theme.hairline, lineWidth: 1))
                        .shadow(color: selected == option ? Theme.accent.opacity(0.30) : Theme.textPrimary.opacity(0.05),
                                radius: selected == option ? 16 : 12, y: selected == option ? 6 : 4)
                }
                .buttonStyle(TalkPressStyle())
                .environment(\.layoutDirection, TalkTextDirection.containsArabic(option) ? .rightToLeft : .leftToRight)
                .disabled(selected != nil)
                .opacity(selected == nil || selected == option ? 1 : 0)
                .scaleEffect(selected == nil || selected == option ? 1 : 0.9)
                .accessibilityLabel(Text(option))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.78), value: selected)
    }
}

private struct TalkPausedDraftLine: View {
    let date: Date?

    private var time: String {
        guard let date else { return Date.now.formatted(date: .omitted, time: .shortened) }
        return date.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        HStack(spacing: 4) {
            Text("Kept your draft from")
                .foregroundStyle(Theme.textSecondary)
            Text(time)
                .fontWeight(.medium)
                .foregroundStyle(Theme.accent)
            Text("· tap the mic to keep going")
                .foregroundStyle(Theme.textSecondary)
        }
        .font(.themeSans(size: 12, weight: .regular))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}

private struct TalkPlateFooter: View {
    @ObservedObject var store: TalkToLogDraftStore
    @Binding var mealType: MealType
    let excludedCount: Int
    let isAddingUp: Bool
    let isSaving: Bool
    let saveMessage: String?
    let reduceMotion: Bool
    var onSave: () -> Void

    private var saveTitle: String {
        if isSaving { return "Adding up…" }
        if excludedCount > 0 { return "Save \(store.savableItems.count) items" }
        return "Save meal"
    }

    var body: some View {
        VStack(spacing: 10) {
            if let saveMessage {
                Text(saveMessage)
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Theme.berryAlert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if excludedCount > 0 {
                Text("\(excludedCount) item\(excludedCount == 1 ? "" : "s") left out · tap Retry to include \(excludedCount == 1 ? "it" : "them")")
                    .font(.themeSans(size: 11.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 14) {
                    totalBlock
                    Spacer(minLength: 4)
                    macroMeters
                }
                VStack(alignment: .leading, spacing: 10) {
                    totalBlock
                    macroMeters
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            HStack(spacing: 10) {
                mealTypeMenu
                Button(action: onSave) {
                    HStack(spacing: 9) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 18, weight: .regular))
                        Text(saveTitle)
                            .font(.themeSans(size: 17, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSaving ? Theme.textSecondary : Theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(isSaving ? Theme.track : Theme.primaryFill, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .shadow(color: isSaving ? .clear : Theme.accent.opacity(0.32), radius: 26, y: 12)
                }
                .buttonStyle(TalkPressStyle())
                .disabled(isSaving || store.savableItems.isEmpty)
                .accessibilityHint(Text(excludedCount > 0 ? "Saves the ready items and leaves out failed items." : "Saves this meal."))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 26)
        .padding(.bottom, 14)
        .background {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .clear, location: 0.16),
                .init(color: Theme.background.opacity(0.96), location: 0.26),
                .init(color: Theme.background, location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private var totalBlock: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("TOTAL")
                .font(.themeSans(size: 11.5, weight: .medium))
                .tracking(0.8)
                .foregroundStyle(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(store.draft.calories.rounded()))")
                    .font(.themeSerif(size: 44, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
                Text("kcal")
                    .font(.themeSans(size: 13, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.9), value: store.draft.calories)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Total, \(Int(store.draft.calories.rounded())) kilocalories"))
    }

    private var macroMeters: some View {
        HStack(spacing: 8) {
            TalkMacroMeter(title: "Protein", value: store.draft.proteinGrams, scale: 30, color: Theme.accent)
            TalkMacroMeter(title: "Carbs", value: store.draft.carbohydrateGrams, scale: 90, color: Theme.accentWarm)
            TalkMacroMeter(title: "Fat", value: store.draft.fatGrams, scale: 30, color: Theme.aquaMist)
        }
    }

    private var mealTypeMenu: some View {
        Menu {
            ForEach(MealType.allCases) { type in
                Button {
                    mealType = type
                } label: {
                    if mealType == type { Label(type.title, systemImage: "checkmark") }
                    else { Text(type.title) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: mealGlyph)
                    .font(.system(size: 16, weight: .light))
                Text(mealType.title)
                    .font(.themeSans(size: 15, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 56)
            .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Theme.hairline, lineWidth: 1))
        }
        .accessibilityLabel(Text("Meal type: \(mealType.title)"))
    }

    private var mealGlyph: String {
        switch mealType {
        case .breakfast: "sun.max"
        case .lunch: "sun.horizon"
        case .dinner: "moon"
        case .snack: "leaf"
        }
    }
}

private struct TalkMacroMeter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let value: Double
    let scale: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) {
                Text(title)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(Int(value.rounded()))g")
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.textPrimary)
            }
            .font(.themeSans(size: 11, weight: .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule()
                        .fill(color)
                        .frame(width: max(0, geometry.size.width * min(1, max(0, value / scale))))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.9), value: value)
                }
            }
            .frame(width: 52, height: 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title), \(Int(value.rounded())) grams"))
    }
}

private struct TalkItemRow: View {
    let item: TalkItem
    let isExpanded: Bool
    let reduceMotion: Bool
    var onEdit: () -> Void
    var onDelete: () -> Void
    var onInteraction: () -> Void
    var onAnalyze: (String) -> Void
    var onManualCalories: (Double) -> Void
    var onRetryItem: () -> Void

    @State private var swipeOffset: CGFloat = 0
    @State private var dragStartOffset: CGFloat = 0
    @State private var horizontalDrag = false
    @State private var editorText = ""
    @State private var multiplier = 1.0
    @State private var isEnteringCalories = false
    @State private var caloriesText = ""
    @State private var glow = false

    private var displayedFood: FoodItem? { item.food ?? item.previous }
    private var isArabic: Bool { TalkTextDirection.containsArabic(item.name) }
    private var isAnalyzing: Bool { item.state == .analyzing }
    private var isFailed: Bool { item.state == .failed }
    private var calories: Double { displayedFood?.calories ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                deletePanel
                rowContent
                    // contentShape must come BEFORE offset. After offset it kept covering
                    // the row's original frame, including the revealed red Delete area,
                    // so tapping Delete hit this row's tap (which just closed the swipe).
                    .contentShape(Rectangle())
                    .offset(x: swipeOffset)
                    // A UIKit pan that only starts on a sideways move. A SwiftUI DragGesture
                    // inside this ScrollView fights the scroll on iOS 18 (one of them loses).
                    .gesture(swipePan)
                    .onTapGesture {
                        if swipeOffset < -1 {
                            withAnimation(reduceMotion ? .linear(duration: 0.01) : .spring(response: 0.45, dampingFraction: 0.78)) { swipeOffset = 0 }
                        } else {
                            onEdit()
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityActions {
                        Button("Edit", action: onEdit)
                        Button("Delete", action: onDelete)
                    }
            }
            .frame(minHeight: 68)
            .background(Theme.surfaceInset)
            .clipped()

            if isExpanded {
                TalkItemEditor(
                    item: item,
                    text: $editorText,
                    multiplier: $multiplier,
                    isAnalyzing: isAnalyzing,
                    hasFailed: isFailed,
                    onCancel: { onEdit() },
                    onDelete: onDelete,
                    onAnalyze: onAnalyze
                )
                .transition(.move(edge: .top).combined(with: .opacity))
                .background(LinearGradient(colors: [Theme.surfaceInset, Theme.brandTint.opacity(0.4)], startPoint: .top, endPoint: .bottom))
            }
        }
        .background(glow ? Theme.brandTint : Theme.surfaceInset)
        .animation(reduceMotion ? nil : .easeOut(duration: 1.4), value: glow)
        .animation(reduceMotion ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.5), value: isExpanded)
        .onAppear {
            if isExpanded { loadEditor() }
            if case .ready = item.state { animateResolution() }
        }
        .onChange(of: isExpanded) { _, expanded in
            if expanded { loadEditor() }
            else { isEnteringCalories = false }
        }
        .onChange(of: item.state) { oldState, newState in
            // Only the glow here. Closing the editor is the parent's job (it toggled
            // twice when both did it).
            if case .ready = newState, case .analyzing = oldState { animateResolution() }
        }
        .onChange(of: calories) { _, value in
            if !caloriesText.isEmpty && !isEnteringCalories { caloriesText = String(Int(value.rounded())) }
        }
        .accessibilityHint(Text("Tap to edit. Swipe left to delete."))
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            TalkFoodGlyph(name: item.name)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.themeSans(size: 17, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .environment(\.layoutDirection, isArabic ? .rightToLeft : .leftToRight)
                    .frame(maxWidth: .infinity, alignment: isArabic ? .trailing : .leading)
                if item.state == .failed {
                    Text("Couldn't add up · tap Retry")
                        .font(.themeSans(size: 12.5, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                } else {
                    portionLine
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            kcalColumn
                .frame(minWidth: 74, alignment: .trailing)
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .frame(minHeight: 68)
        .background(glow ? Theme.brandTint : Theme.surfaceInset)
    }

    @ViewBuilder
    private var portionLine: some View {
        HStack(spacing: 6) {
            if let portion = item.portion ?? displayedFood?.portionDescription, !portion.isEmpty {
                Text(portion)
                    .font(.themeSans(size: 12.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .environment(\.layoutDirection, TalkTextDirection.containsArabic(portion) ? .rightToLeft : .leftToRight)
            }
            if isAnalyzing {
                TalkShimmer(width: 44, height: 9, reduceMotion: reduceMotion)
            } else if let grams = item.grams {
                Text("\(Int(grams.rounded())) g")
                    .font(.themeSans(size: 12.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            if case .manual = item.state {
                Text("edited")
                    .font(.themeSans(size: 10.5, weight: .medium))
                    .tracking(0.5)
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var kcalColumn: some View {
        if isFailed {
            Button(action: onRetry) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                    Text("Retry").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.themeSans(size: 13, weight: .medium))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(Theme.accent.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel(Text("Retry \(item.name)"))
        } else if isAnalyzing {
            VStack(alignment: .trailing, spacing: 8) {
                TalkShimmer(width: 58, height: 16, reduceMotion: reduceMotion)
                TalkShimmer(width: 44, height: 9, reduceMotion: reduceMotion)
            }
        } else if isExpanded {
            if isEnteringCalories {
                HStack(spacing: 4) {
                    TextField("Calories", text: $caloriesText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(.themeSerif(size: 25, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 66)
                        .accessibilityLabel(Text("Calories"))
                    Button("Set") { setManualCalories() }
                        .font(.themeSans(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Theme.accent, in: Capsule())
                        .buttonStyle(.rafePress)
                }
            } else {
                Button { isEnteringCalories = true } label: {
                    Text("\(Int(calories.rounded()))")
                        .font(.themeSerif(size: 25, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(Theme.accent.opacity(0.6))
                                .frame(height: 1)
                                .offset(y: 2)
                                .mask {
                                    HStack(spacing: 2) {
                                        ForEach(0..<12, id: \.self) { _ in Capsule().frame(width: 2, height: 1) }
                                    }
                                }
                        }
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel(Text("Edit calories, \(Int(calories.rounded()))"))
            }
        } else {
            VStack(alignment: .trailing, spacing: 0) {
                TalkKcalCounter(value: calories, reduceMotion: reduceMotion)
                    .font(.themeSerif(size: 25, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("kcal")
                    .font(.themeSans(size: 11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var deletePanel: some View {
        Button(action: onDelete) {
            VStack(spacing: 3) {
                Image(systemName: "trash")
                    .font(.system(size: 17, weight: .light))
                Text("Delete")
                    .font(.themeSans(size: 14, weight: .medium))
            }
            .foregroundStyle(Theme.onPrimary)
            .frame(width: max(96, -swipeOffset), height: 68)
            .background(Theme.berryAlert)
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(Text("Delete \(item.name)"))
    }

    private var swipePan: TalkHorizontalPan {
        TalkHorizontalPan(
            onChanged: { dx in
                if !horizontalDrag {
                    horizontalDrag = true
                    dragStartOffset = swipeOffset
                    onInteraction()
                }
                swipeOffset = min(0, max(-240, dragStartOffset + dx))
            },
            onEnded: { dx, velocity in
                guard horizontalDrag else { return }
                horizontalDrag = false
                let predicted = dragStartOffset + dx + velocity * 0.25
                if swipeOffset < -150 || predicted < -320 {
                    // Full swipe deletes, like Mail. No snap-back: the row collapses away.
                    onDelete()
                } else if swipeOffset < -48 {
                    settle(-96)
                    RafeFeedback.haptic(.light())
                } else {
                    settle(0)
                }
            },
            onCancelled: {
                // Cancelled (e.g. the scroll took over): settle, never stay half open.
                horizontalDrag = false
                settle(swipeOffset < -48 ? -96 : 0)
            }
        )
    }

    private func settle(_ offset: CGFloat) {
        withAnimation(reduceMotion ? .linear(duration: 0.01) : .spring(response: 0.45, dampingFraction: 0.78)) {
            swipeOffset = offset
        }
    }

    private func loadEditor() {
        let portion = item.portion ?? displayedFood?.portionDescription ?? ""
        editorText = portion.isEmpty ? item.name : "\(item.name)، \(portion)"
        multiplier = item.multiplier == 1 ? TalkPortionMultiplier.infer(portion) : item.multiplier
        caloriesText = String(Int(calories.rounded()))
        isEnteringCalories = false
    }

    private func onRetry() {
        RafeFeedback.haptic(.light())
        onRetryItem()
    }

    private func setManualCalories() {
        guard let value = TalkPortionMultiplier.number(from: caloriesText) else { return }
        onManualCalories(min(3000, max(0, value)))
        isEnteringCalories = false
        caloriesText = String(Int(min(3000, max(0, value)).rounded()))
        RafeFeedback.haptic(.light())
    }

    private func animateResolution() {
        guard !reduceMotion else {
            glow = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { glow = false }
            return
        }
        glow = true
        RafeFeedback.haptic(.soft(0.5))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { glow = false }
    }
}

private struct TalkItemEditor: View {
    let item: TalkItem
    @Binding var text: String
    @Binding var multiplier: Double
    let isAnalyzing: Bool
    let hasFailed: Bool
    var onCancel: () -> Void
    var onDelete: () -> Void
    var onAnalyze: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var fieldFocused: Bool
    @State private var sparkle = false
    @Namespace private var thumbNamespace

    private let choices: [(Double, String)] = [(0.5, "½"), (1, "1"), (2, "2"), (3, "3")]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "pencil")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Theme.textSecondary)
                TextField("Food and portion", text: $text)
                    .font(.themeSans(size: 17, weight: .regular))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(TalkTextDirection.containsArabic(text) ? .trailing : .leading)
                    .environment(\.layoutDirection, TalkTextDirection.containsArabic(text) ? .rightToLeft : .leftToRight)
                    .focused($fieldFocused)
                    .submitLabel(.done)
                    // Keyboard Done re-analyzes, the same as the button.
                    .onSubmit { analyze() }
                    .accessibilityLabel(Text("Food and portion"))
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(fieldFocused ? Theme.accent : Theme.hairline, lineWidth: fieldFocused ? 1.5 : 1))

            HStack(spacing: 12) {
                Text("Portion")
                    .font(.themeSans(size: 12.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    ForEach(choices, id: \.0) { choice in
                        Button {
                            multiplier = choice.0
                            text = TalkPortionMultiplier.rewrite(text, multiplier: choice.0)
                            RafeFeedback.haptic(.selection)
                        } label: {
                            Text(choice.1)
                                .font(.themeSans(size: 14, weight: multiplier == choice.0 ? .semibold : .regular))
                                .foregroundStyle(multiplier == choice.0 ? Theme.textPrimary : Theme.textSecondary)
                                .frame(width: 46, height: 30)
                                .background {
                                    if multiplier == choice.0 {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(Theme.surfaceInset)
                                            .shadow(color: Theme.textPrimary.opacity(0.12), radius: 6, y: 2)
                                            .matchedGeometryEffect(id: "talk-serving-thumb", in: thumbNamespace)
                                    }
                                }
                        }
                        .buttonStyle(.rafePress)
                    }
                }
                .padding(3)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .environment(\.layoutDirection, .leftToRight)
            }

            HStack(spacing: 7) {
                Image(systemName: "mic")
                    .font(.system(size: 14, weight: .light))
                    .foregroundStyle(Theme.accent)
                Text("Or just say it: «خليهم \(TalkPortionMultiplier.arabicQuantity(for: multiplier))»")
                    .font(.themeSans(size: 12.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .environment(\.layoutDirection, .leftToRight)

            if hasFailed {
                Text("Couldn't reach Rafe. Try again.")
                    .font(.themeSans(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 19, weight: .light))
                        .foregroundStyle(Theme.berryAlert)
                        .frame(width: 44, height: 44)
                        .background(Theme.berryAlert.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(TalkPressStyle())
                .accessibilityLabel(Text("Delete \(item.name)"))

                Spacer(minLength: 0)
                Button("Cancel", action: onCancel)
                    .font(.themeSans(size: 14.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .buttonStyle(.rafePress)

                Button(action: analyze) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16, weight: .medium))
                            .scaleEffect(isAnalyzing && sparkle ? 0.6 : 1)
                            .opacity(isAnalyzing && sparkle ? 0.5 : 1)
                        Text(isAnalyzing ? "Analyzing…" : "Re-analyze")
                            .font(.themeSans(size: 15, weight: .medium))
                    }
                    .foregroundStyle(Theme.onPrimary)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .shadow(color: Theme.accent.opacity(0.28), radius: 18, y: 8)
                }
                .buttonStyle(TalkPressStyle())
                .disabled(isAnalyzing || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(isAnalyzing ? 0.85 : 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 0)
        .onChange(of: isAnalyzing) { _, analyzing in
            guard analyzing, !reduceMotion else {
                // Stop the repeatForever pulse; otherwise it keeps redrawing after the result.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { sparkle = false }
                return
            }
            sparkle = false
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { sparkle = true }
        }
    }

    private func analyze() {
        fieldFocused = false
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        onAnalyze(cleaned)
    }
}

private enum TalkPortionMultiplier {
    static func split(_ value: String) -> (name: String, portion: String) {
        let parts = value.split(maxSplits: 1, omittingEmptySubsequences: false) { $0 == "," || $0 == "،" }
        let name = parts.first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? value
        let portion = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return (name, portion)
    }

    static func rewrite(_ value: String, multiplier: Double) -> String {
        let parts = split(value)
        let portion = parts.portion
        guard multiplier != 1 else { return portion.isEmpty ? parts.name : "\(parts.name)، \(portion)" }
        let quantity: String
        if portion.contains("رغيف") {
            quantity = multiplier == 0.5 ? "نصف رغيف" : (multiplier == 2 ? "رغيفين" : "ثلاثة أرغفة")
        } else if portion.contains("حبة") {
            quantity = multiplier == 0.5 ? "نصف حبة" : (multiplier == 2 ? "حبتين" : "ثلاث حبات")
        } else if portion.contains("صحن") {
            quantity = multiplier == 0.5 ? "نصف صحن" : (multiplier == 2 ? "صحنين" : "ثلاثة صحون")
        } else if portion.contains("كوب") {
            quantity = multiplier == 0.5 ? "نصف كوب" : (multiplier == 2 ? "كوبين" : "ثلاثة أكواب")
        } else if portion.contains("ملعقة") {
            quantity = multiplier == 0.5 ? "نصف ملعقة" : (multiplier == 2 ? "ملعقتين" : "ثلاث ملاعق")
        } else if portion.isEmpty {
            quantity = multiplier == 0.5 ? "نصف حصة" : "\(Int(multiplier)) × حصة"
        } else {
            quantity = multiplier == 0.5 ? "نصف \(portion)" : "\(Int(multiplier)) × \(portion)"
        }
        return "\(parts.name)، \(quantity)"
    }

    static func infer(_ portion: String) -> Double {
        if portion.contains("نصف") || portion.contains("½") { return 0.5 }
        if ["رغيفين", "حبتين", "صحنين", "كوبين", "ملعقتين"].contains(where: portion.contains) { return 2 }
        if ["ثلاث", "ثلاثة", "أرغفة", "حبات", "صحون", "أكواب", "ملاعق"].contains(where: portion.contains) { return 3 }
        let leading = portion.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
        if let number = Double(leading), (0.5...3).contains(number) { return number }
        return 1
    }

    static func arabicQuantity(for multiplier: Double) -> String {
        switch multiplier {
        case 0.5: "نصف حصة"
        case 2: "رغيفين"
        case 3: "ثلاثة"
        default: "الكمية"
        }
    }

    static func number(from text: String) -> Double? {
        let digits: [Character: Character] = ["٠":"0", "١":"1", "٢":"2", "٣":"3", "٤":"4", "٥":"5", "٦":"6", "٧":"7", "٨":"8", "٩":"9", "۰":"0", "۱":"1", "۲":"2", "۳":"3", "۴":"4", "۵":"5", "۶":"6", "۷":"7", "۸":"8", "۹":"9"]
        let normalized = String(text.map { digits[$0] ?? ($0 == "," ? "." : $0) })
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }
}

private struct TalkShimmer: View {
    let width: CGFloat
    let height: CGFloat
    let reduceMotion: Bool
    @State private var sweep = false

    var body: some View {
        Capsule()
            .fill(Theme.surface.opacity(reduceMotion ? 0.6 : 1))
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        LinearGradient(colors: [Theme.surface, Theme.surfaceInset, Theme.surface], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geometry.size.width * 1.5)
                            .offset(x: sweep ? -geometry.size.width * 0.6 : geometry.size.width * 0.6)
                            .mask(Capsule())
                    }
                }
            }
            .frame(width: width, height: height)
            .clipped()
            .task {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { sweep = true }
            }
            .accessibilityHidden(true)
    }
}

/// Rolls digits with .numericText. The old TimelineView version could keep ticking
/// at 30 fps per row forever, because its `paused` flag was only re-read on redraw.
private struct TalkKcalCounter: View {
    let value: Double
    let reduceMotion: Bool
    @State private var shown = 0.0

    var body: some View {
        Text("\(Int(shown.rounded()))")
            .monospacedDigit()
            .contentTransition(.numericText(value: shown))
            .accessibilityLabel(Text("\(Int(value.rounded())) kilocalories"))
            .onAppear { show(value) }
            .onChange(of: value) { _, newValue in show(newValue) }
    }

    private func show(_ newValue: Double) {
        if reduceMotion {
            shown = newValue
        } else {
            withAnimation(.easeOut(duration: 0.75)) { shown = newValue }
        }
    }
}

private struct TalkUndoToast: View {
    let name: String
    var onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("Removed")
                .foregroundStyle(Theme.onPrimary)
            Text(name)
                .foregroundStyle(Theme.onPrimary)
                .environment(\.layoutDirection, TalkTextDirection.containsArabic(name) ? .rightToLeft : .leftToRight)
            Button(action: onUndo) {
                Text("Undo").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Theme.petal)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Theme.onPrimary.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel(Text("Undo removing \(name)"))
        }
        .font(.themeSans(size: 14, weight: .medium))
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(height: 46)
        .background(Theme.textPrimary.opacity(0.96), in: Capsule())
        .shadow(color: Theme.textPrimary.opacity(0.18), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Undo"), onUndo)
    }
}

private struct TalkSavedBloom: View {
    let mealType: MealType
    let calories: Int
    let itemCount: Int
    let excludedCount: Int
    let freeLogsLeft: Int?
    let reduceMotion: Bool

    @State private var petalsVisible = false
    @State private var centerVisible = false
    @State private var checkVisible = false
    @State private var textVisible = false

    var body: some View {
        ZStack {
            Theme.background.opacity(0.97)
                .ignoresSafeArea()
                .background(.ultraThinMaterial)
            VStack(spacing: 24) {
                bloom
                    .frame(width: 220, height: 220)
                VStack(spacing: 7) {
                    Text("\(mealType.title) is in.")
                        .font(.themeSerif(size: 34, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(summary)
                        .font(.themeSans(size: 15, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .offset(y: textVisible ? 0 : 8)
                .opacity(textVisible ? 1 : 0)
                .animation(reduceMotion ? .easeIn(duration: 0.5) : .easeOut(duration: 0.6).delay(1), value: textVisible)
            }
            .padding(.horizontal, 28)
        }
        .onAppear(perform: beginBloom)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(mealType.title) is in. \(summary)"))
    }

    private var summary: String {
        var parts = ["\(calories) kcal", "\(itemCount) item\(itemCount == 1 ? "" : "s")"]
        if let freeLogsLeft { parts.append("\(freeLogsLeft) of 3 free logs left") }
        if excludedCount > 0 { parts.append("\(excludedCount) left out") }
        return parts.joined(separator: " · ")
    }

    private var bloom: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { index in
                TalkBloomPetal()
                    .fill(LinearGradient(colors: [Theme.petal, Theme.petal.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 46, height: 78)
                    .scaleEffect(reduceMotion || petalsVisible ? 1 : 0.2)
                    .opacity(reduceMotion || petalsVisible ? 0.85 : 0)
                    .rotationEffect(.degrees(Double(index) * 45))
                    .offset(y: -39)
                    .animation(reduceMotion ? .easeIn(duration: 0.5) : .spring(response: 1, dampingFraction: 0.6).delay(Double(index) * 0.04), value: petalsVisible)
            }

            if !reduceMotion {
                ForEach(0..<14, id: \.self) { index in
                    let angle = Double(index) * (2 * .pi / 14)
                    let radius = CGFloat(110 + (index * 37 % 80))
                    Circle()
                        .fill(sparkColor(index))
                        .frame(width: 7, height: 7)
                        .offset(
                            x: centerVisible ? cos(angle) * radius : 0,
                            y: centerVisible ? -sin(angle) * radius - 40 : 0
                        )
                        .opacity(centerVisible ? 0 : 0.9)
                        .animation(.easeOut(duration: 1.8).delay(0.3 + Double(index % 7) * 0.06), value: centerVisible)
                }
            }

            Circle()
                .fill(Theme.surfaceInset)
                .frame(width: 76, height: 76)
                .shadow(color: Theme.accent.opacity(0.30), radius: 26, y: 10)
                .scaleEffect(centerVisible || reduceMotion ? 1 : 0)
                .animation(reduceMotion ? .easeIn(duration: 0.5) : .spring(response: 0.45, dampingFraction: 0.68).delay(0.45), value: centerVisible)
            TalkBloomCheckmark()
                .trim(from: 0, to: checkVisible || reduceMotion ? 1 : 0)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: 36, height: 36)
                .animation(reduceMotion ? .easeIn(duration: 0.4) : .easeOut(duration: 0.5).delay(0.8), value: checkVisible)
        }
        .frame(width: 220, height: 220)
    }

    private func sparkColor(_ index: Int) -> Color {
        switch index % 4 {
        case 0: Theme.petal
        case 1: Theme.butter
        case 2: Theme.accentWarm
        default: Theme.periwinkle
        }
    }

    private func beginBloom() {
        if reduceMotion {
            petalsVisible = true
            centerVisible = true
            checkVisible = true
            textVisible = true
            return
        }
        petalsVisible = true
        centerVisible = true
        checkVisible = true
        textVisible = true
    }
}

private struct TalkBloomPetal: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.midY * 0.9),
                      control1: CGPoint(x: rect.minX + rect.width * 0.04, y: rect.maxY * 0.68),
                      control2: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.22))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                      control1: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.04),
                      control2: CGPoint(x: rect.midX - rect.width * 0.12, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY * 0.9),
                      control1: CGPoint(x: rect.midX + rect.width * 0.12, y: rect.minY),
                      control2: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.22))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                      control1: CGPoint(x: rect.maxX - rect.width * 0.04, y: rect.maxY * 0.68),
                      control2: CGPoint(x: rect.midX + rect.width * 0.16, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct TalkBloomCheckmark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.18, y: rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.width * 0.42, y: rect.height * 0.75))
        path.addLine(to: CGPoint(x: rect.width * 0.84, y: rect.height * 0.28))
        return path
    }
}

private struct TalkToLogOrb: View {
    let phase: TalkToLogDraftStore.Phase
    let inputLevel: Double
    let outputLevel: Double
    let isStarting: Bool
    let compact: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fromLevel = 0.0
    @State private var levelTarget = 0.0
    @State private var levelStart = Date()

    private var isListening: Bool { phase == .listening }
    private var isSpeaking: Bool { phase == .speaking }
    private var isThinking: Bool { phase == .thinking }
    private var isStill: Bool {
        switch phase {
        case .idle, .paused, .failed, .saved: return true
        case .listening, .thinking, .speaking: return false
        }
    }
    private var targetLevel: Double {
        if isListening { return inputLevel }
        if isSpeaking { return outputLevel }
        if isThinking { return 0.08 }
        return 0
    }
    private var symbol: String {
        if isStarting { return "mic" }
        switch phase {
        case .speaking: return "waveform"
        case .failed: return "arrow.clockwise"
        case .saved: return "checkmark"
        default: return "mic"
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isStill || reduceMotion)) { context in
            let level = smoothedLevel(at: context.date)
            ZStack {
                halo(level: level)
                if isListening {
                    if reduceMotion {
                        Circle()
                            .stroke(Theme.accent.opacity(0.45), lineWidth: 1)
                            .frame(width: 112, height: 112)
                            .scaleEffect(1.35)
                            .opacity(0.4)
                    } else {
                        ForEach(0..<3, id: \.self) { index in
                            TalkRippleRing(index: index, time: context.date.timeIntervalSinceReferenceDate)
                        }
                    }
                }
                if (isListening || isSpeaking) && !reduceMotion {
                    TalkVoiceRing(level: level, time: context.date.timeIntervalSinceReferenceDate, speaking: isSpeaking)
                }
                if isThinking {
                    TalkThinkingRing(time: context.date.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion)
                        .transition(.opacity)
                }
                core
            }
            .frame(width: 240, height: 240)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.5), value: phase)
        }
        .onAppear {
            fromLevel = 0
            levelTarget = targetLevel
            levelStart = .now
        }
        .onChange(of: targetLevel) { _, newValue in
            fromLevel = smoothedLevel(at: .now)
            levelTarget = newValue
            levelStart = .now
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(isListening || isThinking || isSpeaking ? "Listening microphone" : "Microphone"))
    }

    private var core: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Theme.surfaceInset, Theme.surface, Theme.brandTint], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle()
                .stroke(Theme.hairline, lineWidth: 1)
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.68), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: 74, height: 34)
                .blur(radius: 4)
                .offset(y: -32)
                .clipShape(Circle())
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(isStill ? Theme.textSecondary.opacity(0.55) : Theme.accent)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: 108, height: 108)
        .shadow(color: isStill ? .clear : Theme.accent.opacity(0.20), radius: 34, y: 14)
        .shadow(color: Theme.textPrimary.opacity(isStill ? 0.07 : 0.06), radius: isStill ? 20 : 8, y: isStill ? 8 : 3)
    }

    @ViewBuilder
    private func halo(level: Double) -> some View {
        let scale = isStill ? 0.8 : 0.85 + level * 0.35
        let opacity = isStill ? 0.18 : 0.35 + level * 0.65
        Circle()
            .fill(RadialGradient(colors: [Theme.petal.opacity(0.55), Theme.petal.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 92))
            .frame(width: 210, height: 210)
            .scaleEffect(scale)
            .opacity(opacity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: level)
    }

    private func smoothedLevel(at date: Date) -> Double {
        let frames = max(0, date.timeIntervalSince(levelStart) * 60)
        if levelTarget > fromLevel {
            return levelTarget + (fromLevel - levelTarget) * pow(0.65, frames)
        }
        return levelTarget + (fromLevel - levelTarget) * pow(0.92, frames)
    }
}

private struct TalkRippleRing: View {
    let index: Int
    let time: TimeInterval

    private var progress: Double {
        let duration = 3.3
        let shifted = (time - Double(index) * 1.1).truncatingRemainder(dividingBy: duration)
        return (shifted + duration).truncatingRemainder(dividingBy: duration) / duration
    }

    var body: some View {
        Circle()
            .stroke(Theme.accent.opacity(0.45), lineWidth: 1)
            .frame(width: 112, height: 112)
            .scaleEffect(1 + progress * 1.1)
            .opacity(progress < 0.7 ? 0.55 - progress * (0.43 / 0.7) : 0.12 * (1 - (progress - 0.7) / 0.3))
    }
}

private struct TalkVoiceRing: View {
    let level: Double
    let time: TimeInterval
    let speaking: Bool

    var body: some View {
        Canvas { context, size in
            let color = speaking ? Theme.accentWarm : Theme.accent
            for layer in 0..<2 {
                var path = Path()
                for degree in stride(from: 0, through: 360, by: 2) {
                    let angle = Double(degree) * .pi / 180
                    let wave = 0.5 * sin(3 * angle + 1.7 * time + Double(layer))
                        + 0.3 * sin(5 * angle - 2.3 * time + 2 * Double(layer))
                        + 0.2 * sin(2 * angle + 0.9 * time)
                    let amplitude = 2.7 + level * 12.7
                    let radius = 60 + Double(layer) * 5.3 + wave * amplitude * (layer == 1 ? 0.7 : 1)
                    let point = CGPoint(x: size.width / 2 + cos(angle) * radius, y: size.height / 2 + sin(angle) * radius)
                    if degree == 0 { path.move(to: point) }
                    else { path.addLine(to: point) }
                }
                path.closeSubpath()
                if layer == 0 {
                    context.fill(path, with: .color(Theme.petal.opacity(0.06 + level * 0.1)))
                    context.stroke(path, with: .color(color.opacity(0.32 + level * 0.35)), lineWidth: 1)
                } else {
                    context.stroke(path, with: .color(color.opacity(0.18 + level * 0.2)), lineWidth: 0.7)
                }
            }
        }
        .frame(width: 240, height: 240)
        .transition(.opacity)
    }
}

private struct TalkThinkingRing: View {
    let time: TimeInterval
    let reduceMotion: Bool

    private var gradient: AngularGradient {
        AngularGradient(stops: [
            .init(color: Theme.accent.opacity(0), location: 0),
            .init(color: Theme.accent.opacity(0.55), location: 0.17),
            .init(color: Theme.petal.opacity(0), location: 0.39),
            .init(color: Theme.accentWarm.opacity(0.4), location: 0.61),
            .init(color: Theme.accent.opacity(0), location: 0.83),
            .init(color: Theme.accent.opacity(0), location: 1)
        ], center: .center, startAngle: .degrees(0), endAngle: .degrees(360))
    }

    var body: some View {
        Circle()
            .stroke(gradient, style: StrokeStyle(lineWidth: 7, lineCap: .round))
            .frame(width: 150, height: 150)
            .rotationEffect(.degrees(reduceMotion ? 0 : time.truncatingRemainder(dividingBy: 4.5) / 4.5 * 360))
            .mask(Circle().stroke(lineWidth: 7).frame(width: 150, height: 150))
            .transition(.opacity)
    }
}

private struct TalkFoodRowSpacer: View {
    var body: some View { Color.clear.frame(width: 0, height: 0) }
}

/// Horizontal-only pan for the swipe-to-delete row. It refuses to begin on a vertical
/// move, so the plate's ScrollView keeps scrolling and the swipe always wins sideways.
private struct TalkHorizontalPan: UIGestureRecognizerRepresentable {
    var onChanged: (CGFloat) -> Void
    var onEnded: (_ translation: CGFloat, _ velocity: CGFloat) -> Void
    var onCancelled: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .began, .changed:
            onChanged(translation)
        case .ended:
            onEnded(translation, recognizer.velocity(in: recognizer.view).x)
        case .cancelled, .failed:
            onCancelled()
        default:
            break
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.2
        }
    }
}
