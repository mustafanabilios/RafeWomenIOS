//
//  AmbientClock.swift
//  RafeWomen
//
//  One shared clock for the deck's ambient motion (RULES B4). When the
//  deck does not allow movement it hands the content a fixed time, so the
//  card renders its resting frame with no timeline and no CPU cost.
//

import SwiftUI

struct AmbientClock<Content: View>: View {
    private let isActive: Bool
    private let content: (TimeInterval) -> Content

    init(isActive: Bool, @ViewBuilder content: @escaping (TimeInterval) -> Content) {
        self.isActive = isActive
        self.content = content
    }

    var body: some View {
        if isActive {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { context in
                content(context.date.timeIntervalSinceReferenceDate)
            }
        } else {
            content(0)
        }
    }
}

/// Measures one ambient phase 0...1 from the clock's time, so every card
/// breathes at the same calm rate.
enum AmbientPhase {
    static let period: Double = 6

    static func value(time: TimeInterval) -> Double {
        guard time.isFinite else { return 0 }
        let wrapped = time.truncatingRemainder(dividingBy: period)
        return (wrapped < 0 ? wrapped + period : wrapped) / period
    }

    /// 0...1 with a slow sine, for breathing and twinkling.
    static func breath(time: TimeInterval) -> Double {
        (sin(value(time: time) * 2 * .pi) + 1) / 2
    }
}
