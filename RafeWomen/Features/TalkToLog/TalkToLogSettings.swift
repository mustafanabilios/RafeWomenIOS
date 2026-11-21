//
//  TalkToLogSettings.swift
//  RafeWomen
//
//  The small persisted surface of Talk to log: the companion voice switch,
//  the hold-tip counter, and the session limits. Everything lives under
//  `rafe.talk.*` so it can never collide with the seed, growth or gate keys.
//

import Foundation

enum TalkToLogSettings {

    static let companionVoiceKey = "rafe.talk.companionVoice"
    static let holdTipKey = "rafe.talk.holdTipRemaining"
    static let sawFirstSessionKey = "rafe.talk.sawFirstSession"
    static let liveModelsKey = "rafe.talk.liveModels"
    private static let liveModelsCacheDuration: TimeInterval = 24 * 60 * 60

    /// The session is a conversation, not a background recorder.
    static let maximumSessionDuration: TimeInterval = 180
    static let pausedSocketGrace: TimeInterval = 60
    /// Quiet for this long and the session ends on its own.
    static let silenceTimeout: TimeInterval = 13
    /// The hold tip speaks up for the first few sessions, then rests.
    static let startingHoldTips = 3

    private static var defaults: UserDefaults { .standard }

    static func cachedLiveModels(now: Date = .now) -> [String]? {
        guard let entry = defaults.dictionary(forKey: liveModelsKey),
              let savedAt = entry["savedAt"] as? Date,
              now.timeIntervalSince(savedAt) < liveModelsCacheDuration,
              let models = entry["models"] as? [String] else { return nil }
        return models
    }

    static func cacheLiveModels(_ models: [String], at date: Date = .now) {
        defaults.set(["models": models, "savedAt": date], forKey: liveModelsKey)
    }

    /// On by default: the companion speaks until she turns it off.
    static var companionVoiceEnabled: Bool {
        get {
            guard defaults.object(forKey: companionVoiceKey) != nil else { return true }
            return defaults.bool(forKey: companionVoiceKey)
        }
        set { defaults.set(newValue, forKey: companionVoiceKey) }
    }

    static var holdTipsRemaining: Int {
        get {
            guard defaults.object(forKey: holdTipKey) != nil else { return startingHoldTips }
            return max(0, defaults.integer(forKey: holdTipKey))
        }
        set { defaults.set(max(0, newValue), forKey: holdTipKey) }
    }

    /// Retires one hold tip. Silence after the third, like the app's other whispers.
    static func consumeHoldTip() {
        let remaining = holdTipsRemaining
        guard remaining > 0 else { return }
        holdTipsRemaining = remaining - 1
    }
}
