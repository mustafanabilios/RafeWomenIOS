import UIKit
import AVFoundation
import QuartzCore

/// One place for Rafe's haptics and sounds. Calls are cheap, main-actor,
/// throttled, and respect the "Haptics & sounds" switch.
@MainActor
final class RafeFeedback {
    static let shared = RafeFeedback()
    static let enabledKey = "rafe.feedback.enabled"

    enum Haptic: Equatable {
        case selection
        case soft(CGFloat = 1), light(CGFloat = 1), medium(CGFloat = 1), rigid(CGFloat = 1)
        case success, warning, error
    }

    enum Sound: String, CaseIterable, Sendable {
        case save = "rafe_save"
        case waterGoal = "rafe_water_goal"
        case bloom = "rafe_bloom"
    }

    private enum HapticKind: Hashable {
        case selection, soft, light, medium, rigid, success, warning, error
    }

    private struct PreparedPlayers: @unchecked Sendable {
        let values: [Sound: AVAudioPlayer]
    }

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    private lazy var selectionGenerator = UISelectionFeedbackGenerator()
    private lazy var softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private lazy var lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private lazy var mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private lazy var rigidGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private lazy var notificationGenerator = UINotificationFeedbackGenerator()

    private var lastHapticTimes: [HapticKind: CFTimeInterval] = [:]
    private var players: [Sound: AVAudioPlayer] = [:]
    private var audioSessionConfigured = false
    private var warmUpStarted = false

    private init() {}

    static func haptic(_ h: Haptic) { shared.fire(h) }
    static func play(_ s: Sound) { shared.playSound(s) }
    static func moment(_ h: Haptic, _ s: Sound) { shared.fire(h); shared.playSound(s) }

    /// The haptic always fires; the sound plays at most once per calendar day per key.
    static func celebrate(_ s: Sound, key: String, haptic: Haptic = .success) {
        shared.fire(haptic)
        let day = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        let defaultsKey = "rafe.feedback.once.\(key)"
        guard UserDefaults.standard.double(forKey: defaultsKey) != day else { return }
        UserDefaults.standard.set(day, forKey: defaultsKey)
        shared.playSound(s)
    }

    /// Prepare generators immediately and preload audio away from the launch path.
    static func warmUp() {
        let manager = shared
        guard !manager.warmUpStarted else { return }
        manager.warmUpStarted = true
        manager.prepareGenerators()
        let sounds = Sound.allCases
        Task.detached(priority: .utility) {
            var prepared: [Sound: AVAudioPlayer] = [:]
            for sound in sounds {
                guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "caf"),
                      let player = try? AVAudioPlayer(contentsOf: url) else { continue }
                player.volume = 0.7
                player.prepareToPlay()
                prepared[sound] = player
            }
            await manager.install(PreparedPlayers(values: prepared))
        }
    }

    private func prepareGenerators() {
        selectionGenerator.prepare()
        softGenerator.prepare()
        lightGenerator.prepare()
        mediumGenerator.prepare()
        rigidGenerator.prepare()
        notificationGenerator.prepare()
    }

    private func install(_ prepared: PreparedPlayers) {
        players = prepared.values
    }

    private func fire(_ haptic: Haptic) {
        guard Self.isEnabled else { return }
        let kind = kind(of: haptic)
        let now = CACurrentMediaTime()
        let minimumInterval: CFTimeInterval = kind == .selection ? 0.08 : 0.05
        if let lastTime = lastHapticTimes[kind], now - lastTime < minimumInterval { return }
        lastHapticTimes[kind] = now

        switch haptic {
        case .selection:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        case .soft(let intensity):
            softGenerator.impactOccurred(intensity: min(max(intensity, 0), 1))
            softGenerator.prepare()
        case .light(let intensity):
            lightGenerator.impactOccurred(intensity: min(max(intensity, 0), 1))
            lightGenerator.prepare()
        case .medium(let intensity):
            mediumGenerator.impactOccurred(intensity: min(max(intensity, 0), 1))
            mediumGenerator.prepare()
        case .rigid(let intensity):
            rigidGenerator.impactOccurred(intensity: min(max(intensity, 0), 1))
            rigidGenerator.prepare()
        case .success:
            notificationGenerator.notificationOccurred(.success)
            notificationGenerator.prepare()
        case .warning:
            notificationGenerator.notificationOccurred(.warning)
            notificationGenerator.prepare()
        case .error:
            notificationGenerator.notificationOccurred(.error)
            notificationGenerator.prepare()
        }
    }

    private func kind(of haptic: Haptic) -> HapticKind {
        switch haptic {
        case .selection: .selection
        case .soft: .soft
        case .light: .light
        case .medium: .medium
        case .rigid: .rigid
        case .success: .success
        case .warning: .warning
        case .error: .error
        }
    }

    private func playSound(_ sound: Sound) {
        guard Self.isEnabled,
              UIApplication.shared.applicationState == .active,
              let player = players[sound] else { return }
        configureAudioSessionIfNeeded()
        player.volume = UIAccessibility.isVoiceOverRunning ? 0.35 : 0.7
        if player.isPlaying { player.currentTime = 0 }
        player.play()
    }

    private func configureAudioSessionIfNeeded() {
        guard !audioSessionConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        audioSessionConfigured = true
    }
}
