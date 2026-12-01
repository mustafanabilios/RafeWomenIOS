//
//  InsightsIntroPolicy.swift
//  RafeWomen
//
//  Whether the deck's opening sequence plays. Pure: the caller injects
//  the defaults store (tests use an ephemeral suite) and every input the
//  decision needs. Deliberately NOT in SyncedPreferences — a watched
//  intro on one device is not a reason to skip it on another.
//

import Foundation
#if DEBUG
import os
#endif

enum InsightsIntroMode: Equatable {
    /// The real sequence, with camera movement.
    case full
    /// Reduce Motion: the same beats as a short crossfade.
    case short
    /// No intro at all.
    case none

    var diagnosticName: String {
        switch self {
        case .full: "full"
        case .short: "short"
        case .none: "none"
        }
    }
}

enum InsightsIntroPolicy {

    static let seenKey = "rafe.insightsDeck.introSeen.v1"

    /// - Parameters:
    ///   - reduceMotion: `.short` instead of `.full`.
    ///   - openedFromNotification: a tap on the bloom notification goes
    ///     straight to the card it was about. It neither plays nor spends
    ///     the intro.
    ///   - defaults: the store holding `seenKey`.
    static func shouldPlay(
        reduceMotion: Bool,
        openedFromNotification: Bool,
        defaults: UserDefaults
    ) -> InsightsIntroMode {
        guard !openedFromNotification else { return .none }
        guard !hasSeen(defaults: defaults) else { return .none }
        return reduceMotion ? .short : .full
    }

    static func hasSeen(defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: seenKey)
    }

    static func markSeen(defaults: UserDefaults) {
        defaults.set(true, forKey: seenKey)
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: seenKey)
    }
}

#if DEBUG
enum InsightsIntroDiagnostics {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "RafeWomen",
        category: "InsightsIntro"
    )

    static func decision(
        resolved: Bool,
        premium: Bool,
        seen: Bool,
        notification: Bool,
        reduceMotion: Bool,
        mode: InsightsIntroMode,
        videoPresent: Bool,
        replay: Bool = false
    ) {
        let video = videoPresent ? "present" : "missing"
        logger.info("InsightsIntro decision: resolved=\(resolved, privacy: .public) premium=\(premium, privacy: .public) seen=\(seen, privacy: .public) notif=\(notification, privacy: .public) reduceMotion=\(reduceMotion, privacy: .public) mode=\(mode.diagnosticName, privacy: .public) video=\(video, privacy: .public) replay=\(replay, privacy: .public)")
    }

    static func wallPath(_ path: String) {
        logger.info("InsightsIntro wall path: \(path, privacy: .public)")
    }
}
#endif
