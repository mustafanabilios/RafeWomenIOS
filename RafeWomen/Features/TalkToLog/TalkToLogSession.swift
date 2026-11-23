//
//  TalkToLogSession.swift
//  RafeWomen
//
//  One live conversation. Voice is streamed to Gemini, but the user's words
//  are never transcribed or stored; only the companion's own reply can appear.
//

import AVFoundation
import Foundation
import SwiftData
import SwiftUI
import UIKit

// MARK: - Errors and live models

enum TalkToLogSessionError: LocalizedError {
    case offline
    case missingKey
    case noAudio

    var errorDescription: String? {
        switch self {
        case .offline, .missingKey:
            "Rafe can't connect right now. Check your internet, then tap the mic to try again."
        case .noAudio:
            "Rafe couldn't start the microphone. Tap the mic to try again."
        }
    }
}

enum TalkToLogModels {
    static let candidates = [
        "gemini-live-2.5-flash-native-audio",
        "gemini-2.5-flash-native-audio-preview-09-2025",
        "gemini-2.0-flash-live-001"
    ]
}

@MainActor
final class TalkToLogSession {

    enum EndReason: Equatable {
        case userEnded
        case silence
        case maximumDuration
        case appMovedToBackground
        case failure
        case saved
    }

    struct Config {
        var companionVoice: Bool = TalkToLogSettings.companionVoiceEnabled
        var context = TalkToLogContext()
        var maximumDuration: TimeInterval = TalkToLogSettings.maximumSessionDuration
        var silenceTimeout: TimeInterval = TalkToLogSettings.silenceTimeout
        var isPro: Bool = false
    }

    typealias TransportFactory = (_ model: String) throws -> TalkToLogTransport

    private final class Connection {
        let id = UUID()
        let model: String
        let transport: TalkToLogTransport
        var receiveTask: Task<Void, Never>?
        var readyContinuation: CheckedContinuation<Bool, Never>?
        var ready = false
        var failure: Error?

        init(model: String, transport: TalkToLogTransport) {
            self.model = model
            self.transport = transport
        }
    }

    let store: TalkToLogDraftStore
    private(set) var config: Config
    private(set) var lastEndReason: EndReason?
    private(set) var activeModel: String?

    private let transportFactory: TransportFactory
    private let audio: TalkToLogAudioIO
    private let gate: TalkToLogGateHost
    private let requestMicrophone: () async -> Bool

    private var connections: [UUID: Connection] = [:]
    private var activeConnectionID: UUID?
    private var tickerTask: Task<Void, Never>?
    private var pausedSocketTask: Task<Void, Never>?
    private var audioSendTail: Task<Void, Never>?
    private var backgroundObserver: NSObjectProtocol?
    private var audioObservers: [NSObjectProtocol] = []
    private var setupFailures: [String: Error] = [:]
    private var modelsWithoutThinking: Set<String> = []

    private var isReady = false
    private var isStarted = false
    private var isEnded = false
    private var isPaused = false
    private var audioRunning = false
    private var didConsumeGate = false
    private var startedAt = Date()
    private var lastActivityAt = Date()
    private var lastSpeechAt: Date?
    private var quietSince: Date?
    private var thinkingSince: Date?
    private var captionBuffer = ""
    private var loudInputStreak = 0
    private var preRoll: [(data: Data, seconds: TimeInterval)] = []
    private var preRollSeconds: TimeInterval = 0

    private static let bytesPerSecondAt16kMonoPCM = 32_000.0
    private static let preRollDuration: TimeInterval = 4

    init(
        store: TalkToLogDraftStore,
        config: Config = Config(),
        transportFactory: @escaping TransportFactory = { _ in try TalkToLogSession.liveTransport() },
        audio: TalkToLogAudioIO = TalkToLogAudioEngine(),
        gate: TalkToLogGateHost? = nil,
        requestMicrophone: @escaping () async -> Bool = { await PermissionService.requestMicrophoneAccess() }
    ) {
        self.store = store
        self.config = config
        self.transportFactory = transportFactory
        self.audio = audio
        self.gate = gate ?? Gatekeeper.shared
        self.requestMicrophone = requestMicrophone
    }

    nonisolated static func liveTransport() throws -> TalkToLogTransport {
        guard let key = ApiKeyManager.shared.get(key: GeminiAIService.keyName),
              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TalkToLogSessionError.missingKey
        }
        guard let url = URL(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent") else {
            throw TalkToLogSessionError.offline
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        return TalkToLogWebSocketTransport(request: request)
    }

    static func live(modelContext: ModelContext, context: TalkToLogContext = TalkToLogContext()) -> TalkToLogSession {
        TalkToLogSession(
            store: TalkToLogDraftStore.live(modelContext: modelContext),
            config: Config(
                companionVoice: TalkToLogSettings.companionVoiceEnabled,
                context: context,
                isPro: Gatekeeper.shared.premium
            )
        )
    }

    // MARK: - Start and model selection

    @discardableResult
    func start() async -> Bool {
        guard !isStarted else { return false }
        guard await requestMicrophone() else {
            isStarted = true
            store.setPhase(.failed("Rafe needs the microphone to hear your meal. You can allow it in Settings."))
            return false
        }

        isStarted = true
        isEnded = false
        isPaused = false
        didConsumeGate = false
        store.begin()
        startedAt = .now
        lastActivityAt = .now
        observeBackgrounding()
        guard startAudio() else { return false }
        startTicker()

        guard await connectCandidates(), !isEnded else {
            if !isEnded { fail(with: TalkToLogSessionError.offline) }
            return false
        }
        RafeFeedback.haptic(.light())
        return true
    }

    private func candidateModels() -> [String] {
        if let discovered = TalkToLogSettings.cachedLiveModels() {
            return TalkToLogModels.candidates.filter { discovered.contains($0) }
        }
        if let key = ApiKeyManager.shared.get(key: GeminiAIService.keyName), !key.isEmpty {
            Task.detached(priority: .utility) {
                guard let discovered = await GeminiAIService.discoverLiveModels(apiKey: key) else { return }
                TalkToLogSettings.cacheLiveModels(discovered)
            }
        }
        return TalkToLogModels.candidates
    }

    private func connectCandidates() async -> Bool {
        let candidates = candidateModels()
        guard !candidates.isEmpty else { return false }
        let firstWave = Array(candidates.prefix(2))
        let connected = await withTaskGroup(of: Bool.self) { group in
            for model in firstWave {
                group.addTask { await self.attemptWithThinkingFallback(model: model) }
            }
            while let result = await group.next() {
                if result {
                    group.cancelAll()
                    return true
                }
            }
            return false
        }
        if connected { return true }
        for model in candidates.dropFirst(2) {
            if await attemptWithThinkingFallback(model: model) { return true }
        }
        return false
    }

    private func attemptWithThinkingFallback(model: String) async -> Bool {
        let usedThinking = !modelsWithoutThinking.contains(model)
        if await attempt(model: model, includeThinking: usedThinking) { return true }
        guard usedThinking,
              let error = setupFailures.removeValue(forKey: model),
              shouldRetryWithoutThinking(error),
              !modelsWithoutThinking.contains(model) else { return false }
        modelsWithoutThinking.insert(model)
        return await attempt(model: model, includeThinking: false)
    }

    private func attempt(model: String, includeThinking: Bool) async -> Bool {
        guard !isEnded else { return false }
        let transport: TalkToLogTransport
        do {
            transport = try transportFactory(model)
        } catch {
            setupFailures[model] = error
            return false
        }
        let connection = Connection(model: model, transport: transport)
        connections[connection.id] = connection
        connection.receiveTask = Task { @MainActor [weak self] in
            await self?.receiveMessages(for: connection.id)
        }

        guard let data = try? JSONSerialization.data(withJSONObject: setupMessage(model: model, includeThinking: includeThinking)) else {
            connection.failure = TalkToLogSessionError.offline
            closeConnection(connection.id)
            return false
        }
        do {
            try await transport.send(data)
        } catch {
            handleDisconnect(error, connectionID: connection.id)
        }

        let connected = await waitForReady(connection.id, timeout: 5)
        if !connected {
            if let failure = connection.failure { setupFailures[model] = failure }
            closeConnection(connection.id)
        }
        return connected
    }

    private func setupMessage(model: String, includeThinking: Bool = true) -> [String: Any] {
        var generationConfig: [String: Any] = [
            "responseModalities": ["AUDIO"],
            "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": "Aoede"]]]
        ]
        if includeThinking { generationConfig["thinkingConfig"] = ["thinkingBudget": 0] }
        return [
            "setup": [
                "model": "models/\(model)",
                "generationConfig": generationConfig,
                "realtimeInputConfig": [
                    "automaticActivityDetection": [
                        "disabled": false,
                        "startOfSpeechSensitivity": "START_SENSITIVITY_HIGH",
                        "endOfSpeechSensitivity": "END_SENSITIVITY_HIGH",
                        "prefixPaddingMs": 40,
                        "silenceDurationMs": 500
                    ],
                    "activityHandling": "START_OF_ACTIVITY_INTERRUPTS"
                ],
                "systemInstruction": [
                    "parts": [["text": TalkToLogInstructions.systemPrompt(
                        context: config.context,
                        companionVoice: config.companionVoice
                    )]]
                ],
                "tools": [["functionDeclarations": TalkToLogTools.declarations]],
                "outputAudioTranscription": [:]
            ]
        ]
    }

    private func shouldRetryWithoutThinking(_ error: Error) -> Bool {
        let message = error.localizedDescription.lowercased()
        let code = (error as NSError).code
        return code == 1007 || code == 1008
            || message.contains("1007") || message.contains("1008") || message.contains("thinking")
    }

    // MARK: - Audio and pre-roll

    @discardableResult
    private func startAudio() -> Bool {
        audio.onCapture = { [weak self] data in
            Task { @MainActor in self?.sendAudio(data) }
        }
        audio.onInputLevel = { [weak self] level in
            Task { @MainActor in self?.noteInputLevel(level) }
        }
        audio.onOutputLevel = { [weak self] level in
            Task { @MainActor in self?.store.setLevels(output: level) }
        }
        audio.setPlaybackEnabled(config.companionVoice)
        do {
            try audio.start()
            audioRunning = true
            store.setPhase(.listening)
            return true
        } catch {
            fail(with: TalkToLogSessionError.noAudio)
            return false
        }
    }

    private func sendAudio(_ data: Data) {
        guard !isEnded, !isPaused, !data.isEmpty else { return }
        guard isReady else {
            appendPreRoll(data)
            return
        }
        enqueueAudio(data)
    }

    private func appendPreRoll(_ data: Data) {
        let seconds = Double(data.count) / Self.bytesPerSecondAt16kMonoPCM
        preRoll.append((data, seconds))
        preRollSeconds += seconds
        while preRollSeconds > Self.preRollDuration, !preRoll.isEmpty {
            let excess = preRollSeconds - Self.preRollDuration
            if preRoll[0].seconds <= excess {
                preRollSeconds -= preRoll.removeFirst().seconds
            } else {
                let trimBytes = min(preRoll[0].data.count, Int((excess * Self.bytesPerSecondAt16kMonoPCM).rounded(.up)))
                preRoll[0].data.removeFirst(trimBytes - trimBytes % 2)
                preRoll[0].seconds = Double(preRoll[0].data.count) / Self.bytesPerSecondAt16kMonoPCM
                preRollSeconds = preRoll.reduce(0) { $0 + $1.seconds }
            }
        }
    }

    private func flushPreRoll() {
        guard !isPaused else {
            preRoll.removeAll()
            preRollSeconds = 0
            return
        }
        let buffered = preRoll.map(\.data)
        preRoll.removeAll()
        preRollSeconds = 0
        buffered.forEach(enqueueAudio)
    }

    private func enqueueAudio(_ data: Data) {
        let previous = audioSendTail
        audioSendTail = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled, !self.isEnded, !self.isPaused, self.isReady,
                  let connection = self.activeConnection else { return }
            let message: [String: Any] = [
                "realtimeInput": [
                    "audio": ["data": data.base64EncodedString(), "mimeType": "audio/pcm;rate=16000"]
                ]
            ]
            await self.send(message, over: connection)
        }
    }

    func noteInputLevel(_ level: Double) {
        store.setLevels(input: level)
        guard !isEnded, !isPaused else { return }
        let now = Date()
        if level > 0.06 {
            lastActivityAt = now
            lastSpeechAt = now
            quietSince = nil
            if store.phase == .thinking {
                thinkingSince = nil
                store.setPhase(.listening)
            }
        }

        if store.phase == .listening, let lastSpeechAt, now.timeIntervalSince(lastSpeechAt) <= 2 {
            if level < 0.04 {
                if quietSince == nil { quietSince = now }
                if let quietSince, now.timeIntervalSince(quietSince) >= 0.45 {
                    thinkingSince = now
                    store.setPhase(.thinking)
                }
            } else {
                quietSince = nil
            }
        }

        // Barge-in: she is speaking over the companion, so the companion stops.
        if level > 0.16, store.phase == .speaking {
            loudInputStreak += 1
            if loudInputStreak >= 2 {
                audio.interruptPlayback()
                store.setLevels(output: 0)
                store.setPhase(.listening)
                thinkingSince = nil
                loudInputStreak = 0
            }
        } else {
            loudInputStreak = 0
        }
    }

    // MARK: - Server messages

    private func receiveMessages(for connectionID: UUID) async {
        while !Task.isCancelled {
            guard let connection = connections[connectionID] else { return }
            do {
                let data = try await connection.transport.receive()
                guard !Task.isCancelled else { return }
                handleServerMessage(data, connectionID: connectionID)
            } catch {
                handleDisconnect(error, connectionID: connectionID)
                return
            }
        }
    }

    private func handleServerMessage(_ data: Data, connectionID: UUID) {
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else { return }
        if object["setupComplete"] != nil {
            guard let connection = connections[connectionID] else { return }
            connection.ready = true
            if activeConnectionID == nil {
                activeConnectionID = connectionID
                activeModel = connection.model
                isReady = true
                lastActivityAt = .now
                resolveReady(connectionID, true)
                closeLosingConnections(except: connectionID)
                flushPreRoll()
            } else if activeConnectionID == connectionID {
                resolveReady(connectionID, true)
            } else {
                closeConnection(connectionID)
            }
            return
        }
        guard activeConnectionID == connectionID else { return }
        if let content = object["serverContent"] as? [String: Any] {
            lastActivityAt = .now
            if store.phase == .thinking { thinkingSince = .now }
            handleServerContent(content)
            return
        }
        if let toolCall = object["toolCall"] as? [String: Any] {
            lastActivityAt = .now
            if store.phase != .speaking {
                thinkingSince = .now
                store.setPhase(.thinking)
            }
            handleToolCall(toolCall)
        }
    }

    private func handleServerContent(_ content: [String: Any]) {
        if content["interrupted"] as? Bool == true {
            audio.interruptPlayback()
            store.setLevels(output: 0)
            if store.phase == .speaking { store.setPhase(.listening) }
            captionBuffer = ""
        }

        // This is only the companion's output transcript. Input transcription is never enabled.
        if let transcription = content["outputTranscription"] as? [String: Any],
           let text = transcription["text"] as? String {
            captionBuffer += text
            store.setCaption(captionBuffer)
        }

        if let turn = content["modelTurn"] as? [String: Any],
           let parts = turn["parts"] as? [[String: Any]] {
            for part in parts {
                guard let inline = part["inlineData"] as? [String: Any],
                      let base64 = inline["data"] as? String,
                      let audioData = Data(base64Encoded: base64) else { continue }
                let rate = Self.sampleRate(from: inline["mimeType"] as? String) ?? 24_000
                if config.companionVoice {
                    audio.play(audioData, sampleRate: rate)
                    if store.phase != .speaking { store.setPhase(.speaking) }
                }
            }
        }

        if content["turnComplete"] as? Bool == true {
            captionBuffer = ""
            thinkingSince = nil
            lastSpeechAt = nil
            quietSince = nil
            if !isPaused { store.setPhase(.listening) }
            store.setLevels(output: 0)
        }
    }

    private func handleToolCall(_ toolCall: [String: Any]) {
        guard let calls = toolCall["functionCalls"] as? [[String: Any]] else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            for call in calls {
                let id = call["id"] as? String ?? UUID().uuidString
                let name = call["name"] as? String ?? ""
                let args = call["args"] as? [String: Any] ?? [:]
                let outcome = await TalkToLogTools.handle(
                    TalkToLogTools.Call(id: id, name: name, args: args),
                    in: self.store
                )
                let response = ["id": id, "name": name, "response": outcome.response]
                await self.send(TalkToLogTools.toolResponseMessage(functionResponses: [response]))
                if outcome.savedMeal { self.finishSaved() }
                if outcome.endsSession { return }
            }
        }
    }

    func sendText(_ text: String) {
        guard !isEnded, !isPaused, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.setClarification(nil)
        let message: [String: Any] = [
            "clientContent": [
                "turns": [["role": "user", "parts": [["text": text]]]],
                "turnComplete": true
            ]
        ]
        Task { @MainActor [weak self] in await self?.send(message) }
    }

    // MARK: - Saving and connection state

    func setCompanionVoice(_ enabled: Bool) {
        guard config.companionVoice != enabled else { return }
        config.companionVoice = enabled
        audio.setPlaybackEnabled(enabled)
        guard !enabled else { return }
        audio.interruptPlayback()
        store.setLevels(output: 0)
        if store.phase == .speaking { store.setPhase(.listening) }
    }

    func finishSaved() {
        guard !didConsumeGate else { return }
        didConsumeGate = true
        TalkToLogGate.consumeAfterSave(isPro: config.isPro, host: gate)
        store.setPhase(.saved)
        end(reason: .saved)
    }

    private func handleDisconnect(_ error: Error, connectionID: UUID) {
        guard let connection = connections[connectionID] else { return }
        connection.failure = error
        if !connection.ready {
            setupFailures[connection.model] = error
            resolveReady(connectionID, false)
            closeConnection(connectionID)
            return
        }
        let wasActive = activeConnectionID == connectionID
        closeConnection(connectionID)
        guard wasActive, !isEnded, !isPaused else { return }
        if store.hasItems {
            // Never throw away a plate because the network blinked: pause, keep the
            // items, and let her tap the mic to reconnect (or just tap Save).
            pause(reason: .failure, closeSocket: true, stopAudio: true)
            store.setCaption("Connection dropped. Your plate is safe. Tap the mic to keep going.")
        } else {
            fail(with: TalkToLogSessionError.offline)
        }
    }

    private func closeLosingConnections(except winnerID: UUID) {
        for id in Array(connections.keys) where id != winnerID {
            resolveReady(id, false)
            closeConnection(id)
        }
    }

    private func closeConnection(_ id: UUID) {
        guard let connection = connections.removeValue(forKey: id) else { return }
        connection.receiveTask?.cancel()
        connection.transport.close()
        resolveReady(connection, false)
        if activeConnectionID == id {
            activeConnectionID = nil
            activeModel = nil
            isReady = false
        }
    }

    private var activeConnection: Connection? {
        guard let activeConnectionID else { return nil }
        return connections[activeConnectionID]
    }

    // MARK: - Ticker, pause and resume

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, !Task.isCancelled else { return }
                self.tick()
            }
        }
    }

    func tick() {
        guard !isEnded, isStarted, !isPaused else { return }
        let now = Date()
        if store.phase == .thinking, let thinkingSince,
           now.timeIntervalSince(thinkingSince) > 4 {
            self.thinkingSince = nil
            store.setPhase(.listening)
        }
        guard now.timeIntervalSince(startedAt) >= config.maximumDuration else {
            if now.timeIntervalSince(lastActivityAt) >= config.silenceTimeout {
                if store.hasItems {
                    // Stop the mic too: no orange mic dot while nothing is listening.
                    pause(reason: .silence, closeSocket: false, stopAudio: true)
                } else {
                    end(reason: .silence)
                }
            }
            return
        }
        pause(reason: .maximumDuration, closeSocket: true, stopAudio: true)
    }

    func pause() {
        pause(reason: nil, closeSocket: false, stopAudio: true)
    }

    private func pause(reason: EndReason?, closeSocket: Bool, stopAudio: Bool) {
        guard !isEnded, isStarted, !isPaused else { return }
        isPaused = true
        if let reason { lastEndReason = reason }
        pausedSocketTask?.cancel()
        audioSendTail?.cancel()
        audioSendTail = nil
        preRoll.removeAll()
        preRollSeconds = 0
        audio.interruptPlayback()
        store.setLevels(input: 0, output: 0)
        store.pause()

        if stopAudio, audioRunning {
            audio.stop()
            audioRunning = false
        }

        if let connection = activeConnection {
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.send(["realtimeInput": ["audioStreamEnd": true]], over: connection)
                if closeSocket { self.closeAllConnections() }
            }
        } else if closeSocket {
            closeAllConnections()
        }

        if closeSocket { return }
        pausedSocketTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(TalkToLogSettings.pausedSocketGrace * 1_000_000_000))
            guard let self, !Task.isCancelled, self.isPaused else { return }
            self.closeAllConnections()
        }
    }

    func resume() async -> Bool {
        guard !isEnded, isStarted, isPaused else { return false }
        pausedSocketTask?.cancel()
        pausedSocketTask = nil
        isPaused = false
        startedAt = .now
        lastActivityAt = .now
        // Always restart audio: a route change (AirPods) or interruption can leave the
        // engine stopped even though we think it runs, which means a dead mic.
        if audioRunning {
            audio.stop()
            audioRunning = false
        }
        if !startAudio() {
            // startAudio() already ended the session with a clear message; don't
            // overwrite it with .paused (that left a mic button that did nothing).
            return false
        }
        if isReady, activeConnection != nil {
            store.resume()
            return true
        }
        guard await connectCandidates(), !isEnded else {
            isPaused = true
            store.pause()
            return false
        }
        // The new connection has no memory of the plate. Tell it what is already there,
        // with ids, and say plainly not to add it again. The store also ignores any
        // addItem for these foods for a short while (replay guard).
        let foods = store.items.map { item in
            let label = item.portion.map { "\(item.name) (\($0))" } ?? item.name
            return "id \(item.id.uuidString): \(label)"
        }
        if !foods.isEmpty {
            store.beginReplayGuard()
            let text = "Already on her plate (do NOT call addItem for these; use updateItem or removeItem with the id if she changes them): "
                + foods.joined(separator: "; ")
                + ". Only add foods she mentions from now on."
            let message: [String: Any] = [
                "clientContent": [
                    "turns": [["role": "user", "parts": [["text": text]]]],
                    "turnComplete": false
                ]
            ]
            await send(message)
        }
        store.setCaption("")
        store.resume()
        return true
    }

    func sendTextAndResume(_ text: String) async {
        guard await resume() else { return }
        sendText(text)
    }

    private func closeAllConnections() {
        for id in Array(connections.keys) { closeConnection(id) }
        isReady = false
    }

    // MARK: - End and lifecycle

    func end(reason: EndReason = .userEnded, message: String? = nil) {
        guard !isEnded else { return }
        isEnded = true
        isPaused = false
        lastEndReason = reason
        tickerTask?.cancel(); tickerTask = nil
        pausedSocketTask?.cancel(); pausedSocketTask = nil
        audioSendTail?.cancel(); audioSendTail = nil
        closeAllConnections()
        audio.stop()
        audioRunning = false
        preRoll.removeAll()
        preRollSeconds = 0

        if let backgroundObserver {
            NotificationCenter.default.removeObserver(backgroundObserver)
            self.backgroundObserver = nil
        }
        audioObservers.forEach { NotificationCenter.default.removeObserver($0) }
        audioObservers.removeAll()
        audio.onCapture = nil
        audio.onInputLevel = nil
        audio.onOutputLevel = nil

        switch reason {
        case .failure:
            store.setPhase(.failed(message ?? TalkToLogSessionError.offline.localizedDescription))
        case .saved:
            store.setPhase(.saved)
        default:
            if store.phase != .saved { store.setPhase(.idle) }
        }
        store.setLevels(input: 0, output: 0)
    }

    private func fail(with error: Error) {
        let message = (error as? LocalizedError)?.errorDescription
            ?? TalkToLogSessionError.offline.localizedDescription
        end(reason: .failure, message: message)
    }

    private func observeBackgrounding() {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        audioObservers.forEach { NotificationCenter.default.removeObserver($0) }
        audioObservers.removeAll()
        // A phone call or Siri stops the audio engine behind our back. Pause and stop
        // audio so the next mic tap restarts it cleanly.
        let center = NotificationCenter.default
        audioObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor in
                self?.pause(reason: .appMovedToBackground, closeSocket: false, stopAudio: true)
            }
        })
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.pause(reason: .appMovedToBackground, closeSocket: true, stopAudio: true)
            }
        }
    }

    // MARK: - Send plumbing

    private func send(_ message: [String: Any]) async {
        guard let connection = activeConnection else { return }
        await send(message, over: connection)
    }

    private func send(_ message: [String: Any], over connection: Connection) async {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        try? await connection.transport.send(data)
    }

    private func waitForReady(_ id: UUID, timeout: TimeInterval) async -> Bool {
        guard let connection = connections[id], !isEnded else { return false }
        if connection.ready, activeConnectionID == id { return true }
        return await withCheckedContinuation { continuation in
            guard let current = connections[id] else {
                continuation.resume(returning: false)
                return
            }
            current.readyContinuation = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(timeout, 0.1) * 1_000_000_000))
                guard let self, let current = self.connections[id], !current.ready else { return }
                self.resolveReady(id, false)
                self.closeConnection(id)
            }
        }
    }

    private func resolveReady(_ id: UUID, _ value: Bool) {
        guard let connection = connections[id] else { return }
        resolveReady(connection, value)
    }

    private func resolveReady(_ connection: Connection, _ value: Bool) {
        guard let continuation = connection.readyContinuation else { return }
        connection.readyContinuation = nil
        continuation.resume(returning: value)
    }

    static func sampleRate(from mimeType: String?) -> Double? {
        guard let mimeType, let range = mimeType.range(of: "rate=") else { return nil }
        let digits = mimeType[range.upperBound...].prefix { $0.isNumber }
        return Double(digits)
    }
}
