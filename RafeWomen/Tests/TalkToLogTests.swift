//
//  TalkToLogTests.swift
//  RafeWomen
//
//  Unit tests for Talk to log: the nutrition resolver, the tool mapping,
//  the gate rule, and a session driven by a fake wire and fake audio. No
//  network call is ever made and no microphone is opened.
//

import Foundation

enum TalkToLogTests {

    @MainActor
    static func runAll() async -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        // MARK: - Nutrition resolver

        let falafel = TalkToLogNutrition.resolve(name: "falafel", portion: "3 pieces", pantry: [])
        expect(falafel != nil, "nutrition: a familiar food resolves")
        expect(falafel?.source == .localMatch, "nutrition: a familiar food comes from the local list")
        expect((falafel?.item.calories ?? 0) > 0, "nutrition: a resolved food carries real energy")

        expect(
            TalkToLogNutrition.resolve(name: "zzzblorp surprise", portion: nil, pantry: []) == nil,
            "nutrition: an unknown food is never given numbers"
        )

        let template = Meal(
            createdAt: .now,
            mealType: .breakfast,
            title: "Lina's Monday bowl",
            calories: 410,
            proteinGrams: 18,
            carbohydrateGrams: 52,
            fatGrams: 12,
            isPantryTemplate: true,
            pantrySavedAt: .now
        )
        let fromPantry = TalkToLogNutrition.resolve(name: "Lina's Monday bowl", portion: nil, pantry: [template])
        expect(fromPantry?.source == .pantryTemplate, "nutrition: a saved meal answers")
        expect((fromPantry?.item.calories ?? 0) == 410, "nutrition: a saved meal keeps its own energy")
        let twoBowls = TalkToLogNutrition.resolve(name: "Lina's Monday bowl", portion: "2 bowls", pantry: [template])
        expect((twoBowls?.item.calories ?? 0) == 820, "nutrition: two saved servings double")
        expect(TalkToLogNutrition.servingCount(in: "a bowl") == 1, "nutrition: an unstated count stays one")

        // MARK: - Tool mapping

        let store = TalkToLogDraftStore(pantryProvider: { [template] }, saver: { _ in })
        store.begin()

        let firstAdd = store.addItem(name: "falafel", portion: "3 pieces")
        expect(firstAdd.resolved, "tools: adding a familiar food resolves it")
        expect(store.draft.items.count == 1, "tools: add appends one item")
        expect(firstAdd.itemID != nil, "tools: add returns an item id for later edits")

        let secondAdd = store.addItem(name: "Lina's Monday bowl", portion: nil)
        expect(secondAdd.resolved, "tools: adding a saved meal resolves it")
        expect(store.draft.items.count == 2, "tools: add appends a second item")

        let summed = store.draft.items.reduce(0) { $0 + $1.calories }
        expect(abs(store.draft.calories - summed) < 0.001, "tools: draft totals are the sum of the items")

        let beforeEdit = store.draft.calories
        let edited = store.updateItem(id: firstAdd.itemID?.uuidString, portion: "1 piece")
        expect(edited.resolved, "tools: a portion edit resolves")
        expect(abs(store.draft.calories - store.draft.items.reduce(0) { $0 + $1.calories }) < 0.001,
               "tools: an edit re-sums the totals")
        expect(store.draft.items.count == 2, "tools: an edit replaces in place")

        let editedAgain = store.updateItem(name: "Lina's Monday bowl", portion: "2 bowls")
        expect(editedAgain.resolved, "tools: a name edit resolves")
        expect(store.draft.calories > beforeEdit, "tools: a larger portion raises the total")
        expect(abs(store.draft.calories - store.draft.items.reduce(0) { $0 + $1.calories }) < 0.001,
               "tools: the edited total is the sum of the new items")

        // A food with a piece weight proves the portion reaches the numbers.
        let eggsStore = TalkToLogDraftStore(saver: { _ in })
        eggsStore.begin()
        _ = eggsStore.addItem(name: "eggs", portion: "3 pieces")
        let threeEggs = eggsStore.draft.calories
        expect(threeEggs > 0, "nutrition: a portion in her words is applied")
        eggsStore.updateItem(name: "eggs", portion: "1 piece")
        expect(eggsStore.draft.calories < threeEggs, "tools: a smaller portion lowers the total")

        let removed = store.removeItem(name: "falafel")
        expect(removed.itemCount == 1, "tools: remove drops the item")
        expect(store.draft.userEditedAfterAnalysis, "tools: editing marks the draft as user-edited")

        // MARK: - Confirm

        var savedMeal: Meal?
        let confirmStore = TalkToLogDraftStore(saver: { savedMeal = $0 })
        confirmStore.begin()
        _ = confirmStore.addItem(name: "falafel", portion: "3 pieces")
        let confirmed = confirmStore.confirm(mealType: .lunch)
        expect(confirmed.status == .saved, "confirm: a resolved draft saves")
        expect(savedMeal?.source == .voice, "confirm: the stored meal carries the voice source")
        expect(savedMeal?.mealType == .lunch, "confirm: a named slot is honoured")
        expect((savedMeal?.calories ?? 0) == confirmStore.draft.calories, "confirm: totals survive into the meal")
        expect(confirmStore.phase == .saved, "confirm: the store reports saved")

        let blockedStore = TalkToLogDraftStore(saver: { _ in })
        blockedStore.begin()
        _ = blockedStore.addItem(name: "zzzblorp surprise", portion: nil)
        let blocked = blockedStore.confirm()
        expect(blocked.status == .needsResolution, "confirm: an unresolved item blocks the save")
        expect(blocked.unresolved == ["zzzblorp surprise"], "confirm: the unresolved item is named")

        let emptyStore = TalkToLogDraftStore(saver: { _ in })
        emptyStore.begin()
        expect(emptyStore.confirm().status == .empty, "confirm: nothing to save stays empty")

        // MARK: - Gate

        let free = FakeGateHost(state: .tasteLeft(2))
        expect(TalkToLogGate.open(host: free), "gate: a free try opens the session")
        expect(free.consumed == 0, "gate: opening never spends a try")
        expect(!free.requested, "gate: opening does not pull the card")

        let locked = FakeGateHost(state: .locked)
        expect(!TalkToLogGate.open(host: locked), "gate: a locked gate starts nothing")
        expect(locked.requested, "gate: a locked gate pulls the voice card")
        expect(locked.consumed == 0, "gate: a locked gate spends nothing")

        let pro = FakeGateHost(state: .open)
        expect(TalkToLogGate.open(host: pro), "gate: Pro opens straight away")
        TalkToLogGate.consumeAfterSave(isPro: true, host: pro)
        expect(pro.consumed == 0, "gate: Pro never spends a try")

        let saving = FakeGateHost(state: .tasteLeft(2))
        TalkToLogGate.consumeAfterSave(isPro: false, host: saving)
        expect(saving.consumed == 1, "gate: a saved meal spends exactly one try")
        expect(TalkToLogGate.freeLogsLeft(host: saving) == 2, "gate: the remaining count is reported")

        // MARK: - Session

        let bell = Data([4, 8, 15, 16, 23, 42])
        let audioMessage = json([
            "serverContent": [
                "modelTurn": [
                    "parts": [[
                        "inlineData": [
                            "mimeType": "audio/pcm;rate=24000",
                            "data": bell.base64EncodedString()
                        ]
                    ]]
                ]
            ]
        ])

        let talkingStore = TalkToLogDraftStore(saver: { _ in })
        let talkingAudio = FakeAudio()
        let talkingGate = FakeGateHost(state: .tasteLeft(3))
        let talkingSession = TalkToLogSession(
            store: talkingStore,
            config: .init(companionVoice: true, maximumDuration: 30, silenceTimeout: 30),
            transportFactory: { FakeTransport(messages: [setupComplete, audioMessage]) },
            audio: talkingAudio,
            gate: talkingGate,
            requestMicrophone: { true }
        )
        let connected = await talkingSession.start()
        expect(connected, "session: the handshake connects")
        try? await Task.sleep(nanoseconds: 150_000_000)
        expect(talkingAudio.played.count == 1, "session: companion audio plays when the voice is on")
        expect(talkingStore.phase == .speaking, "session: the store reports the companion speaking")
        talkingSession.noteInputLevel(0.40)
        talkingSession.noteInputLevel(0.40)
        expect(talkingAudio.interruptions == 1, "session: talking over the companion stops the audio")
        expect(talkingStore.phase == .listening, "session: after barge-in she is heard again")
        talkingSession.end()
        expect(talkingGate.consumed == 0, "session: a cancelled session spends no try")

        let quietStore = TalkToLogDraftStore(saver: { _ in })
        let quietAudio = FakeAudio()
        let quietSession = TalkToLogSession(
            store: quietStore,
            config: .init(companionVoice: false, maximumDuration: 30, silenceTimeout: 30),
            transportFactory: { FakeTransport(messages: [setupComplete, audioMessage]) },
            audio: quietAudio,
            gate: FakeGateHost(state: .open),
            requestMicrophone: { true }
        )
        _ = await quietSession.start()
        try? await Task.sleep(nanoseconds: 150_000_000)
        expect(quietAudio.played.isEmpty, "session: the companion stays silent when her voice is off")
        expect(!quietAudio.playbackEnabled, "session: voice off disables playback")
        quietSession.end()

        let silentStore = TalkToLogDraftStore(saver: { _ in })
        let silentSession = TalkToLogSession(
            store: silentStore,
            config: .init(companionVoice: true, maximumDuration: 30, silenceTimeout: 0.2),
            transportFactory: { FakeTransport(messages: [setupComplete]) },
            audio: FakeAudio(),
            gate: FakeGateHost(state: .open),
            requestMicrophone: { true }
        )
        _ = await silentSession.start()
        try? await Task.sleep(nanoseconds: 350_000_000)
        silentSession.tick()
        expect(silentSession.lastEndReason == .silence, "session: a long quiet ends the session")

        let longStore = TalkToLogDraftStore(saver: { _ in })
        let longSession = TalkToLogSession(
            store: longStore,
            config: .init(companionVoice: true, maximumDuration: 0.2, silenceTimeout: 60),
            transportFactory: { FakeTransport(messages: [setupComplete]) },
            audio: FakeAudio(),
            gate: FakeGateHost(state: .open),
            requestMicrophone: { true }
        )
        _ = await longSession.start()
        try? await Task.sleep(nanoseconds: 350_000_000)
        longSession.tick()
        expect(longSession.lastEndReason == .maximumDuration, "session: the two-minute guard ends the session")

        // A whole spoken meal through the wire: add, then confirm.
        let toolCall = json([
            "toolCall": [
                "functionCalls": [
                    ["id": "c1", "name": "addItem", "args": ["name": "falafel", "portion": "3 pieces"]],
                    ["id": "c2", "name": "confirmMeal", "args": [String: Any]()]
                ]
            ]
        ])
        var storedVoiceMeal: Meal?
        let savingStore = TalkToLogDraftStore(saver: { storedVoiceMeal = $0 })
        let savingGate = FakeGateHost(state: .tasteLeft(3))
        let savingSession = TalkToLogSession(
            store: savingStore,
            config: .init(companionVoice: true, maximumDuration: 30, silenceTimeout: 30),
            transportFactory: { FakeTransport(messages: [setupComplete, toolCall]) },
            audio: FakeAudio(),
            gate: savingGate,
            requestMicrophone: { true }
        )
        _ = await savingSession.start()
        try? await Task.sleep(nanoseconds: 250_000_000)
        expect(storedVoiceMeal != nil, "session: a confirmMeal call stores the meal")
        expect(storedVoiceMeal?.source == .voice, "session: the stored meal is a voice meal")
        expect(savingGate.consumed == 1, "session: storing a meal spends one free try")
        expect(savingSession.lastEndReason == .saved, "session: saving ends the session")
        expect(savingStore.phase == .saved, "session: the store reports saved after the call")

        // MARK: - Instructions

        let context = TalkToLogContext(lifeStageLabel: "cycle", stageDetail: nil, recentMealTitles: ["Lina's Monday bowl"])
        let prompt = TalkToLogInstructions.systemPrompt(context: context, companionVoice: false)
        expect(prompt.contains("one short sentence"), "instructions: brevity is stated")
        expect(prompt.contains("confirmMeal"), "instructions: the finish tool is named")
        expect(prompt.contains("pork"), "instructions: the pork rule is stated")
        expect(prompt.localizedCaseInsensitiveContains("text"), "instructions: voice-off explains the caption")

        return failures
    }

    // MARK: - Fakes

    private static let setupComplete = json(["setupComplete": [String: Any]()])

    private static func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    @MainActor
    final class FakeGateHost: TalkToLogGateHost {
        private let stateValue: GateState
        private(set) var consumed = 0
        private(set) var requested = false

        init(state: GateState) { stateValue = state }

        func state(_ id: GateID) -> GateState { stateValue }
        func consume(_ id: GateID) -> Bool {
            consumed += 1
            return true
        }
        func requestGate(_ id: GateID) { requested = true }
    }

    final class FakeAudio: TalkToLogAudioIO {
        var onCapture: ((Data) -> Void)?
        var onInputLevel: ((Double) -> Void)?
        var onOutputLevel: ((Double) -> Void)?
        private(set) var played: [Data] = []
        private(set) var interruptions = 0
        private(set) var playbackEnabled = true
        private(set) var started = false

        func start() throws { started = true }
        func play(_ pcm16: Data, sampleRate: Double) { played.append(pcm16) }
        func setPlaybackEnabled(_ enabled: Bool) { playbackEnabled = enabled }
        func interruptPlayback() { interruptions += 1 }
        func stop() { started = false }
    }

    /// A wire that hands over queued messages, then idles until cancelled.
    final class FakeTransport: TalkToLogTransport {
        private var queue: [Data]
        private(set) var sent: [Data] = []
        private(set) var closed = false

        init(messages: [Data]) { queue = messages }

        func send(_ data: Data) async throws { sent.append(data) }

        func receive() async throws -> Data {
            while queue.isEmpty {
                try await Task.sleep(nanoseconds: 20_000_000)
                if Task.isCancelled { throw CancellationError() }
            }
            return queue.removeFirst()
        }

        func close() { closed = true }
    }
}
