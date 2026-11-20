//
//  TalkToLogAudio.swift
//  RafeWomen
//
//  Microphone capture and companion playback for a live session. Audio is
//  streamed only: nothing here writes a file, a transcript or a photo. The
//  protocol exists so the session can be exercised without a microphone.
//

import AVFoundation
import Foundation

enum TalkToLogAudioError: LocalizedError {
    case noInput

    var errorDescription: String? {
        switch self {
        case .noInput:
            return "Rafe couldn't find a microphone to listen with."
        }
    }
}

/// What the session needs from the device's audio.
protocol TalkToLogAudioIO: AnyObject {
    /// 16 kHz mono little-endian PCM, ready to stream.
    var onCapture: ((Data) -> Void)? { get set }
    /// 0…1, for the orb. Never a transcript.
    var onInputLevel: ((Double) -> Void)? { get set }
    var onOutputLevel: ((Double) -> Void)? { get set }

    func start() throws
    func play(_ pcm16: Data, sampleRate: Double)
    func setPlaybackEnabled(_ enabled: Bool)
    /// Stops the companion mid-sentence so she can be heard (barge-in).
    func interruptPlayback()
    func stop()
}

final class TalkToLogAudioEngine: TalkToLogAudioIO {

    var onCapture: ((Data) -> Void)?
    var onInputLevel: ((Double) -> Void)?
    var onOutputLevel: ((Double) -> Void)?

    /// The rate the live API speaks at, and the rate the mic is sent at.
    private static let playbackRate: Double = 24_000
    private static let captureRate: Double = 16_000

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()

    private let captureFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16,
        sampleRate: TalkToLogAudioEngine.captureRate,
        channels: 1,
        interleaved: true
    )!
    private let playbackFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16,
        sampleRate: TalkToLogAudioEngine.playbackRate,
        channels: 1,
        interleaved: true
    )!

    private var captureConverter: AVAudioConverter?
    private var playbackConverter: AVAudioConverter?
    private var playerAttached = false
    private var tapInstalled = false
    private var isRunning = false
    private var playbackEnabled = true

    // MARK: - Lifecycle

    func start() throws {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.defaultToSpeaker, .allowBluetoothHFP]
        )
        try session.setActive(true)

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw TalkToLogAudioError.noInput
        }
        captureConverter = AVAudioConverter(from: inputFormat, to: captureFormat)

        if !playerAttached {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: playbackFormat)
            playerAttached = true
        }

        if !tapInstalled {
            input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
                self?.capture(buffer)
            }
            tapInstalled = true
        }

        engine.prepare()
        try engine.start()
        player.play()
        isRunning = true
    }

    func stop() {
        guard isRunning || tapInstalled || playerAttached else { return }
        isRunning = false
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if playerAttached {
            player.stop()
        }
        engine.stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Capture (audio thread)

    private func capture(_ buffer: AVAudioPCMBuffer) {
        guard let converter = captureConverter, isRunning else { return }
        let ratio = captureFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1
        guard let converted = AVAudioPCMBuffer(pcmFormat: captureFormat, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil,
              converted.frameLength > 0,
              let samples = converted.int16ChannelData?[0] else { return }

        let frames = Int(converted.frameLength)
        let data = Data(bytes: samples, count: frames * MemoryLayout<Int16>.size)
        var sum: Double = 0
        for index in 0..<frames {
            let sample = Double(samples[index]) / 32_768
            sum += sample * sample
        }
        let level = min(1, (sum / Double(max(frames, 1))).squareRoot() * 6)

        onCapture?(data)
        onInputLevel?(level)
    }

    // MARK: - Playback

    func play(_ pcm16: Data, sampleRate: Double) {
        guard playbackEnabled, isRunning, !pcm16.isEmpty else { return }
        publishOutputLevel(pcm16)

        let data: Data
        let format: AVAudioFormat
        if abs(sampleRate - Self.playbackRate) < 1 {
            data = pcm16
            format = playbackFormat
        } else if let converted = convert(pcm16, from: sampleRate, to: Self.playbackRate, format: playbackFormat) {
            data = converted
            format = playbackFormat
        } else {
            return
        }

        guard let buffer = buffer(from: data, format: format) else { return }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }

    func setPlaybackEnabled(_ enabled: Bool) {
        playbackEnabled = enabled
        if !enabled, playerAttached {
            player.stop()
        }
    }

    func interruptPlayback() {
        guard playerAttached else { return }
        player.stop()
        if isRunning { player.play() }
        onOutputLevel?(0)
    }

    // MARK: - Helpers

    private func buffer(from data: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(data.count / MemoryLayout<Int16>.size)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        guard let destination = buffer.int16ChannelData?[0] else { return nil }
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            destination.update(from: base.assumingMemoryBound(to: Int16.self), count: Int(frames))
        }
        return buffer
    }

    private func convert(_ data: Data, from sourceRate: Double, to targetRate: Double, format: AVAudioFormat) -> Data? {
        guard let sourceFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: sourceRate,
            channels: 1,
            interleaved: true
        ), let source = buffer(from: data, format: sourceFormat) else { return nil }

        if playbackConverter == nil || playbackConverter?.inputFormat.sampleRate != sourceRate {
            playbackConverter = AVAudioConverter(from: sourceFormat, to: format)
        }
        guard let converter = playbackConverter else { return nil }

        let ratio = targetRate / sourceRate
        let capacity = AVAudioFrameCount(Double(source.frameLength) * ratio) + 1
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }

        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return source
        }
        guard error == nil,
              converted.frameLength > 0,
              let samples = converted.int16ChannelData?[0] else { return nil }
        return Data(bytes: samples, count: Int(converted.frameLength) * MemoryLayout<Int16>.size)
    }

    private func publishOutputLevel(_ data: Data) {
        let count = data.count / MemoryLayout<Int16>.size
        guard count > 0 else { return }
        var sum: Double = 0
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            let samples = base.assumingMemoryBound(to: Int16.self)
            for index in 0..<count {
                let sample = Double(samples[index]) / 32_768
                sum += sample * sample
            }
        }
        onOutputLevel?(min(1, (sum / Double(count)).squareRoot() * 6))
    }
}
