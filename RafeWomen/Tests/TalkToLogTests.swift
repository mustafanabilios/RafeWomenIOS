//
//  TalkToLogTests.swift
//  RafeWomen
//
//  Pipeline, parallel draft resolution, tools, live-session latency behavior,
//  privacy boundaries and the save-only voice gate. All network and audio are faked.
//

import Foundation
import SwiftData

@MainActor
enum TalkToLogTests {

    static func runAll() async -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        // MARK: - Same text-analysis path

        expect(
            TalkToLogLiveAnalyzer.query(name: "خبز بيتا", portion: "رغيف") == "خبز بيتا رغيف",
            "analyzer: query joins name and portion as one clause"
        )

        let previousConsent = AIConsent.granted
        AIConsent.granted = true
        let spy = SpyAIService(result: analysis(name: "moonberry", kcal: 151))
        let liveAnalyzer = TalkToLogLiveAnalyzer(pipeline: AnalysisPipeline(modelService: spy))
        let uniqueQuery = "moonberry \(UUID().uuidString)"
        _ = try? await liveAnalyzer.analyze(name: uniqueQuery, portion: nil)
        expect(spy.callLog.first?.text == uniqueQuery, "analyzer: voice text reaches the pipeline model service")
        #if DEBUG
        let routeJSON = AnalysisPipeline.lastRoutingTraceJSON()
        let route = routeJSON.flatMap { $0.data(using: .utf8) }
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        expect(route?["weeklyCounted"] as? Bool == false, "analyzer: Talk uses the non-counting pipeline option")
        #endif
        AIConsent.granted = previousConsent

        // No saved meal or history source is accepted by the store.
        do {
            let container = try ModelContainerFactory.makeInMemory()
            let context = ModelContext(container)
            context.insert(Meal(
                createdAt: .now, mealType: .breakfast, title: "فول",
                calories: 320, proteinGrams: 15, carbohydrateGrams: 40, fatGrams: 10,
                isPantryTemplate: true, pantrySavedAt: .now
            ))
            try context.save()
            let fake = FakeAnalyzer(results: ["فول": analysis(name: "فول", kcal: 150)])
            let store = TalkToLogDraftStore(analyzer: fake, saver: { _ in })
            store.begin()
            _ = store.addItem(name: "فول", portion: nil)
            let resolved = await waitUntil { store.items.first?.state == .ready(.model) }
            expect(resolved, "history: analysis completes without a history input")
            expect(store.items.first?.food?.calories == 150, "history: a saved 320 kcal meal cannot override the analyzer")
        } catch {
            expect(false, "history: in-memory model container opens")
        }

        // MARK: - Immediate cards and parallel resolution

        let instantAnalyzer = FakeAnalyzer(results: ["instant": analysis(name: "instant", kcal: 100)], delay: 0.2)
        let instantStore = TalkToLogDraftStore(analyzer: instantAnalyzer, saver: { _ in })
        instantStore.begin()
        let instant = instantStore.addItem(name: "instant", portion: nil)
        expect(instant.itemID != nil, "draft: addItem returns its id synchronously")
        expect(instantStore.items.first?.state == .analyzing, "draft: a new card starts analyzing")
        expect(instantStore.draft.calories == 0, "draft: the first analyzing card does not invent totals")

        let names = ["parallel-a", "parallel-b", "parallel-c", "parallel-d"]
        let parallelAnalyzer = FakeAnalyzer(
            results: Dictionary(uniqueKeysWithValues: names.map { ($0, analysis(name: $0, kcal: 100)) }),
            delay: 0.3
        )
        let parallelStore = TalkToLogDraftStore(analyzer: parallelAnalyzer, saver: { _ in })
        parallelStore.begin()
        let parallelStarted = Date()
        for name in names { _ = parallelStore.addItem(name: name, portion: nil) }
        let parallelResolved = await waitUntil(timeout: 1.5) {
            parallelStore.items.count == 4 && parallelStore.items.allSatisfy { $0.state == .ready(.model) }
        }
        let calls = parallelAnalyzer.callLog
        let spread = (calls.map(\.startedAt).max()?.timeIntervalSince(calls.map(\.startedAt).min() ?? parallelStarted)) ?? 99
        expect(parallelResolved, "draft: parallel items all resolve")
        expect(calls.count == 4 && spread < 0.05, "draft: four analyses start within 50 ms")
        expect(Date().timeIntervalSince(parallelStarted) < 0.6, "draft: four 300 ms analyses finish in under 600 ms")

        // MARK: - Stale generations, failure and recovery

        let staleAnalyzer = FakeAnalyzer(
            results: ["old": analysis(name: "old", kcal: 80), "new": analysis(name: "new", kcal: 210)],
            delays: ["old": 0.2, "new": 0.01],
            ignoresCancellation: true
        )
        let staleStore = TalkToLogDraftStore(analyzer: staleAnalyzer, saver: { _ in })
        staleStore.begin()
        let staleID = staleStore.addItem(name: "old", portion: nil).itemID!
        _ = staleStore.updateItem(id: staleID.uuidString, name: "new")
        let freshResult = await waitUntil { staleStore.items.first?.state == .ready(.model) }
        try? await Task.sleep(nanoseconds: 250_000_000)
        expect(freshResult && staleStore.items.first?.food?.calories == 210,
               "draft: a stale analysis cannot overwrite an edit")

        let failingAnalyzer = FakeAnalyzer(
            results: ["good": analysis(name: "good", kcal: 180), "zzq": analysis(name: "zzq", kcal: 90)],
            failures: ["zzq": 2]
        )
        var savedAfterFailure: Meal?
        let failingStore = TalkToLogDraftStore(analyzer: failingAnalyzer, saver: { savedAfterFailure = $0 })
        failingStore.begin()
        _ = failingStore.addItem(name: "good", portion: nil)
        let failedID = failingStore.addItem(name: "zzq", portion: nil).itemID!
        let didFail = await waitUntil(timeout: 3) {
            failingStore.items.first(where: { $0.name == "zzq" })?.state == .failed
                && failingStore.items.first(where: { $0.name == "good" })?.state == .ready(.model)
        }
        let confirmedWithFailure = await failingStore.confirm(mealType: .lunch)
        expect(didFail, "draft: one silent retry ends in failed state")
        expect(confirmedWithFailure.status == .saved, "draft: a failed item never blocks saving other items")
        expect(confirmedWithFailure.excluded == ["zzq"], "draft: failed names are reported as excluded")
        expect(savedAfterFailure?.title == "good" && savedAfterFailure?.calories == 180,
               "draft: only savable foods are stored")
        failingAnalyzer.setFailures(["zzq": 0])
        failingStore.retry(id: failedID)
        let retried = await waitUntil { failingStore.items.first(where: { $0.id == failedID })?.state == .ready(.model) }
        expect(retried, "draft: Retry moves the item to ready")

        // MARK: - Delete / undo, re-analysis and manual calories

        let editAnalyzer = FakeAnalyzer(
            results: [
                "first": analysis(name: "first", kcal: 100),
                "middle": analysis(name: "middle", kcal: 200),
                "last": analysis(name: "last", kcal: 300),
                "خبز بيتا": analysis(name: "خبز بيتا", kcal: 260)
            ],
            delays: ["خبز بيتا": 0.18]
        )
        let editStore = TalkToLogDraftStore(analyzer: editAnalyzer, saver: { _ in })
        editStore.begin()
        let firstID = editStore.addItem(name: "first", portion: nil).itemID!
        let middleID = editStore.addItem(name: "middle", portion: nil).itemID!
        _ = editStore.addItem(name: "last", portion: nil)
        _ = await waitUntil { editStore.items.allSatisfy { $0.state == .ready(.model) } }
        let totalBeforeRemove = editStore.draft.calories
        let removed = editStore.removeItem(id: middleID.uuidString)
        expect(removed.itemCount == 2 && editStore.draft.calories == totalBeforeRemove - 200,
               "draft: removing the middle item drops its totals")
        expect(editStore.undoRemove(), "draft: undo restores a removed item")
        expect(editStore.items.map(\.id) == [firstID, middleID, editStore.items.last!.id],
               "draft: undo inserts at the original index")
        expect(editStore.draft.calories == totalBeforeRemove, "draft: undo restores totals")

        editStore.reanalyze(id: middleID, text: "خبز بيتا، رغيفين", multiplier: 1)
        expect(editStore.items.first(where: { $0.id == middleID })?.previous?.calories == 200,
               "draft: previous numbers remain while re-analyzing")
        expect(editStore.draft.calories == totalBeforeRemove, "draft: previous numbers stay in totals while analyzing")
        let reanalyzed = await waitUntil { editStore.items.first(where: { $0.id == middleID })?.state == .ready(.model) }
        let reanalysisCall = editAnalyzer.callLog.last
        expect(reanalyzed && reanalysisCall?.name == "خبز بيتا" && reanalysisCall?.portion == "رغيفين",
               "draft: re-analysis splits name and portion at the Arabic comma")
        expect(editStore.items.first(where: { $0.id == middleID })?.food?.calories == 260,
               "draft: the re-analysis result replaces the old estimate")

        editAnalyzer.setDelay(0.4, for: "first")
        editStore.reanalyze(id: firstID, text: "first", multiplier: 1)
        editStore.setManualCalories(id: firstID, kcal: 200)
        let manual = editStore.items.first(where: { $0.id == firstID })
        expect(manual?.state == .manual && manual?.food?.calories == 200,
               "draft: manual calories set a manual item")
        expect(manual?.food?.proteinGrams == 8, "draft: manual calories scale macros proportionally")
        try? await Task.sleep(nanoseconds: 450_000_000)
        expect(editStore.items.first(where: { $0.id == firstID })?.state == .manual,
               "draft: manual entry cancels an in-flight analysis")

        // MARK: - Weekly accounting and local exact matching

        let defaults = UserDefaults.standard
        let weeklyKey = "rafe.analysis.weekly-model-successes.v1"
        let previousCounts = defaults.dictionary(forKey: weeklyKey)
        let previousLimit = PlanConfig.freeAIAnalysesPerWeek
        let weeklyConsent = AIConsent.granted
        defaults.removeObject(forKey: weeklyKey)
        PlanConfig.freeAIAnalysesPerWeek = max(previousLimit, 10)
        AIConsent.granted = true
        let weeklyBefore = WeeklyModelAnalysisLimit.shared.usedThisWeek()
        let weeklyPipeline = AnalysisPipeline(modelService: MockAIService())
        _ = try? await weeklyPipeline.analyzeMealText("moonberry \(UUID())", options: .talkToLog)
        let weeklyAfterTalk = WeeklyModelAnalysisLimit.shared.usedThisWeek()
        _ = try? await weeklyPipeline.analyzeMealText("moonberry \(UUID())", options: .standard)
        let weeklyAfterText = WeeklyModelAnalysisLimit.shared.usedThisWeek()
        expect(weeklyAfterTalk == weeklyBefore, "weekly limit: Talk does not reserve or spend an analysis")
        if !PatronStore.shared.isPro {
            expect(weeklyAfterText == weeklyBefore + 1, "weekly limit: standard text analysis still counts")
        }
        if let previousCounts { defaults.set(previousCounts, forKey: weeklyKey) }
        else { defaults.removeObject(forKey: weeklyKey) }
        PlanConfig.freeAIAnalysesPerWeek = previousLimit
        AIConsent.granted = weeklyConsent

        let pita = LocalPantryDB.match(
            "رغيف خبز بيتا", minimumCoverage: 1, confidence: 0.8, note: "", allowsFuzzy: false
        )
        expect(pita?.analysis.items.count == 1 && pita?.analysis.items.first?.name == "pita bread",
               "pantry: exact pita phrase resolves only pita bread")
        expect(abs((pita?.analysis.calories ?? 0) - 165) <= 1,
               "pantry: one pita loaf is about 165 kcal")
        expect(!(pita?.analysis.items.contains { $0.name.localizedCaseInsensitiveContains("pizza") } ?? false),
               "pantry: pita is never pizza")
        let fuzzyPita = LocalPantryDB.match("بيتا", minimumCoverage: 1, confidence: 0.8, note: "", allowsFuzzy: true)
        expect(!(fuzzyPita?.analysis.items.contains { $0.name == "pizza slice" } ?? false),
               "pantry: fuzzy pita cannot select pizza")
        let tomato = LocalPantryDB.match("بندورة", minimumCoverage: 1, confidence: 0.8, note: "")
        expect(tomato?.analysis.items.first?.name == "tomato", "pantry: بندورة resolves to tomato")

        // MARK: - Tools

        let toolsAnalyzer = FakeAnalyzer(results: ["toast": analysis(name: "toast", kcal: 140), "zzq": analysis(name: "zzq", kcal: 70)], failures: ["zzq": 2])
        var toolSaved: Meal?
        let toolsStore = TalkToLogDraftStore(analyzer: toolsAnalyzer, saver: { toolSaved = $0 })
        toolsStore.begin()
        let addOutcome = await TalkToLogTools.handle(
            .init(id: "add", name: "addItem", args: ["name": "toast", "portion": "one slice"]),
            in: toolsStore
        )
        expect(addOutcome.response["status"] as? String == "analyzing", "tools: add responds immediately with analyzing")
        expect(!addOutcome.response.keys.contains { $0.localizedCaseInsensitiveContains("cal") },
               "tools: add response never includes calories")
        _ = await TalkToLogTools.handle(
            .init(id: "question", name: "askClarification", args: [
                "prompt": "With oil or without?", "options": ["With oil", "Without oil"], "itemID": ""
            ]),
            in: toolsStore
        )
        expect(toolsStore.clarification?.options == ["With oil", "Without oil"],
               "tools: clarification stores tappable options")
        _ = await toolsStore.addItem(name: "zzq", portion: nil)
        let toolFailure = await waitUntil(timeout: 3) {
            toolsStore.items.first(where: { $0.name == "zzq" })?.state == .failed
                && toolsStore.items.first(where: { $0.name == "toast" })?.state == .ready(.model)
        }
        let confirmOutcome = await TalkToLogTools.handle(
            .init(id: "confirm", name: "confirmMeal", args: [:]),
            in: toolsStore
        )
        expect(toolFailure && confirmOutcome.response["saved"] as? Bool == true,
               "tools: confirm saves ready items alongside a failed item")
        expect((confirmOutcome.response["excluded"] as? [String]) == ["zzq"] && toolSaved != nil,
               "tools: confirm returns excluded names")

        // MARK: - Session setup race, pre-roll, pause and privacy

        let oldModelsCache = defaults.object(forKey: TalkToLogSettings.liveModelsKey)
        TalkToLogSettings.cacheLiveModels(TalkToLogModels.candidates)
        defer {
            if let oldModelsCache { defaults.set(oldModelsCache, forKey: TalkToLogSettings.liveModelsKey) }
            else { defaults.removeObject(forKey: TalkToLogSettings.liveModelsKey) }
        }

        let pool = TransportPool()
        let sessionStore = TalkToLogDraftStore(analyzer: FakeAnalyzer(), saver: { _ in })
        let audio = FakeAudio(captureOnStart: true)
        let gate = FakeGateHost(state: .tasteLeft(3))
        let session = TalkToLogSession(
            store: sessionStore,
            config: .init(companionVoice: true, maximumDuration: 30, silenceTimeout: 30),
            transportFactory: { model in
                let transport = FakeTransport()
                pool.add(transport, for: model)
                let delay = model == TalkToLogModels.candidates[0] ? 0.14 : 0.04
                transport.schedule(Self.setupComplete, after: delay)
                return transport
            },
            audio: audio,
            gate: gate,
            requestMicrophone: { true }
        )
        let started = await session.start()
        expect(started, "session: a setup handshake connects")
        let opened = pool.all
        let openTimes = opened.map(\.createdAt)
        let openSpread = (openTimes.max()?.timeIntervalSince(openTimes.min() ?? .now)) ?? 99
        expect(opened.count == 2 && openSpread < 0.05, "session: two candidate sockets open in parallel")
        expect(session.activeModel == TalkToLogModels.candidates[1], "session: the first setupComplete wins")
        expect(pool.transport(for: TalkToLogModels.candidates[0])?.closed == true,
               "session: the losing candidate is closed")

        let winner = pool.transport(for: TalkToLogModels.candidates[1])
        let prerollSent = await waitUntil {
            winner?.sentMessages.contains(where: { message in
                let object = Self.object(message)
                return (object?["realtimeInput"] as? [String: Any])?["audio"] != nil
            }) == true
        }
        expect(prerollSent, "session: audio captured before readiness flushes after setupComplete")
        let setup = winner?.sentMessages.first.flatMap(Self.object)?["setup"] as? [String: Any]
        let realtime = setup?["realtimeInputConfig"] as? [String: Any]
        let detection = realtime?["automaticActivityDetection"] as? [String: Any]
        let generation = setup?["generationConfig"] as? [String: Any]
        let thinking = generation?["thinkingConfig"] as? [String: Any]
        expect(detection?["silenceDurationMs"] as? Int == 500, "session: setup uses 500 ms end-of-speech")
        expect(detection?["endOfSpeechSensitivity"] as? String == "END_SENSITIVITY_HIGH",
               "session: setup uses high end-of-speech sensitivity")
        expect(thinking?["thinkingBudget"] as? Int == 0, "session: setup disables thinking")
        expect(setup?["inputAudioTranscription"] == nil, "privacy: input transcription is never enabled")

        session.pause()
        let pauseSent = await waitUntil {
            winner?.sentMessages.contains(where: { message in
                (Self.object(message)?["realtimeInput"] as? [String: Any])?["audioStreamEnd"] as? Bool == true
            }) == true
        }
        expect(pauseSent && sessionStore.phase == .paused, "session: pause ends the audio stream and preserves the draft")
        session.end()

        let silenceStore = TalkToLogDraftStore(
            analyzer: FakeAnalyzer(results: ["kept": analysis(name: "kept", kcal: 120)]),
            saver: { _ in }
        )
        let silenceSession = TalkToLogSession(
            store: silenceStore,
            // Longer than connecting takes: the session also looks for silence
            // by itself, every 250 ms.
            config: .init(companionVoice: false, maximumDuration: 30, silenceTimeout: 2),
            // One line each. The session tries two models and hangs up on the
            // slower one; sharing a line hung up on both, which is a dropped
            // connection and not silence.
            transportFactory: { _ in FakeTransport(messages: [Self.setupComplete]) },
            audio: FakeAudio(captureOnStart: false),
            gate: FakeGateHost(state: .open),
            requestMicrophone: { true }
        )
        _ = await silenceSession.start()
        _ = silenceStore.addItem(name: "kept", portion: nil)
        // An answer counts as activity, so the silence starts after it.
        _ = await waitUntil { silenceStore.items.first?.state == .ready(.model) }
        try? await Task.sleep(nanoseconds: 2_200_000_000)
        silenceSession.tick()
        expect(silenceStore.phase == .paused && silenceSession.lastEndReason == .silence,
               "session: silence with draft items pauses instead of ending")
        silenceSession.end()

        // MARK: - Gate and prompt

        let freeGate = FakeGateHost(state: .tasteLeft(2))
        expect(TalkToLogGate.open(host: freeGate), "gate: free users can open Talk")
        expect(freeGate.consumed == 0, "gate: opening consumes nothing")
        TalkToLogGate.consumeAfterSave(isPro: true, host: freeGate)
        expect(freeGate.consumed == 0, "gate: Pro never consumes a try")
        TalkToLogGate.consumeAfterSave(isPro: false, host: freeGate)
        expect(freeGate.consumed == 1, "gate: saving consumes exactly one try")

        let prompt = TalkToLogInstructions.systemPrompt(
            context: TalkToLogContext(lifeStageLabel: "cycle"), companionVoice: false
        )
        expect(prompt.contains("Call addItem the moment you hear each food"), "instructions: food is added immediately")
        expect(prompt.contains("You never decide calories"), "instructions: the model never decides numbers")
        expect(prompt.contains("pork"), "instructions: the no-pork rule stays")
        expect(prompt.contains("confirmMeal"), "instructions: the finish tool stays")
        expect(!prompt.contains("recent meals"), "privacy: recent meal titles are absent from context")

        // MARK: - Bug fixes: duplicates, double save, replay after reconnect

        let dupStore = TalkToLogDraftStore(
            analyzer: FakeAnalyzer(results: ["فول": analysis(name: "فول", kcal: 150), "خبز": analysis(name: "خبز", kcal: 160)]),
            saver: { _ in }
        )
        dupStore.begin()
        let firstFoul = dupStore.addItem(name: "فول", portion: nil)
        let repeatFoul = dupStore.addItem(name: "فول", portion: nil)
        expect(dupStore.items.count == 1 && repeatFoul.itemID == firstFoul.itemID && repeatFoul.status == "already_added",
               "dedup: the same food added twice within seconds is one item")
        _ = dupStore.addItem(name: "خبز", portion: "رغيف")
        _ = dupStore.addItem(name: "خبز", portion: "رغيفين")
        expect(dupStore.items.count == 2 && dupStore.items.last?.portion == "رغيفين",
               "dedup: same food with a new amount seconds later updates the portion")
        dupStore.beginReplayGuard()
        expect(dupStore.addItem(name: "فول", portion: "صحن").status == "already_added" && dupStore.items.count == 2,
               "dedup: a replayed food after reconnect is not added again")

        var saveCount = 0
        let doubleStore = TalkToLogDraftStore(
            analyzer: FakeAnalyzer(results: ["toast": analysis(name: "toast", kcal: 90)]),
            saver: { _ in saveCount += 1 }
        )
        doubleStore.begin()
        _ = doubleStore.addItem(name: "toast", portion: nil)
        _ = await waitUntil { doubleStore.items.first?.state == .ready(.model) }
        let firstSave = Task { @MainActor in await doubleStore.confirm(mealType: .breakfast) }
        let secondSave = Task { @MainActor in await doubleStore.confirm(mealType: .breakfast) }
        let firstSaveStatus = await firstSave.value.status
        let secondSaveStatus = await secondSave.value.status
        let saves = [firstSaveStatus, secondSaveStatus]
        expect(saveCount == 1 && saves.contains(.saved) && saves.contains(.alreadySaved),
               "save: Save tapped twice (or Save + voice) stores the meal once")

        return failures
    }

    nonisolated private static func analysis(
        name: String,
        kcal: Double,
        protein: Double = 4,
        source: TalkToLogAnalysis.Source = .model,
        portion: String? = "100 g"
    ) -> TalkToLogAnalysis {
        TalkToLogAnalysis(
            item: FoodItem(name: name, portionDescription: portion, calories: kcal,
                           proteinGrams: protein, carbohydrateGrams: 20, fatGrams: 5),
            grams: 100,
            source: source
        )
    }

    private static func waitUntil(
        timeout: TimeInterval = 2,
        condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return condition()
    }

    private static let setupComplete = json(["setupComplete": [String: Any]()])

    private static func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: - Fakes

    private struct AnalysisCall: Equatable {
        var name: String
        var portion: String?
        var startedAt: Date
    }

    private final class FakeAnalyzer: TalkToLogAnalyzing, @unchecked Sendable {
        private struct CallPlan {
            var shouldFail: Bool
            var result: TalkToLogAnalysis?
            var delay: TimeInterval
        }

        private let lock = NSLock()
        private var results: [String: TalkToLogAnalysis]
        private var failures: [String: Int]
        private var delays: [String: TimeInterval]
        private var defaultDelay: TimeInterval
        private var ignoresCancellation: Bool
        private var calls: [AnalysisCall] = []

        var callLog: [AnalysisCall] {
            lock.lock(); defer { lock.unlock() }
            return calls
        }

        init(
            results: [String: TalkToLogAnalysis] = [:],
            delay: TimeInterval = 0,
            delays: [String: TimeInterval] = [:],
            failures: [String: Int] = [:],
            ignoresCancellation: Bool = false
        ) {
            self.results = results
            self.defaultDelay = delay
            self.delays = delays
            self.failures = failures
            self.ignoresCancellation = ignoresCancellation
        }

        func setFailures(_ values: [String: Int]) {
            lock.lock(); failures = values; lock.unlock()
        }

        func setDelay(_ value: TimeInterval, for name: String) {
            lock.lock(); delays[name] = value; lock.unlock()
        }

        func analyze(name: String, portion: String?) async throws -> TalkToLogAnalysis {
            let plan = record(name: name, portion: portion)
            if plan.delay > 0 {
                if isIgnoringCancellation {
                    await uncancellableSleep(plan.delay)
                } else {
                    try await Task.sleep(nanoseconds: UInt64(plan.delay * 1_000_000_000))
                }
            }
            if Task.isCancelled && !isIgnoringCancellation { throw CancellationError() }
            if plan.shouldFail { throw FakeFailure.expected }
            return plan.result ?? TalkToLogTests.analysis(name: name, kcal: 100)
        }

        private var isIgnoringCancellation: Bool {
            lock.lock(); defer { lock.unlock() }
            return ignoresCancellation
        }

        private func record(name: String, portion: String?) -> CallPlan {
            lock.lock()
            defer { lock.unlock() }
            calls.append(AnalysisCall(name: name, portion: portion, startedAt: .now))
            let shouldFail = failures[name, default: 0] > 0
            if shouldFail { failures[name, default: 0] -= 1 }
            return CallPlan(
                shouldFail: shouldFail,
                result: results[name],
                delay: delays[name] ?? defaultDelay
            )
        }

        private func uncancellableSleep(_ seconds: TimeInterval) async {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                    continuation.resume()
                }
            }
        }

        private enum FakeFailure: Error { case expected }
    }

    private final class SpyAIService: AIService, @unchecked Sendable {
        struct Call: Equatable {
            var text: String
        }
        private let lock = NSLock()
        private let result: MealAnalysisResult
        private var calls: [Call] = []
        var callLog: [Call] {
            lock.lock(); defer { lock.unlock() }
            return calls
        }

        init(result: TalkToLogAnalysis) {
            self.result = MealAnalysisResult(
                title: result.item.name,
                calories: result.item.calories,
                proteinGrams: result.item.proteinGrams,
                carbohydrateGrams: result.item.carbohydrateGrams,
                fatGrams: result.item.fatGrams,
                fiberGrams: result.item.fiberGrams,
                summary: "Test estimate.",
                items: [result.item],
                isModelGenerated: true
            )
        }

        func analyzeMealText(_ text: String) async throws -> MealAnalysisResult {
            lock.lock(); calls.append(Call(text: text)); lock.unlock()
            return result
        }
        func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult { result }
        var isBusyHour: Bool { false }
        func prepareForAnalysis() {}
    }

    @MainActor
    private final class FakeGateHost: TalkToLogGateHost {
        private let value: GateState
        private(set) var consumed = 0
        init(state: GateState) { value = state }
        func state(_ id: GateID) -> GateState { value }
        func consume(_ id: GateID) -> Bool { consumed += 1; return true }
        func requestGate(_ id: GateID) {}
    }

    private final class FakeAudio: TalkToLogAudioIO, @unchecked Sendable {
        var onCapture: ((Data) -> Void)?
        var onInputLevel: ((Double) -> Void)?
        var onOutputLevel: ((Double) -> Void)?
        private let lock = NSLock()
        private var playedData: [Data] = []
        private var interruptionCount = 0
        private var playbackIsEnabled = true
        private var running = false
        private let captureOnStart: Bool

        init(captureOnStart: Bool) { self.captureOnStart = captureOnStart }
        var played: [Data] { lock.lock(); defer { lock.unlock() }; return playedData }
        var interruptions: Int { lock.lock(); defer { lock.unlock() }; return interruptionCount }
        var playbackEnabled: Bool { lock.lock(); defer { lock.unlock() }; return playbackIsEnabled }

        func start() throws {
            lock.lock(); running = true; lock.unlock()
            if captureOnStart {
                onCapture?(Data(repeating: 1, count: 4096))
                onInputLevel?(0.1)
            }
        }
        func play(_ pcm16: Data, sampleRate: Double) {
            lock.lock(); playedData.append(pcm16); lock.unlock()
        }
        func setPlaybackEnabled(_ enabled: Bool) {
            lock.lock(); playbackIsEnabled = enabled; lock.unlock()
        }
        func interruptPlayback() {
            lock.lock(); interruptionCount += 1; lock.unlock()
        }
        func stop() { lock.lock(); running = false; lock.unlock() }
    }

    private final class FakeTransport: TalkToLogTransport, @unchecked Sendable {
        private let lock = NSLock()
        private var queue: [Data]
        private var sent: [Data] = []
        private var isClosed = false
        let createdAt = Date()

        init(messages: [Data] = []) { queue = messages }
        var sentMessages: [Data] { lock.lock(); defer { lock.unlock() }; return sent }
        var closed: Bool { lock.lock(); defer { lock.unlock() }; return isClosed }

        func send(_ data: Data) async throws {
            lock.lock()
            if isClosed { lock.unlock(); throw CancellationError() }
            sent.append(data)
            lock.unlock()
        }

        func receive() async throws -> Data {
            while true {
                lock.lock()
                if !queue.isEmpty {
                    let data = queue.removeFirst()
                    lock.unlock()
                    return data
                }
                let closed = isClosed
                lock.unlock()
                if closed || Task.isCancelled { throw CancellationError() }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
        }

        func schedule(_ data: Data, after delay: TimeInterval) {
            Task {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                push(data)
            }
        }

        func push(_ data: Data) {
            lock.lock(); queue.append(data); lock.unlock()
        }

        func close() { lock.lock(); isClosed = true; lock.unlock() }
    }

    @MainActor
    private final class TransportPool {
        private var transports: [String: FakeTransport] = [:]
        func add(_ transport: FakeTransport, for model: String) { transports[model] = transport }
        func transport(for model: String) -> FakeTransport? { transports[model] }
        var all: [FakeTransport] { Array(transports.values) }
    }
}
