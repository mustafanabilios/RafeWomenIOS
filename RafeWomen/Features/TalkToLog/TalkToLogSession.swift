//
//  TalkToLogSession.swift
//  RafeWomen
//
//  One live conversation with the companion. A Gemini Live session carries
//  her voice up and the companion's voice down; tools land on the draft
//  store; nothing is ever transcribed for her, stored, or written to disk.
//
//  Cost guardrails: about two minutes per session, and it ends itself after
//  a stretch of quiet. Closing without confirmMeal saves nothing and spends
//  no free try.
//

import Foundation
import SwiftData
import SwiftUI
import UIKit

enum TalkToLogSessionError: LocalizedError {
    case offline
    case missingKey
    case noAudio

    var errorDescription: String? {
        switch self {
        case .offline, .missingKey:
            return "I can't hear you right now. Try again in a moment, or type the meal instead."
        case .noAudio:
            return "Rafe couldn't start listening. Try again, or type the meal instead."
        }
    }
}

enum TalkToLogModels {
    /// The one place the live model is named. Native-audio models stream
    /// speech both ways; the Live model is kept as a fallback.
    static let candidates = [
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

    typealias TransportFactory = () throws -> TalkToLogTransport

    let store: TalkToLogDraftStore
    private(set) var config: Config
    private(set) var lastEndReason: EndReason?

    private let transportFactory: TransportFactory
    private let audio: TalkToLogAudioIO
    private let gate: TalkToLogGateHost
    private let requestMicrophone: () async -> Bool

    private var transport: TalkToLogTransport?
    private var receiveTask: Task<Void, Never>?
    private var tickerTask: Task<Void, Never>?
    private var readyContinuation: CheckedContinuation<Bool, Never>?
    private var backgroundObserver: NSObjectProtocol?

    private var isReady = false
    private var isStarted = false
    private var isEnded = false
    private var startedAt = Date()
    private var lastActivityAt = Date()
    private var captionBuffer = ""
    private var loudInputStreak = 0

    init(
        store: TalkToLogDraftStore,
        config: Config = Config(),
        transportFactory: @escaping TransportFactory = TalkToLogSession.liveTransport,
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

    /// The shipping session: key from the Keychain, read at the last
    /// possible moment and never logged.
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
        let isPro = Gatekeeper.shared.premium
        return TalkToLogSession(
            store: TalkToLogDraftStore.live(modelContext: modelContext),
            config: Config(
                companionVoice: TalkToLogSettings.companionVoiceEnabled,
                context: context,
                isPro: isPro
            )
        )
    }

    // MARK: - Start

    /// The microphone is asked for here, the moment she opens Talk, so no
    /// caller can stream without it. AI consent is the sheet's gate: it is
    /// shown before this runs, and once granted it is never asked again.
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
        store.begin()
        startedAt = .now
        lastActivityAt = .now
        observeBackgrounding()

        for model in TalkToLogModels.candidates {
            if isEnded { return false }
            if await attempt(model: model) {
                startAudio()
                guard !isEnded else { return false }
                startTicker()
                store.setPhase(.listening)
                RafeFeedback.haptic(.light())
                return true
            }
        }
        fail(with: TalkToLogSessionError.offline)
        return false
    }

    private func attempt(model: String) async -> Bool {
        guard !isEnded else { return false }
        do {
            transport = try transportFactory()
        } catch {
            return false
        }
        guard transport != nil else { return false }

        isReady = false
        startReceiving()
        await send(setupMessage(model: model))

        let connected = await waitForReady(timeout: 9)
        guard connected else {
            teardownTransport()
            return false
        }
        return true
    }

    private func setupMessage(model: String) -> [String: Any] {
        [
            "setup": [
                "model": "models/\(model)",
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": [
                        "voiceConfig": ["prebuiltVoiceConfig": ["voiceName": "Aoede"]]
                    ]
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

    // MARK: - Audio

    private func startAudio() {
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
        } catch {
            fail(with: TalkToLogSessionError.noAudio)
        }
    }

    private func sendAudio(_ data: Data) {
        guard isReady, !isEnded, !data.isEmpty else { return }
        let message: [String: Any] = [
            "realtimeInput": [
                "audio": [
                    "data": data.base64EncodedString(),
                    "mimeType": "audio/pcm;rate=16000"
                ]
            ]
        ]
        Task { [weak self] in await self?.send(message) }
    }

    /// Internal so the harness can drive the orb and barge-in without a mic.
    func noteInputLevel(_ level: Double) {
        store.setLevels(input: level)
        guard !isEnded else { return }

        if level > 0.06 {
            lastActivityAt = .now
        }

        // Barge-in: she is speaking over the companion, so the companion stops.
        if level > 0.16, store.phase == .speaking {
            loudInputStreak += 1
            if loudInputStreak >= 2 {
                audio.interruptPlayback()
                store.setLevels(output: 0)
                store.setPhase(.listening)
                loudInputStreak = 0
            }
        } else {
            loudInputStreak = 0
        }
    }

    // MARK: - Server messages

    private func startReceiving() {
        receiveTask?.cancel()
        receiveTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let transport = self.transport else { return }
                do {
                    let data = try await transport.receive()
                    guard !Task.isCancelled else { return }
                    self.handleServerMessage(data)
                } catch {
                    self.handleDisconnect(error)
                    return
                }
            }
        }
    }

    private func handleServerMessage(_ data: Data) {
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else { return }

        if object["setupComplete"] != nil {
            isReady = true
            lastActivityAt = .now
            resolveReady(true)
            return
        }
        if let content = object["serverContent"] as? [String: Any] {
            handleServerContent(content)
            return
        }
        if let toolCall = object["toolCall"] as? [String: Any] {
            handleToolCall(toolCall)
        }
    }

    private func handleServerContent(_ content: [String: Any]) {
        lastActivityAt = .now

        if content["interrupted"] as? Bool == true {
            audio.interruptPlayback()
            store.setLevels(output: 0)
            if store.phase == .speaking { store.setPhase(.listening) }
            captionBuffer = ""
        }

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
                audio.play(audioData, sampleRate: rate)
                if config.companionVoice, store.phase != .speaking {
                    store.setPhase(.speaking)
                }
            }
        }

        if content["turnComplete"] as? Bool == true {
            captionBuffer = ""
            if store.phase == .speaking { store.setPhase(.listening) }
            store.setLevels(output: 0)
        }
    }

    private func handleToolCall(_ toolCall: [String: Any]) {
        guard let calls = toolCall["functionCalls"] as? [[String: Any]] else { return }
        lastActivityAt = .now

        var responses: [[String: Any]] = []
        var savedMeal = false
        for call in calls {
            let id = call["id"] as? String ?? UUID().uuidString
            let name = call["name"] as? String ?? ""
            let args = call["args"] as? [String: Any] ?? [:]
            let outcome = TalkToLogTools.handle(
                TalkToLogTools.Call(id: id, name: name, args: args),
                in: store
            )
            responses.append(["id": id, "name": name, "response": outcome.response])
            if outcome.savedMeal { savedMeal = true }
        }

        let message = TalkToLogTools.toolResponseMessage(functionResponses: responses)
        Task { @MainActor [weak self] in
            await self?.send(message)
            guard let self else { return }
            if savedMeal { self.finishSaved() }
        }
    }

    private func finishSaved() {
        RafeFeedback.moment(.light(0.8), .save)
        TalkToLogGate.consumeAfterSave(isPro: config.isPro, host: gate)
        store.setPhase(.saved)
        end(reason: .saved)
    }

    private func handleDisconnect(_ error: Error) {
        guard !isEnded else { return }
        if !isReady {
            // The socket never reached setupComplete: let the model ladder
            // try the next candidate instead of waiting out the timeout.
            transport?.close()
            transport = nil
            resolveReady(false)
            return
        }
        fail(with: TalkToLogSessionError.offline)
    }

    // MARK: - Ticker

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self, !Task.isCancelled else { return }
                self.tick()
            }
        }
    }

    /// Internal so the harness can prove the two limits without waiting.
    func tick() {
        guard !isEnded, isStarted else { return }
        let now = Date()
        if now.timeIntervalSince(startedAt) >= config.maximumDuration {
            end(reason: .maximumDuration)
            return
        }
        if now.timeIntervalSince(lastActivityAt) >= config.silenceTimeout {
            end(reason: .silence)
        }
    }

    // MARK: - End

    func end(reason: EndReason = .userEnded, message: String? = nil) {
        guard !isEnded else { return }
        isEnded = true
        lastEndReason = reason

        tickerTask?.cancel(); tickerTask = nil
        receiveTask?.cancel(); receiveTask = nil
        resolveReady(false)
        audio.stop()
        transport?.close(); transport = nil
        isReady = false

        if let backgroundObserver {
            NotificationCenter.default.removeObserver(backgroundObserver)
            self.backgroundObserver = nil
        }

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

    private func teardownTransport() {
        receiveTask?.cancel(); receiveTask = nil
        transport?.close(); transport = nil
        isReady = false
        resolveReady(false)
    }

    private func observeBackgrounding() {
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.end(reason: .appMovedToBackground) }
        }
    }

    // MARK: - Plumbing

    private func send(_ message: [String: Any]) async {
        guard let transport,
              let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        try? await transport.send(data)
    }

    private func waitForReady(timeout: TimeInterval) async -> Bool {
        if isReady { return true }
        guard transport != nil, !isEnded else { return false }
        return await withCheckedContinuation { continuation in
            readyContinuation = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(timeout, 0.1) * 1_000_000_000))
                self?.resolveReady(false)
            }
        }
    }

    private func resolveReady(_ value: Bool) {
        guard let continuation = readyContinuation else { return }
        readyContinuation = nil
        continuation.resume(returning: value)
    }

    static func sampleRate(from mimeType: String?) -> Double? {
        guard let mimeType, let range = mimeType.range(of: "rate=") else { return nil }
        let digits = mimeType[range.upperBound...].prefix { $0.isNumber }
        return Double(digits)
    }
}
