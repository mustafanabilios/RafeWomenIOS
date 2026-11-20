import SwiftUI
import SwiftData
import UIKit

@MainActor
struct TalkToLogView: View {
    var entryDate: Date?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Query(sort: [SortDescriptor<Meal>(\.createdAt, order: .reverse)])
    private var recentMeals: [Meal]
    @Query private var profiles: [WomanProfile]

    @State private var store: TalkToLogDraftStore?
    @State private var session: TalkToLogSession?
    @State private var showAIConsent = false
    @State private var didCheckEntry = false
    @State private var isStarting = false
    @State private var showsHoldTip = false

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
                TalkToLogWelcomeView(
                    isStarting: isStarting,
                    onClose: close,
                    onStart: startFromWelcome
                )
            }
        }
        .task { beginEntry() }
        .sheet(isPresented: $showAIConsent) {
            AIConsentSheet(onAllow: startListening)
        }
        .onDisappear {
            session?.end(reason: .userEnded)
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
        if AIConsent.granted {
            startListening()
        } else {
            showAIConsent = true
        }
    }

    private func startListening() {
        guard !isStarting else { return }
        let draftStore = TalkToLogDraftStore.live(modelContext: modelContext, entryDate: entryDate)
        let stage = profiles.max(by: { $0.updatedAt < $1.updatedAt })?.activeLifeStage ?? .normal
        let context = TalkToLogContext.make(lifeStage: stage, recentMeals: recentMeals)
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
            TalkToLogOrb(phase: .idle, inputLevel: 0, outputLevel: 0)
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
                    if isStarting {
                        ProgressView().tint(Theme.onPrimary)
                    } else {
                        Image(systemName: "mic.fill")
                    }
                    Text(isStarting ? "Opening the microphone…" : "Start listening")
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
            Text("Your voice is used for this estimate and isn't stored by Rafe.")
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
    @State private var selectedMealType: MealType
    @State private var editingItem: TalkItemEdit?
    @State private var saveMessage: String?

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
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    TalkToLogOrb(
                        phase: store.phase,
                        inputLevel: store.inputLevel,
                        outputLevel: store.outputLevel,
                        isStarting: isStarting
                    )
                    .frame(height: 196)
                    .padding(.top, 4)

                    VStack(spacing: 6) {
                        Text(statusTitle)
                            .font(.homeSerif(.title2, .bold))
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.center)
                        if let statusDetail {
                            Text(statusDetail)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 28)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: statusTitle)

                    if showsHoldTip {
                        Label("Next time, hold the + on Home to start talking right away.", systemImage: "hand.tap")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 15))
                            .padding(.horizontal, 22)
                    }

                    // This field is the companion's output transcription only. Spoken user input is never rendered here.
                    if !session.config.companionVoice, !store.caption.isEmpty {
                        companionReply
                    }

                    if store.hasItems {
                        mealDraftCard
                    } else {
                        emptyDraftCard
                    }
                }
                .padding(.bottom, 18)
            }

            footer
        }
        .background(Theme.background)
        .sheet(item: $editingItem) { edit in
            TalkToLogItemEditor(item: edit.item) { name, portion in
                store.updateItem(id: edit.id.uuidString, name: name, portion: portion)
                editingItem = nil
            }
            .presentationDetents([.medium])
            .presentationBackground(Theme.background)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Close Talk to log"))

            Spacer(minLength: 8)
            VStack(spacing: 2) {
                Text("Talk to log")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(Theme.textPrimary)
                if let remaining = TalkToLogGate.freeLogsLeft() {
                    Text("\(remaining) free log\(remaining == 1 ? "" : "s") left")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                } else if gatekeeper.premium {
                    Text("Your companion is here")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 8)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
    }

    private var statusTitle: String {
        if isStarting { return "Making a listening space…" }
        switch store.phase {
        case .idle:
            return store.hasItems ? "Your draft is safe." : "Ready when you are."
        case .listening:
            return "I'm listening."
        case .speaking:
            return "Rafe is replying."
        case .failed:
            return "Let's try that again."
        case .saved:
            return "Your meal is saved."
        }
    }

    private var statusDetail: String? {
        if isStarting { return "This usually takes just a moment." }
        switch store.phase {
        case .idle:
            return store.hasItems ? "Your meal is still here. Review it or save when you're ready." : "Say a food and a portion. You can close any time without saving."
        case .listening:
            return "Name the foods you ate. Nothing is saved until you choose."
        case .speaking:
            return "You can keep talking whenever you like."
        case .failed(let message):
            return message
        case .saved:
            return "Your meal has been added to your day."
        }
    }

    private var companionReply: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "waveform")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Rafe")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                Text(store.caption)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 17))
        .padding(.horizontal, 22)
        .accessibilityElement(children: .combine)
    }

    private var emptyDraftCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 38, height: 38)
                .background(Theme.accent.opacity(0.10), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("Your meal will grow here")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Foods and portions appear as Rafe adds them.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(Theme.hairline, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    private var mealDraftCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your meal")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(Int(store.draft.calories.rounded())) kcal")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.accent)
            }

            HStack(spacing: 8) {
                nutritionPill("P", store.draft.proteinGrams)
                nutritionPill("C", store.draft.carbohydrateGrams)
                nutritionPill("F", store.draft.fatGrams)
                if let fiber = store.draft.fiberGrams { nutritionPill("Fiber", fiber) }
            }

            ForEach(store.draft.items) { item in
                itemRow(item)
                if item.id != store.draft.items.last?.id {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                }
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 21))
        .overlay(RoundedRectangle(cornerRadius: 21).stroke(Theme.hairline, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    private func nutritionPill(_ label: String, _ value: Double) -> some View {
        Text("\(label) \(Int(value.rounded()))g")
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Theme.surfaceInset, in: Capsule())
            .lineLimit(1)
    }

    private func itemRow(_ item: FoodItem) -> some View {
        let unresolved = store.unresolvedItemIDs.contains(item.id)
        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: unresolved ? "questionmark.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(unresolved ? Theme.accent : Theme.textSecondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                if unresolved {
                    Text("Needs a little more detail")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text([item.portionDescription, "\(Int(item.calories.rounded())) kcal"].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Button("Edit") { editingItem = TalkItemEdit(item: item) }
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Theme.accent.opacity(0.10), in: Capsule())
                .accessibilityLabel(Text("Edit \(item.name)"))
        }
        .padding(.vertical, 2)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if store.hasItems && store.phase != .saved {
                HStack(spacing: 10) {
                    mealTypeMenu
                    Spacer(minLength: 4)
                    if store.hasUnresolvedItems {
                        Text("Resolve items to save")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Button(action: saveMeal) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                        Text("Save meal")
                    }
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Capsule().fill(Theme.primaryFill))
                }
                .buttonStyle(.plain)
                .disabled(store.hasUnresolvedItems || isStarting)
                .opacity(store.hasUnresolvedItems || isStarting ? 0.55 : 1)
            } else if store.phase == .saved {
                Button(action: onClose) {
                    Text("Done")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.onPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Capsule().fill(Theme.primaryFill))
                }
                .buttonStyle(.plain)
            } else if canRestart {
                Button(action: onRestart) {
                    HStack(spacing: 8) {
                        Image(systemName: "mic.fill")
                        Text("Listen again")
                    }
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Capsule().fill(Theme.primaryFill))
                }
                .buttonStyle(.plain)

                if case .failed(let message) = store.phase,
                   message.localizedCaseInsensitiveContains("microphone") {
                    Button("Open Settings", action: onOpenSettings)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }

            if let saveMessage {
                Text(saveMessage)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Theme.background)
    }

    private var canRestart: Bool {
        guard !isStarting, !store.hasItems else { return false }
        switch store.phase {
        case .idle, .failed:
            return true
        case .listening, .speaking, .saved:
            return false
        }
    }

    private var mealTypeMenu: some View {
        Menu {
            ForEach(MealType.allCases) { type in
                Button {
                    selectedMealType = type
                } label: {
                    if selectedMealType == type {
                        Label(type.title, systemImage: "checkmark")
                    } else {
                        Text(type.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "fork.knife")
                Text(selectedMealType.title)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 13)
            .frame(height: 38)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
        }
        .accessibilityLabel(Text("Meal type: \(selectedMealType.title)"))
    }

    private func saveMeal() {
        guard store.hasItems, !store.hasUnresolvedItems else { return }
        session.end(reason: .userEnded)
        let result = store.confirm(mealType: selectedMealType)
        switch result.status {
        case .saved:
            TalkToLogGate.consumeAfterSave(isPro: session.config.isPro)
            RafeFeedback.moment(.light(0.8), .save)
            saveMessage = nil
        case .needsResolution:
            saveMessage = "Add a little more detail to finish this meal."
        case .empty:
            saveMessage = "Say a food before saving."
        case .saveFailed:
            saveMessage = "Couldn't save this meal. Please try again."
        }
    }
}

private struct TalkToLogOrb: View {
    let phase: TalkToLogDraftStore.Phase
    let inputLevel: Double
    let outputLevel: Double
    var isStarting = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    private var energy: Double { max(inputLevel, outputLevel) }
    private var symbol: String {
        if isStarting { return "waveform" }
        return switch phase {
        case .idle, .listening: "mic.fill"
        case .speaking: "waveform"
        case .failed: "arrow.clockwise"
        case .saved: "checkmark"
        }
    }

    private var isFailure: Bool {
        if case .failed = phase { return true }
        return false
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.accent.opacity(0.10), lineWidth: 1)
                .frame(width: 184, height: 184)
                .scaleEffect(breathing ? 1.04 + energy * 0.08 : 0.97)
            Circle()
                .fill(Theme.accent.opacity(0.07))
                .frame(width: 150, height: 150)
                .scaleEffect(breathing ? 1.02 + energy * 0.12 : 0.96)
            Circle()
                .fill(Theme.surface)
                .frame(width: 116, height: 116)
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                .shadow(color: Theme.shadow.opacity(0.55), radius: 16, y: 7)
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(isFailure ? Theme.textSecondary : Theme.accent)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isStarting ? "Starting microphone" : orbAccessibilityLabel)
        .onAppear { breathing = true }
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.8).repeatForever(autoreverses: true), value: breathing)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: energy)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: phase)
    }

    private var orbAccessibilityLabel: String {
        return switch phase {
        case .idle: "Talk to log, ready"
        case .listening: "Listening"
        case .speaking: "Rafe is speaking"
        case .failed: "Listening stopped"
        case .saved: "Meal saved"
        }
    }
}

private struct TalkItemEdit: Identifiable {
    let item: FoodItem
    var id: UUID { item.id }
}

private struct TalkToLogItemEditor: View {
    let item: FoodItem
    var onSave: (String, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var portion: String

    init(item: FoodItem, onSave: @escaping (String, String?) -> Void) {
        self.item = item
        self.onSave = onSave
        _name = State(initialValue: item.name)
        _portion = State(initialValue: item.portionDescription ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Food") {
                    TextField("Food name", text: $name)
                }
                Section("Portion") {
                    TextField("Household portion (optional)", text: $portion)
                }
                Section {
                    Text("Rafe will resolve the nutrition before this meal can be saved.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Edit food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(name, portion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : portion)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
