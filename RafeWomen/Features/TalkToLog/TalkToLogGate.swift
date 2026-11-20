//
//  TalkToLogGate.swift
//  RafeWomen
//
//  The voice gate. Talk to log shares the camera and barcode allowance and
//  their GateLeaf card, but spends a try at a deliberate moment: only when
//  a meal is actually saved. Opening, cancelling and a failed session are
//  always free.
//

import Foundation

/// The three gate calls this feature needs, so a test can watch them.
@MainActor
protocol TalkToLogGateHost: AnyObject {
    func state(_ id: GateID) -> GateState
    func consume(_ id: GateID) -> Bool
    func requestGate(_ id: GateID)
}

extension Gatekeeper: TalkToLogGateHost {}

@MainActor
enum TalkToLogGate {

    /// Call when she opens Talk. Opening never consumes a try; a locked gate
    /// pulls the voice card and starts nothing.
    static func open() -> Bool {
        open(host: Gatekeeper.shared)
    }

    static func open(host: TalkToLogGateHost) -> Bool {
        if host.state(.voice) == .locked {
            host.requestGate(.voice)
            return false
        }
        return true
    }

    /// Call once a meal is stored. Pro never spends a try, and neither does
    /// a session that ended without saving.
    static func consumeAfterSave(isPro: Bool) {
        consumeAfterSave(isPro: isPro, host: Gatekeeper.shared)
    }

    static func consumeAfterSave(isPro: Bool, host: TalkToLogGateHost) {
        guard !isPro else { return }
        _ = host.consume(.voice)
    }

    /// What the sheet shows beside the microphone, or nil for Pro.
    static func freeLogsLeft() -> Int? {
        freeLogsLeft(host: Gatekeeper.shared)
    }

    static func freeLogsLeft(host: TalkToLogGateHost) -> Int? {
        if case .tasteLeft(let left) = host.state(.voice) { return left }
        return nil
    }

    /// The copy lives in GateSpec so every gate reads the same way.
    static var spec: GateSpec { GateSpec.spec(.voice) }
}
