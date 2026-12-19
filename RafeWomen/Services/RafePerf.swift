import Foundation
import os

/// Lightweight Instruments signposts for repeatable app-flow measurements.
enum RafePerf {
    private static let log = OSLog(
        subsystem: Bundle.main.bundleIdentifier ?? "RafeWomen",
        category: .pointsOfInterest
    )

    static func begin(_ name: StaticString) -> OSSignpostID {
        let id = OSSignpostID(log: log)
        os_signpost(.begin, log: log, name: name, signpostID: id)
        // The smoothness meter (TestFlight) learns what the main thread was
        // busy with; it ignores this when it is off.
        if Thread.isMainThread { HitchMeter.shared.workBegan(id: id.rawValue, name: "\(name)") }
        return id
    }

    static func end(_ name: StaticString, _ id: OSSignpostID) {
        os_signpost(.end, log: log, name: name, signpostID: id)
        if Thread.isMainThread { HitchMeter.shared.workEnded(id: id.rawValue) }
    }

    static func event(_ name: StaticString) {
        os_signpost(.event, log: log, name: name)
        if Thread.isMainThread { HitchMeter.shared.noteEvent("\(name)") }
    }
}
