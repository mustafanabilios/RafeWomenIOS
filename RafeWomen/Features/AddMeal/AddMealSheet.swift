//
//  AddMealSheet.swift
//  RafeWomen
//
//  The Add Meal action, redesigned as a single composer: type a meal
//  naturally, pick the slot, tap quick suggestions or recents, then
//  analyze. Camera, barcode scanning, photo scan and saved meals ride
//  the same NavigationStack routes and permission gating as before, and
//  every input still lands on the shared review screen before anything
//  is saved. Every draft is stamped with the entry date Home passed in,
//  so a meal opened from a past day is logged for that day.
//

import SwiftUI
import SwiftData
import Combine

struct AddMealSheet: View {

    private enum Route: Hashable {
        case camera
        case savedMeals
        case manualEntry
        case barcodeScanner
        case review(MealDraft)
    }

    /// The slot Home suggests (the current-time meal). When nil, the
    /// app's existing default-by-time logic applies.
    var initialMealType: MealType?
    /// The day this entry belongs to. nil means "now" (today).
    var entryDate: Date?
    var onTalk: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var data: RafeOnboardingData
    @ObservedObject private var gk = Gatekeeper.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var path: [Route] = []
    @State private var deniedPermission: DeniedPermission?
    @State private var showAIConsent = false
    @State private var tasteHint = false
    /// The composer focuses itself once per presentation.
    @State private var didAutoFocus = false

    @State private var query = ""
    @State private var debounced = ""
    @State private var showRoots = false
    @State private var offline: MealMemory? = nil
    @State private var pendingBarcodeCode: String?
    @State private var selectedMealType: MealType = MealDraft.guessedMealType()
    @State private var isRecentsOpen = false
    @State private var isAnalyzing = false
    @State private var errorText: String?
    @State private var showWeeklyWhisper = false
    @State private var chipPulse = 0
    /// When the current analysis started — drives the fill-up button.
    @State private var analysisStartedAt: Date?
    @State private var wordsToFoodText: String?
    @State private var analysisHandoffDraft: MealDraft?
    @State private var analysisTask: Task<Void, Never>?
    @State private var isComposerVisible = false
    /// Forces a re-render on the light busy-hour poll so the waiting
    /// notice appears and disappears with the analyzer's real signals.
    @State private var busyPoll = 0
    @State private var analysisMessageIndex = 0
    @State private var sproutPulse = false
    private let busyPollTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()
    private let analysisProgressTimer = Timer.publish(every: 0.9, on: .main, in: .common).autoconnect()

    @FocusState private var isInputFocused: Bool

    /// The meal history, read once per opening on a background context
    /// (suggestions, recents and saved meals), so typing never walks the
    /// whole journal. Nothing here writes back.
    @State private var history = AddMealHistorySnapshot()
    /// Until her first meal is logged, nothing here talks about limits.
    @State private var hasLoggedMeal = false
    @ObservedObject private var rootIndex = RootIndex.shared
    /// The layout under test for this opening (A: control, B: test), and
    /// whether she is counted in the experiment.
    @State private var experiment = AddMealLayout.resolve()
    private var layout: AddMealLayout { experiment.layout }

    // Layout B: the conversation. Her message, Rafe's answer card, and the
    // petal the logged meal opens.
    @State private var chatMessage: String?
    @State private var chatMessageIcon: String?
    @State private var chatResult: MealDraft?
    @State private var chatBloom: Int?
    @State private var petalsToday = 0
    @State private var stageNote: String?

    private let analysisService: AIService = AIServiceFactory.makeDefault()

    init(initialMealType: MealType? = nil, entryDate: Date? = nil, onTalk: @escaping () -> Void = {}) {
        self.initialMealType = initialMealType
        self.entryDate = entryDate
        self.onTalk = onTalk
    }

    // MARK: - Derived state (pure model, no side effects)

    private var suggestions: [String] {
        history.suggestions[selectedMealType] ?? []
    }

    private var recents: [AddMealPresentationModel.HistoryEntry] {
        history.recents[selectedMealType] ?? []
    }

    private var pantryMatches: [(id: UUID, name: String, sub: String)] {
        let key = RootNorm.key(debounced)
        guard key.count >= 2 else { return [] }
        return history.pantry
            .filter { $0.key.contains(key) }
            .prefix(2)
            .map { (id: $0.id, name: $0.name, sub: $0.sub) }
    }

    /// Her remembered plates and saved meals that match what she types.
    private var rootResultsPanel: RootResultsPanel {
        RootResultsPanel(
                    roots: rootIndex.search(debounced),
                    pantry: pantryMatches,
                    onRoot: { memory in
                        AddMealSession.tapped("memory")
                        RafeFeedback.haptic(.rigid(0.3))
                        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .rafeFade) {
                            showRoots = false
                        }
                        offline = memory
                    },
                    onPantry: { id in
                        AddMealSession.tapped("saved_match")
                        var descriptor = FetchDescriptor<Meal>(
                            predicate: #Predicate<Meal> { $0.id == id && $0.isPantryTemplate == true }
                        )
                        descriptor.fetchLimit = 1
                        guard let meal = try? modelContext.fetch(descriptor).first else { return }
                        showRoots = false
                        pushReview(MealDraft(from: meal))
                    },
                    onForget: { rootIndex.forget($0) }
                )

    }

    private var canAnalyze: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// One cheap count, so the first frame already knows.
    private func refreshHasLoggedMeal() {
        var descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { $0.isPantryTemplate == false })
        descriptor.fetchLimit = 1
        hasLoggedMeal = ((try? modelContext.fetchCount(descriptor)) ?? 0) > 0
    }

    private func reloadHistory() async {
        let loaded = await AddMealHistorySnapshot.load(container: modelContext.container)
        history = loaded
    }

    private let analysisProgressMessages = [
        "reading your words…",
        "recalling similar plates…",
        "weighing portions…"
    ]

    private var analysisProgressLine: some View {
        HStack(spacing: 10) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .scaleEffect(reduceMotion ? 1 : (sproutPulse ? 1.08 : 0.94))
                .rotationEffect(.degrees(reduceMotion ? 0 : (sproutPulse ? -5 : 5)))
            Text(analysisProgressMessages[analysisMessageIndex])
                .font(.themeSerif(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .id(analysisMessageIndex)
                .transition(.opacity)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: analysisMessageIndex)
        .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: sproutPulse)
        .accessibilityElement(children: .combine)
    }

    /// Honest busy-hour status while waiting: derived only from the
    /// analyzer's own recent-overload signals, never invented. A light
    /// poll keeps it in sync with conditions during a long analysis.
    private var busyNoticeText: String? {
        guard isAnalyzing, analysisService.isBusyHour else { return nil }
        return "The analyzer is busy right now — racing every model with extra patience for the fastest answer."
    }

    /// Every input method funnels through here so no path can forget the
    /// entry date: the draft is stamped before it reaches review.
    private func pushReview(_ draft: MealDraft) {
        var stamped = draft
        stamped.entryDate = entryDate
        path.append(.review(stamped))
    }

    private func rebuildRootIndex() {
        rootIndex.refresh(container: modelContext.container)
    }

    // MARK: - Body

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if layout == .test {
                    chatLayout
                } else {
                    RafeSheetScaffold {
                        headerRow
                    } card: {
                        inputCardSlot
                    } actions: {
                        analyzeRowSlot
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .camera:
                    CameraCaptureView(service: analysisService) { draft in
                        receiveCapturedDraft(draft, message: "A photo of my plate", icon: "camera")
                    } onDescribe: {
                        // "Describe it instead": back to the composer,
                        // same as the barcode screen's escape hatch.
                        path.removeLast()
                    }
                case .savedMeals:
                    SavedMealsView { draft in
                        pushReview(draft)
                    }
                case .manualEntry:
                    ManualEntryView(mealType: $selectedMealType) { draft in
                        path.append(.review(draft))
                    }
                case .barcodeScanner:
                    ScannerScreen(
                        onDismiss: {
                            if path.isEmpty {
                                dismiss()
                            } else {
                                path.removeLast()
                            }
                        },
                        onAdd: { food in
                            let meal = Meal(
                                createdAt: entryDate ?? .now,
                                mealType: selectedMealType,
                                title: food.name,
                                calories: food.kcal,
                                proteinGrams: food.protein,
                                carbohydrateGrams: food.carbs,
                                fatGrams: food.fat,
                                source: .barcode,
                                notes: food.amountText
                            )
                            do { try MealReviewView.log(meal, in: modelContext); RafeFeedback.moment(.light(0.8), .save) } catch { }
                            path.removeAll()
                        },
                        onDescribe: { code in
                            // Her words alone are read. The code stays
                            // beside them, so the pack is known next time.
                            pendingBarcodeCode = code.isEmpty ? nil : code
                            query = ""
                            isInputFocused = true
                        },
                        onReview: { draft in
                            var reviewed = draft
                            reviewed.mealType = selectedMealType
                            pushReview(reviewed)
                        },
                        mealType: selectedMealType
                    )
                case .review(let draft):
                    MealReviewView(initialDraft: draft) {
                        dismiss()
                    }
                }
            }
            .onReceive(busyPollTimer) { _ in
                if isAnalyzing { busyPoll += 1 }
            }
            .onReceive(analysisProgressTimer) { _ in
                guard isAnalyzing, wordsToFoodText == nil else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
                    analysisMessageIndex = (analysisMessageIndex + 1) % analysisProgressMessages.count
                    sproutPulse.toggle()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .rafeWeeklyAnalysisLimitReached)) { _ in
                analysisTask?.cancel()
                analysisTask = nil
                withAnimation(.smooth(duration: 0.25)) {
                    showWeeklyWhisper = true
                    errorText = nil
                    path.removeAll()
                }
                isAnalyzing = false
                analysisStartedAt = nil
                analysisHandoffDraft = nil
                wordsToFoodText = nil
            }
            .onAppear {
                RafePerf.event("AddMeal.open")
                isComposerVisible = true
                let opensCamera = data.addOpenCameraRequested
                analysisService.prepareForAnalysis()
                refreshHasLoggedMeal()
                if layout == .test { refreshChatContext() }
                rebuildRootIndex()
                if let presetType = data.addPresetType {
                    selectedMealType = presetType
                    data.addPresetType = nil
                } else if let initialMealType {
                    selectedMealType = initialMealType
                }
                if hasLoggedMeal,
                   !UserDefaults.standard.bool(forKey: "rafe.taste.hintShown"),
                   case .tasteLeft = gk.state(.camera) {
                    tasteHint = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        withAnimation(.rafeFade) { tasteHint = false }
                        UserDefaults.standard.set(true, forKey: "rafe.taste.hintShown")
                    }
                }
                openCameraIfRequested()
                #if DEBUG
                if RafeRehearsal.isOn {
                    // The keyboard only where it is what is being looked at.
                    didAutoFocus = RafeRehearsal.screen != .typing
                    if path.isEmpty {
                        switch RafeRehearsal.screen {
                        case .review, .adjust, .saving: pushReview(RafeRehearsal.draft)
                        case .rough: pushReview(RafeRehearsal.roughDraft)
                        case .photo: path.append(.camera)
                        case .scanned, .unknownCode, .labelAim, .labelRead: path.append(.barcodeScanner)
                        case .packWords: pendingBarcodeCode = RafeRehearsal.drink.gtin
                        default: break
                        }
                    }
                }
                #endif
                if !opensCamera { focusComposerOnce() }
            }
            .onDisappear {
                isComposerVisible = false
                analysisTask?.cancel()
                analysisTask = nil
                isAnalyzing = false
                analysisStartedAt = nil
                analysisHandoffDraft = nil
                wordsToFoodText = nil
            }
            .onChange(of: data.addOpenCameraRequested) { _, requested in
                if requested { openCameraIfRequested() }
            }
            .task { await reloadHistory() }
            .onChange(of: query) { _, value in
                // The field grows vertically, so Return arrives as a newline:
                // a newline at the end means Return, so analyze. Newlines
                // in the middle (a paste) only become spaces.
                if value.contains("\n") {
                    let endsWithReturn = value.hasSuffix("\n")
                    query = value
                        .replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespaces)
                    if endsWithReturn { submitFromKeyboard() }
                    return
                }
                RafePerf.event("AddMeal.typing")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    guard value == query else { return }
                    debounced = value
                    let shouldShow = RootNorm.key(value).count >= 2
                    withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .rafeFade) {
                        showRoots = shouldShow
                    }
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        // The whole sheet, not its first page: pushing the camera or the
        // review must not end the measured session.
        .onAppear {
            AddMealSession.begin(
                layout: experiment.layout,
                counted: experiment.counted,
                mealSlot: (data.addPresetType ?? initialMealType ?? selectedMealType).rawValue
            )
        }
        .onDisappear { AddMealSession.sheetClosed() }
        // Layout B: leaving for the camera, scanner or a page with the
        // keyboard up leaves a stale keyboard gap on the way back, which
        // hides the box. Drop it on the way out, bring it back on return.
        .onChange(of: path.count) { old, new in
            guard layout == .test else { return }
            if new > old {
                isInputFocused = false
            } else if new == 0, chatResult == nil, !isAnalyzing {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    guard path.isEmpty, chatResult == nil, !isAnalyzing else { return }
                    isInputFocused = true
                }
            }
        }
        .rafePageSheet(item: $offline) { memory in
            OfflineBreakdown(memory: memory, mealType: selectedMealType.title, onAdd: { payload in
                let meal = Meal(
                    createdAt: entryDate ?? .now,
                    mealType: selectedMealType,
                    title: memory.name,
                    calories: payload.kcal,
                    proteinGrams: payload.p,
                    carbohydrateGrams: payload.c,
                    fatGrams: payload.f,
                    source: .saved,
                    notes: payload.grams.map { "\(Int($0)) g" }
                )
                do { try MealReviewView.log(meal, in: modelContext); RafeFeedback.moment(.light(0.8), .save) } catch { }
            }, onDismiss: { offline = nil })
            .rafeHalfSheet()
            .presentationBackground(Color.rafeSurf)
        }
        .rafePageSheet(isPresented: $showAIConsent) {
            AIConsentSheet(onAllow: { analyze() })
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeAnalysisRefined)
            .receive(on: DispatchQueue.main)) { notification in
                if let published = notification.object as? AnalysisRefinement { improveChatResult(published) }
            }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in
            DispatchQueue.main.async {
                rebuildRootIndex()
                refreshHasLoggedMeal()
                Task { await reloadHistory() }
            }
        }
        // Camera-denied notice: a Rafe bottom sheet (DesignSystem/RafeSheet.swift).
        .rafeSheet(item: $deniedPermission) { permission in
            RafeSheetCard(
                title: Text(verbatim: alertTitle),
                icon: { RafeSheetSymbol(systemName: "camera") }
            ) {
                RafeSheetMessage(Text(verbatim: alertMessage(for: permission)))
            } actions: {
                Button("Open Settings") {
                    deniedPermission = nil
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .buttonStyle(RafeSheetPrimaryButtonStyle())
                Button("Not now") {
                    deniedPermission = nil
                }
                .buttonStyle(RafeSheetSecondaryButtonStyle())
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Theme.background)
    }

    // MARK: - Composer

    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            AddMealHeader(onClose: { dismiss() })
            MealTypeMenu(selection: $selectedMealType)
        }
    }

    /// The pack nobody knew, kept beside her words until they are read.
    private var packNote: some View {
        ScannedPackNote {
            withAnimation(.smooth(duration: 0.2)) { pendingBarcodeCode = nil }
        }
    }

    private var inputCardSlot: some View {
        VStack(alignment: .leading, spacing: 18) {
            if pendingBarcodeCode != nil { packNote }
            MealInputCard(
                text: $query,
                mealType: selectedMealType,
                focus: $isInputFocused,
                isRecentsOpen: $isRecentsOpen,
                tasteHint: tasteHint,
                showsAllowance: hasLoggedMeal,
                onCamera: {
                    AddMealSession.tapped("camera")
                    gk.gated(.camera) { openCamera() }
                },
                onBarcode: {
                    AddMealSession.tapped("barcode")
                    // A free scan is spent when food is added from the
                    // scanner, not when it opens.
                    if gk.state(.barcode) == .locked {
                        gk.requestGate(.barcode)
                    } else {
                        openBarcode()
                    }
                },
                onSavedMeals: {
                    AddMealSession.tapped("saved_meals")
                    path.append(.savedMeals)
                },
                onTalk: {
                    AddMealSession.tapped("talk")
                    onTalk()
                },
                rootPanel: showRoots ? rootResultsPanel : nil,
                loadingText: isAnalyzing && pendingBarcodeCode == nil ? wordsToFoodText : nil,
                loadingFinished: analysisHandoffDraft != nil,
                onLoadingComplete: finishAnalysisHandoff
            )

            if isAnalyzing && wordsToFoodText == nil {
                analysisProgressLine
                    .transition(.opacity)
            }

            if showWeeklyWhisper {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "leaf.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.rafeBrand)
                    Text("your weekly blooms are rested — Pro opens the gate again.")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.rafeSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.rafeOat, in: RoundedRectangle(cornerRadius: 16))
                .transition(.opacity)
                .accessibilityElement(children: .combine)
            }

            if let errorText {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onBerry)
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(Theme.onBerry)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.berryAlert, in: RoundedRectangle(cornerRadius: 16))
                .transition(.opacity)
            }

            if let busyNoticeText {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "hourglass")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onPetal)
                    Text(busyNoticeText)
                        .font(.footnote)
                        .foregroundStyle(Theme.onPetal)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.petal, in: RoundedRectangle(cornerRadius: 16))
                .transition(.opacity)
                .accessibilityElement(children: .combine)
            }

            if !showRoots {
                if isRecentsOpen {
                    RecentsList(entries: recents) { entry in
                        AddMealSession.tapped("recent")
                        query = entry.title
                        withAnimation(.smooth(duration: 0.2)) {
                            isRecentsOpen = false
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    SuggestionChips(
                        mealType: selectedMealType,
                        suggestions: suggestions,
                        text: query,
                        onToggle: { chip in
                            AddMealSession.tapped("suggestion")
                            query = AddMealPresentationModel.text(byToggling: chip, in: query)
                            chipPulse += 1
                        }
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .sensoryFeedback(trigger: chipPulse) { _, _ in
            RafeFeedback.isEnabled ? .selection : nil
        }
    }

    private var analyzeRowSlot: some View {
        let needsConsent = !AIConsent.granted
        return VStack(spacing: 10) {
            if needsConsent && !isAnalyzing {
                aiConsentLine
            }
            BottomActions(
                canAnalyze: canAnalyze,
                isAnalyzing: isAnalyzing,
                isWordsToFoodLoading: isAnalyzing && wordsToFoodText != nil,
                analysisStartedAt: analysisStartedAt,
                reduceTransparency: reduceTransparency,
                reduceMotion: reduceMotion,
                needsConsent: needsConsent,
                // Tapping "Allow & analyze" is the consent.
                onAnalyze: {
                    AddMealSession.tapped("analyze")
                    analyze(grantingConsent: needsConsent)
                },
                onManual: {
                    AddMealSession.tapped("manual")
                    path.append(.manualEntry)
                }
            )
        }
    }

    /// The AI disclosure, shown with the button until she has allowed it
    /// once. The full text stays one tap away in AIConsentSheet.
    private var aiConsentLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "lock.shield")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .accessibilityHidden(true)
            (Text("To estimate it, Rafe sends only the words, photo or voice you choose to Google's Gemini AI. Nothing else about you, and no audio is kept. ")
                .foregroundStyle(Color.rafeSub)
             + Text("Details")
                .foregroundStyle(Color.rafeBrand)
                .underline())
                .font(.themeSans(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onTapGesture { showAIConsent = true }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Shows how Rafe uses AI"))
    }

    /// Return on the keyboard. It analyzes only after consent was given;
    /// before that, the full consent sheet opens, and its Allow analyzes.
    private func submitFromKeyboard() {
        guard canAnalyze, !isAnalyzing else { return }
        if AIConsent.granted {
            analyze()
        } else {
            isInputFocused = false
            showAIConsent = true
        }
    }

    /// Opens with the keyboard ready, once per presentation, after the
    /// sheet has settled. Skipped when a camera route was requested, a
    /// draft is already open, or an analysis is running.
    private func focusComposerOnce() {
        guard !didAutoFocus else { return }
        didAutoFocus = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard isComposerVisible, path.isEmpty, !isAnalyzing,
                  deniedPermission == nil, !showAIConsent else { return }
            isInputFocused = true
        }
    }

    // MARK: - Analyze (same service call and destination as before)

    private func analyze(grantingConsent: Bool = false) {
        guard canAnalyze, !isAnalyzing else { return }
        if grantingConsent { AIConsent.granted = true }
        guard AIConsent.granted else {
            showAIConsent = true
            return
        }

        let slot = selectedMealType
        let barcodeCode = pendingBarcodeCode
        // Layout B answers in the conversation; a barcode text still goes
        // to the review as before.
        let chat = layout == .test && barcodeCode == nil
        let addition = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let previousMessage = chatMessage
        let previousIcon = chatMessageIcon
        let previousResult = chatResult
        // "Missed something? Add it here": a typed addition refines the
        // typed meal before it. A photo's answer starts fresh instead.
        let text: String = {
            if chat, previousResult != nil, previousIcon == nil, let previousMessage {
                return "\(previousMessage), \(addition)"
            }
            return query
        }()
        let usesWordsAnimation = barcodeCode == nil && !chat

        isInputFocused = false
        isAnalyzing = true
        wordsToFoodText = usesWordsAnimation ? text : nil
        analysisHandoffDraft = nil
        if !usesWordsAnimation {
            RafeFeedback.haptic(.soft(0.7))
        }
        analysisMessageIndex = 0
        sproutPulse = false
        errorText = nil
        showWeeklyWhisper = false
        analysisStartedAt = Date()
        if chat {
            query = ""
            debounced = ""
            showRoots = false
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.85)) {
                chatMessage = text
                chatMessageIcon = nil
                chatResult = nil
            }
        }

        analysisTask = Task {
            do {
                let result = try await analysisService.analyzeMealText(text)
                guard !Task.isCancelled, isComposerVisible else { return }

                var draft = MealDraft(analysis: result, source: barcodeCode == nil ? .text : .barcode)
                draft.mealType = slot
                if draft.isRoughGuess { draft.wordsToAskAgain = text }
                if let barcodeCode {
                    draft.barcodeCode = barcodeCode
                    let itemGrams = result.items.compactMap { item in
                        item.portionDescription.flatMap { RootNorm.grams(in: $0) }
                    }
                    let totalItemGrams = itemGrams.reduce(0, +)
                    draft.barcodeGrams = totalItemGrams > 0 ? totalItemGrams : RootNorm.grams(in: text)
                    pendingBarcodeCode = nil
                }

                analysisTask = nil
                if chat {
                    isAnalyzing = false
                    analysisStartedAt = nil
                    RafeFeedback.haptic(.success)
                    var stamped = draft
                    stamped.entryDate = entryDate
                    withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.85)) {
                        chatResult = stamped
                    }
                } else if usesWordsAnimation {
                    analysisHandoffDraft = draft
                } else {
                    isAnalyzing = false
                    analysisStartedAt = nil
                    RafeFeedback.haptic(.success)
                    pushReview(draft)
                }
            } catch {
                guard !Task.isCancelled, isComposerVisible else { return }
                if !(error is WeeklyModelAnalysisLimitReached) {
                    RafeFeedback.haptic(.warning)
                    withAnimation(.smooth(duration: 0.25)) {
                        errorText = error.localizedDescription
                    }
                }
                isAnalyzing = false
                analysisStartedAt = nil
                analysisHandoffDraft = nil
                wordsToFoodText = nil
                analysisTask = nil
                if chat {
                    // Put things back as they were, with her words in the box.
                    withAnimation(.smooth(duration: 0.2)) {
                        if previousResult != nil {
                            chatMessage = previousMessage
                            chatMessageIcon = previousIcon
                            chatResult = previousResult
                            query = addition
                        } else {
                            chatMessage = nil
                            chatMessageIcon = nil
                            query = text
                        }
                    }
                }
            }
        }
    }

    private func finishAnalysisHandoff() {
        guard isComposerVisible, let draft = analysisHandoffDraft else { return }
        analysisHandoffDraft = nil
        wordsToFoodText = nil
        isAnalyzing = false
        analysisStartedAt = nil
        pushReview(draft)
    }

    // MARK: - Layout B (the A/B test): the conversation

    private var chatDay: Date { entryDate ?? .now }
    private var chatIsToday: Bool { Calendar.current.isDateInToday(chatDay) }
    private var isChatThread: Bool { chatMessage != nil }

    private var chatPlaceholder: String {
        if isAnalyzing { return "Rafe is estimating…" }
        if pendingBarcodeCode != nil { return "What is it, and how much?" }
        if chatResult != nil, chatMessageIcon == nil { return "Missed something? Add it here" }
        return "Type a meal naturally…"
    }

    /// The day's flower and her season, read once as the sheet opens.
    private func refreshChatContext() {
        petalsToday = AddMealGarden.petals(on: chatDay, in: modelContext)
        stageNote = AddMealStageNote.line(stage: data.stage, context: modelContext)
    }

    /// The foods Rafe seems to be picking out of her words, for its reply.
    private var chatFoods: [String] {
        guard let chatMessage, chatMessageIcon == nil else { return [] }
        return AddMealPresentationModel.textItems(in: chatMessage)
            .flatMap { $0.components(separatedBy: " and ") }
            .flatMap { $0.components(separatedBy: " with ") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= 28 }
    }

    private var chatLayout: some View {
        VStack(spacing: 0) {
            chatHeader
            Group {
                if isChatThread {
                    chatThread
                } else {
                    chatWelcome
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            chatNotices
            AddMealChatComposer(
                text: $query,
                focus: $isInputFocused,
                placeholder: chatPlaceholder,
                canSend: canAnalyze && !isAnalyzing,
                isAnalyzing: isAnalyzing,
                onCamera: {
                    AddMealSession.tapped("camera")
                    gk.gated(.camera) { openCamera() }
                },
                onBarcode: {
                    AddMealSession.tapped("barcode")
                    if gk.state(.barcode) == .locked {
                        gk.requestGate(.barcode)
                    } else {
                        openBarcode()
                    }
                },
                onTalk: {
                    AddMealSession.tapped("talk")
                    onTalk()
                },
                onSavedMeals: {
                    AddMealSession.tapped("saved_meals")
                    isInputFocused = false
                    path.append(.savedMeals)
                },
                onManual: {
                    AddMealSession.tapped("manual")
                    isInputFocused = false
                    path.append(.manualEntry)
                },
                onSend: {
                    AddMealSession.tapped("analyze")
                    submitFromKeyboard()
                },
                onStop: stopChatAnalysis
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .background(alignment: .bottom) {
            if isChatThread {
                AddMealMeadowBand()
                    .frame(height: 150)
                    .transition(.opacity)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .glimpsedOnHome(chatResult, from: .answer)
        .overlay {
            if let chatBloom, let draft = chatResult {
                AddMealBloomMoment(
                    petals: chatBloom,
                    summary: "\(draft.mealType.title) logged · \(Int(draft.calories.rounded())) kcal",
                    reduceMotion: reduceMotion
                )
                .transition(.opacity)
            }
        }
    }

    private var chatHeader: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Close"))
            Spacer(minLength: 0)
            MealTypeMenu(selection: $selectedMealType, showsLead: false)
            Spacer(minLength: 0)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    /// Before she sends: the day's flower, the question in Rafe's serif,
    /// and what she logs often, right above the box and the keyboard.
    private var chatWelcome: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 12)
                    VStack(spacing: 10) {
                        HStack(spacing: 6) {
                            AddMealFlowerMark(petals: petalsToday, size: 22)
                            Text(AddMealGarden.waitingLine(petals: petalsToday, isToday: chatIsToday))
                                .font(.themeSerif(size: 13.5, weight: .medium, italic: true))
                                .foregroundStyle(Theme.accent)
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, 12)
                        .frame(minHeight: 30)
                        .background(Capsule().fill(Theme.brandTint))
                        .accessibilityElement(children: .combine)

                        Text("What did you eat for \(selectedMealType.title.lowercased())?")
                            .font(.themeSerif(size: 28, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)

                        Text("Like a message: “\(AddMealPresentationModel.exampleLine(for: selectedMealType).replacingOccurrences(of: "e.g. ", with: ""))”")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 28)
                    Spacer(minLength: 16)
                    chatSuggestions
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height, alignment: .bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var chatSuggestions: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showRoots {
                Text("Rafe remembers this plate")
                    .font(.themeSerif(size: 14, weight: .medium, italic: true))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 4)
                rootResultsPanel
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.hairline, lineWidth: 1))
                    .transition(.opacity)
            } else if !recents.isEmpty {
                Text("your recent plates")
                    .font(.themeSerif(size: 14, weight: .medium, italic: true))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 4)
                ForEach(recents.prefix(3)) { entry in
                    Button {
                        AddMealSession.tapped("recent")
                        query = entry.title
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "leaf")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                            Text(entry.title)
                                .font(.body)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(AddMealPresentationModel.relativeDayLabel(for: entry.date))
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.rafePress)
                }
            }
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            SuggestionChip(
                                name: suggestion,
                                isSelected: AddMealPresentationModel.isSelected(suggestion, in: query),
                                action: {
                                    AddMealSession.tapped("suggestion")
                                    query = AddMealPresentationModel.text(byToggling: suggestion, in: query)
                                    chipPulse += 1
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                }
                .scrollClipDisabled()
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .sensoryFeedback(trigger: chipPulse) { _, _ in
            RafeFeedback.isEnabled ? .selection : nil
        }
    }

    /// After she sends: her message, Rafe reading it, then the answer card.
    private var chatThread: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let chatMessage {
                    AddMealMessageBubble(text: chatMessage, systemImage: chatMessageIcon)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if isAnalyzing {
                    AddMealThinkingBubble(
                        line: analysisProgressMessages[analysisMessageIndex % analysisProgressMessages.count],
                        foods: chatFoods,
                        reduceMotion: reduceMotion
                    )
                    .transition(.opacity)
                }
                if let chatResult {
                    AddMealAnswerCard(
                        draft: chatResult,
                        stageNote: stageNote,
                        petalsBefore: petalsToday,
                        isToday: chatIsToday,
                        onEdit: {
                            AddMealSession.tapped("edit_details")
                            isInputFocused = false
                            pushReview(chatResult)
                        },
                        onLog: logChatResult,
                        onAskAgain: chatResult.wordsToAskAgain.map { words in { askChatAgain(words) } }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var chatNotices: some View {
        VStack(spacing: 8) {
            if pendingBarcodeCode != nil { packNote }
            if let errorText {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.subheadline.weight(.semibold))
                    Text(errorText)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.onBerry)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.berryAlert, in: RoundedRectangle(cornerRadius: 16))
            }
            if let busyNoticeText {
                Text(busyNoticeText)
                    .font(.footnote)
                    .foregroundStyle(Theme.onPetal)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.petal, in: RoundedRectangle(cornerRadius: 16))
            }
            if showWeeklyWhisper {
                Text("your weekly blooms are rested — Pro opens the gate again.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.rafeSub)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.rafeOat, in: RoundedRectangle(cornerRadius: 16))
            }
            if !AIConsent.granted && !isAnalyzing {
                aiConsentLine
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .animation(.smooth(duration: 0.2), value: errorText)
    }

    /// "Try again" under a rough guess: the same words once more.
    private func askChatAgain(_ words: String) {
        guard !isAnalyzing else { return }
        chatMessage = nil
        chatMessageIcon = nil
        chatResult = nil
        query = words
        analyze()
    }

    /// The better answer that came after the card was already up. The review
    /// page takes its own when it is open.
    private func improveChatResult(_ published: AnalysisRefinement) {
        guard layout == .test, path.isEmpty, chatBloom == nil,
              let shown = chatResult, shown.analysisRefinementID == published.id else { return }
        let update = AnalysisRefinementStore.shared.take(published.id) ?? published
        var better = MealDraft(analysis: update.analysis, source: shown.source,
                               imageLocalIdentifier: shown.imageLocalIdentifier)
        better.mealType = shown.mealType
        better.entryDate = shown.entryDate
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.3)) { chatResult = better }
    }

    private func stopChatAnalysis() {
        AddMealSession.tapped("stop")
        analysisTask?.cancel()
        analysisTask = nil
        isAnalyzing = false
        analysisStartedAt = nil
        withAnimation(.smooth(duration: 0.2)) {
            query = chatMessage ?? query
            chatMessage = nil
            chatMessageIcon = nil
            chatResult = nil
        }
        isInputFocused = true
    }

    /// Log breakfast on the card: saved at once, then the day's flower opens
    /// its petal and the sheet closes.
    private func logChatResult() {
        guard let draft = chatResult, chatBloom == nil else { return }
        AddMealSession.tapped("log_card")
        do {
            try MealReviewView.quickLog(draft, in: modelContext)
        } catch {
            withAnimation(.smooth(duration: 0.25)) { errorText = error.localizedDescription }
            return
        }
        RafeFeedback.moment(.light(0.8), .save)
        isInputFocused = false
        withAnimation(.smooth(duration: 0.25)) { chatBloom = petalsToday + 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 1.2 : 1.9)) {
            dismiss()
        }
    }

    /// A photo's draft: in layout B it comes back to the conversation as
    /// an answer card; in A it goes to the review as before.
    private func receiveCapturedDraft(_ draft: MealDraft, message: String, icon: String) {
        guard layout == .test else {
            pushReview(draft)
            return
        }
        var stamped = draft
        stamped.entryDate = entryDate
        path.removeAll()
        isInputFocused = false
        chatMessage = message
        chatMessageIcon = icon
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.85)) {
            chatResult = stamped
        }
    }

    // MARK: - Permission-gated entry points

    private func markTasteHintShown() {
        UserDefaults.standard.set(true, forKey: "rafe.taste.hintShown")
        guard tasteHint else { return }
        if reduceMotion {
            tasteHint = false
        } else {
            withAnimation(.rafeFade) { tasteHint = false }
        }
    }

    /// Control Center "Add meal by camera": same gate, consent and permission
    /// path as tapping Camera.
    private func openCameraIfRequested() {
        guard data.addOpenCameraRequested else { return }
        data.addOpenCameraRequested = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { // let the sheet finish presenting
            guard path.isEmpty else { return } // never throw away a draft in progress
            gk.gated(.camera) { openCamera() }
        }
    }

    private func openCamera() {
        pendingBarcodeCode = nil // another meal, not that pack
        markTasteHintShown()
        if layout == .test { isInputFocused = false }
        Task {
            if await PermissionService.requestCameraAccess() {
                path.append(.camera)
            } else {
                deniedPermission = .camera
            }
        }
    }

    /// The barcode entry point opens the real scanner now: the layered
    /// lookup pipeline (cache → Open Food Facts → USDA hedge) behind the
    /// scanning experience. Camera permission is requested at this point
    /// of use, exactly like Camera.
    private func openBarcode() {
        pendingBarcodeCode = nil
        markTasteHintShown()
        if layout == .test { isInputFocused = false }
        Task {
            if await PermissionService.requestCameraAccess() {
                path.append(.barcodeScanner)
            } else {
                deniedPermission = .camera
            }
        }
    }

    private enum DeniedPermission: Identifiable {
        case camera
        var id: Self { self }
    }

    private var alertTitle: String {
        "Camera access needed"
    }

    private func alertMessage(for permission: DeniedPermission) -> String {
        switch permission {
        case .camera:
            return "Rafe uses the camera only to estimate a meal you choose to photograph, or to read a barcode you point it at. You can allow it in Settings."
        }
    }
}

// MARK: - Header

struct AddMealHeader: View {
    var onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Add meal")
                .font(.homeSerif(.largeTitle, .bold))
                .foregroundStyle(Theme.textPrimary)

            Spacer(minLength: 12)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Close"))
        }
    }
}

// MARK: - Meal type menu

struct MealTypeMenu: View {
    @Binding var selection: MealType
    /// Layout B shows the pill alone; the question sits in the middle.
    var showsLead = true

    var body: some View {
        HStack(spacing: 10) {
            if showsLead {
                Text("What did you eat for")
                    .font(.title3)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Menu {
                ForEach(MealType.allCases) { type in
                    Button {
                        selection = type
                    } label: {
                        HStack {
                            MealSlotGlyph(slot: type, color: Theme.accent)
                            .frame(width: 17, height: 17)
                            Text(type.title)
                            Spacer()
                            if type == selection {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    MealSlotGlyph(slot: selection, color: Theme.onPetal)
                    .frame(width: 15, height: 15)
                    Text(selection.title).lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .font(.system(.body, design: .default).weight(.bold))
                .foregroundStyle(Theme.onPetal)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(Capsule().fill(Theme.petal))
            }
            .tint(Theme.accent)
            .accessibilityLabel(Text("Meal type: \(selection.title). Tap to change."))
        }
    }
}

// MARK: - The pack she scanned

/// "Describe it in words": says which pack the words are for, and lets go of it.
struct ScannedPackNote: View {
    var onForget: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "barcode")
                .font(.body.weight(.semibold))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("The pack you scanned")
                    .font(.subheadline.weight(.bold))
                Text("Say what it is and how much you had. Rafe knows it next time.")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button(action: onForget) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("This is for another meal")
        }
        .foregroundStyle(Theme.onPetal)
        .padding(.leading, 14)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.petal, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Input card

struct MealInputCard: View {
    @Binding var text: String
    let mealType: MealType
    var focus: FocusState<Bool>.Binding
    @Binding var isRecentsOpen: Bool
    var tasteHint = false
    /// False until her first meal: the taste petals stay hidden.
    var showsAllowance = true
    var onCamera: () -> Void
    var onBarcode: () -> Void
    var onSavedMeals: () -> Void
    var onTalk: () -> Void = {}
    var rootPanel: RootResultsPanel? = nil
    var loadingText: String? = nil
    var loadingFinished = false
    var onLoadingComplete: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("rafe.addmeal.headerHintShown") private var headerHintShown = false
    @State private var showHeaderHint = false
    @ObservedObject private var gk = Gatekeeper.shared
    @Environment(\.rafeStage) private var stage

    /// Typing on a short screen (a Duo, an iPhone SE): the box starts with two
    /// lines and no example, so Camera, Barcode and Talk stay whole above the
    /// keyboard. It still grows with her words.
    private var isTight: Bool { stage.isShort && focus.wrappedValue }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack(alignment: .top, spacing: 8) {
                    TextField("Type a meal naturally…", text: $text, axis: .vertical)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit((isTight ? 2 : 3)...6)
                        .submitLabel(.go)
                        .focused(focus)
                        .padding(.leading, 18)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                        .accessibilityLabel(Text("Describe your meal"))

                    HStack(spacing: 0) {
                        savedMealsButton
                        recentsButton
                    }
                    .padding(.trailing, 8)
                    .padding(.top, 10)
                }
                .opacity(loadingText == nil ? 1 : 0)
                .accessibilityHidden(loadingText != nil)
                .disabled(loadingText != nil)

                if let loadingText {
                    WordsToFoodLoadingView(
                        text: loadingText,
                        isFinished: loadingFinished,
                        onHandOffComplete: onLoadingComplete
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            }
            .overlay(alignment: .topTrailing) {
                Text("Saved · Recent").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.surfaceInset))
                    .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.8))
                    .padding(.trailing, 12)
                    .padding(.top, 54)
                    .opacity(showHeaderHint && loadingText == nil ? 1 : 0)
                    .accessibilityHidden(!showHeaderHint)
                    .allowsHitTesting(false)
            }
            .frame(minHeight: isTight ? 76 : 124, alignment: .top)
            .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: loadingText != nil)

            if let rootPanel {
                rootPanel
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }

            if !isTight, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(AddMealPresentationModel.exampleLine(for: mealType))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 18)
                    .padding(.trailing, 56)
                    .padding(.bottom, 14)
            }

            Rectangle()
                .fill(Theme.track)
                .frame(height: 1)

            HStack(spacing: 8) {
                scanActionButton(title: "Camera", icon: "camera", id: .camera, action: onCamera)
                scanActionButton(title: "Barcode", icon: "barcode.viewfinder", id: .barcode, action: onBarcode)
                scanActionButton(title: "Talk", icon: "waveform", id: .voice, action: onTalk)
            }
            .frame(height: 72)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)

            if tasteHint {
                Text("three free tastes of camera & barcode — then the gate opens wider.")
                    .font(.themeSerif(size: 10.5, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.top, 2)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.summaryCardCornerRadius)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.summaryCardCornerRadius)
                .stroke(focus.wrappedValue ? Theme.accent : Theme.hairline,
                        lineWidth: focus.wrappedValue ? 1.5 : 1)
        )
        .animation(.smooth(duration: 0.2), value: focus.wrappedValue)
        .disabled(loadingText != nil)
        .task {
            guard !headerHintShown else { return }
            headerHintShown = true
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                showHeaderHint = true
            }
            do {
                try await Task.sleep(nanoseconds: 2_500_000_000)
            } catch {
                return
            }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                showHeaderHint = false
            }
        }
    }

    private var savedMealsButton: some View {
        Button(action: onSavedMeals) {
            Image(systemName: "bookmark")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.surfaceInset))
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 0.8))
                .contentShape(Circle())
        }
        .frame(width: 44, height: 44)
        .buttonStyle(HeaderIconPressStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(Text("Saved meals"))
        .help("Open saved meals")
    }

    private var recentsButton: some View {
        Button {
            withAnimation(.smooth(duration: 0.2)) {
                isRecentsOpen.toggle()
            }
        } label: {
            Image(systemName: "clock")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(isRecentsOpen ? Theme.onPetal : Theme.textSecondary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(isRecentsOpen ? Theme.petal : Theme.surfaceInset))
                .overlay(Circle().stroke(isRecentsOpen ? Theme.petal : Theme.hairline, lineWidth: 0.8))
                .contentShape(Circle())
        }
        .frame(width: 44, height: 44)
        .buttonStyle(HeaderIconPressStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(Text("Recent meals"))
        .accessibilityAddTraits(isRecentsOpen ? [.isSelected] : [])
        .help("View recent meals")
    }

    private func scanActionButton(title: String, icon: String, id: GateID,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.title3)
                TastePetals(id: id)
                    .opacity(showsAllowance ? 1 : 0)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RafeAdaptiveTileShape().fill(Theme.surfaceInset))
            .overlay(RafeAdaptiveTileShape().stroke(Theme.hairline, lineWidth: 0.8))
            .contentShape(RafeAdaptiveTileShape())
        }
        .buttonStyle(.rafePress)
        .overlay(alignment: .topTrailing) {
            TasteLockBadge(id: id)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(Text(scanAccessibilityLabel(title: id == .voice ? "Talk to log" : title, id: id)))
    }

    private func scanAccessibilityLabel(title: String, id: GateID) -> String {
        guard showsAllowance else { return title }
        let allowance = id == .voice ? "free voice logs" : "taste scans"
        switch gk.state(id) {
        case .tasteLeft(let remaining):
            return "\(title), \(remaining) \(allowance) left"
        case .locked:
            return "\(title), 0 \(allowance) left, locked"
        default:
            return title
        }
    }

}

private struct HeaderIconPressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(reduceMotion ? nil : .smooth(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Suggestions

struct SuggestionChips: View {
    let mealType: MealType
    let suggestions: [String]
    let text: String
    var onToggle: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Quick suggestions")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 6) {
                    Image(systemName: "arrow.trend.up")
                        .font(.caption.weight(.semibold))
                    Text("Most used in")
                        .font(.footnote)
                    Text(mealType.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityElement(children: .combine)

            FlowLayout(spacing: 10) {
                ForEach(suggestions, id: \.self) { suggestion in
                    SuggestionChip(
                        name: suggestion,
                        isSelected: AddMealPresentationModel.isSelected(suggestion, in: text),
                        action: { onToggle(suggestion) }
                    )
                }
            }
        }
    }
}

struct SuggestionChip: View {
    let name: String
    let isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "checkmark" : "plus")
                    .font(.subheadline.weight(.semibold))
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Theme.onPetal : Theme.textPrimary)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(
                Capsule().fill(isSelected ? Theme.petal : Theme.surface)
            )
            .overlay(
                Capsule().stroke(isSelected ? Color.clear : Theme.hairline, lineWidth: 1.5)
            )
            .shadow(color: Theme.shadow, radius: 8, y: 3)
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Wrapping flow layout for the suggestion chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Recents

struct RecentsList: View {
    let entries: [AddMealPresentationModel.HistoryEntry]
    var onPick: (AddMealPresentationModel.HistoryEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Recent")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Your latest \(mealWord) entries")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityElement(children: .combine)

            if entries.isEmpty {
                Text("Your recent meals will appear here")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 10) {
                    ForEach(entries) { entry in
                        RecentRow(entry: entry) {
                            onPick(entry)
                        }
                    }
                }
            }
        }
    }

    private var mealWord: String {
        // Entries already share the caller's selected meal type.
        entries.first?.mealType.title ?? MealType.breakfast.title
    }
}

private struct RecentRow: View {
    let entry: AddMealPresentationModel.HistoryEntry
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.surfaceInset))

                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(AddMealPresentationModel.relativeDayLabel(for: entry.date))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Theme.surface)
                    .shadow(color: Theme.shadow, radius: 10, y: 4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Bottom actions

struct BottomActions: View {
    var canAnalyze: Bool
    var isAnalyzing: Bool
    var isWordsToFoodLoading = false
    var analysisStartedAt: Date? = nil
    var reduceTransparency: Bool
    var reduceMotion: Bool
    /// Before the first consent the button itself is the consent.
    var needsConsent = false
    var onAnalyze: () -> Void
    var onManual: () -> Void

    private var analyzeTitle: String {
        needsConsent ? "Allow & analyze" : "Analyze meal"
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            analyzeButton
            manualButton
        }
    }

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            actionButtons
        }
    }

    private var labelColor: Color {
        canAnalyze || isAnalyzing ? Theme.onPrimary : Theme.textSecondary
    }

    /// Idle-state label: sparkles + "Analyze meal" on solid primaryFill.
    private var analyzeLabel: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
            Text(analyzeTitle)
        }
        .font(.title3.weight(.bold))
        .foregroundStyle(labelColor)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .contentShape(Capsule())
    }

    /// While analyzing, the button fills like a slider and completes
    /// when the result arrives; otherwise it is the solid primaryFill
    /// capsule when active, or untinted glass when the text is empty.
    /// Never glass with a tint.
    @ViewBuilder
    private var analyzeButton: some View {
        if canAnalyze || isAnalyzing {
            if isAnalyzing {
                HStack(spacing: 10) {
                    if !isWordsToFoodLoading {
                        RafeLogoAnimated(size: 44, autoPlay: .spinner)
                    }
                    Text("Analyzing…").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.onPrimary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .background(Capsule().fill(Theme.primaryFill))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Analyzing meal"))
            } else {
                Button(action: onAnalyze) {
                    analyzeLabel
                }
                .background(Capsule().fill(Theme.primaryFill))
                .buttonStyle(RafePillButtonStyle())
                .accessibilityLabel(Text(analyzeTitle))
            }
        } else {
            Button(action: onAnalyze) {
                analyzeLabel
            }
            .glassEffect(glass)
            .disabled(true)
            .accessibilityLabel(Text(analyzeTitle))
        }
    }

    private var glass: Glass {
        if let tint = Theme.addButtonGlassTint {
            return .regular.tint(tint).interactive()
        }
        return .regular.interactive()
    }

    @ViewBuilder
    private var manualButton: some View {
        let circle = Image(systemName: "plus")
            .font(.title2.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: 64, height: 64)
            .contentShape(Circle())

        if reduceTransparency {
            Button(action: onManual) {
                circle
            }
            .background(Circle().fill(Theme.surface))
            .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
            .accessibilityLabel(Text("Add manually instead"))
            .help("Add manually instead")
            .disabled(isWordsToFoodLoading)
        } else {
            Button(action: onManual) {
                circle
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Add manually instead"))
            .help("Add manually instead")
            .disabled(isWordsToFoodLoading)
        }
    }
}

// MARK: - Previews

#Preview("Sheet") {
    AddMealSheet()
        .environmentObject(RafeOnboardingData())
        .modelContainer(for: Meal.self, inMemory: true)
}

#Preview("Header") {
    AddMealHeader(onClose: {})
        .padding()
        .background(Theme.background.ignoresSafeArea())
}

#Preview("Header, dark") {
    AddMealHeader(onClose: {})
        .padding()
        .background(Theme.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
}

#Preview("Meal type menu") {
    struct Wrapper: View {
        @State private var selection: MealType = .breakfast
        var body: some View {
            MealTypeMenu(selection: $selection)
                .padding()
                .background(Theme.background.ignoresSafeArea())
        }
    }
    return Wrapper()
}

#Preview("Input card, empty") {
    struct Wrapper: View {
        @State private var text = ""
        @State private var recentsOpen = false
        @FocusState private var focused: Bool
        var body: some View {
            MealInputCard(
                text: $text,
                mealType: .breakfast,
                focus: $focused,
                isRecentsOpen: $recentsOpen,
                onCamera: {}, onBarcode: {}, onSavedMeals: {}
            )
            .padding()
            .background(Theme.background.ignoresSafeArea())
        }
    }
    return Wrapper()
}

#Preview("Input card, dark") {
    struct Wrapper: View {
        @State private var text = ""
        @State private var recentsOpen = true
        @FocusState private var focused: Bool
        var body: some View {
            MealInputCard(
                text: $text,
                mealType: .lunch,
                focus: $focused,
                isRecentsOpen: $recentsOpen,
                onCamera: {}, onBarcode: {}, onSavedMeals: {}
            )
            .padding()
            .background(Theme.background.ignoresSafeArea())
            .environment(\.colorScheme, .dark)
        }
    }
    return Wrapper()
}

#Preview("Chips, two selected") {
    SuggestionChips(
        mealType: .breakfast,
        suggestions: ["Pita bread", "Cheese", "Tea with sugar", "Boiled egg", "Olives"],
        text: "Pita bread, cheese",
        onToggle: { _ in }
    )
    .padding()
    .background(Theme.background.ignoresSafeArea())
}

#Preview("Recents") {
    RecentsList(entries: [
        .init(title: "Two pita breads with cheese and tea", mealType: .breakfast, date: .now.addingTimeInterval(-86_400)),
        .init(title: "Boiled eggs and olives", mealType: .breakfast, date: .now.addingTimeInterval(-172_800))
    ], onPick: { _ in })
    .padding()
    .background(Theme.background.ignoresSafeArea())
}

#Preview("Bottom actions, loading") {
    BottomActions(
        canAnalyze: true,
        isAnalyzing: true,
        analysisStartedAt: .now.addingTimeInterval(-5),
        reduceTransparency: false,
        reduceMotion: false,
        onAnalyze: {},
        onManual: {}
    )
    .background(Theme.background.ignoresSafeArea())
}

#Preview("Bottom actions, disabled") {
    BottomActions(
        canAnalyze: false,
        isAnalyzing: false,
        reduceTransparency: false,
        reduceMotion: false,
        onAnalyze: {},
        onManual: {}
    )
    .background(Theme.background.ignoresSafeArea())
    .environment(\.colorScheme, .dark)
}

#Preview("Dynamic Type XXL") {
    AddMealSheet()
        .environmentObject(RafeOnboardingData())
        .environment(\.dynamicTypeSize, .accessibility3)
        .modelContainer(for: Meal.self, inMemory: true)
}

#Preview("RTL") {
    AddMealSheet()
        .environmentObject(RafeOnboardingData())
        .environment(\.layoutDirection, .rightToLeft)
        .modelContainer(for: Meal.self, inMemory: true)
}
