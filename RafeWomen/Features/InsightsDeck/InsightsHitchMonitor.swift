#if DEBUG
import Foundation
import QuartzCore
import os
import os.signpost

@MainActor
final class InsightsDeckSignposts {
    private let log = OSLog(subsystem: "RafeWomen", category: "InsightsDeck")
    private var openID: OSSignpostID?
    private var sheetMountID: OSSignpostID?
    private var sheetRiseID: OSSignpostID?
    private var closeID: OSSignpostID?

    func beginOpen() {
        let id = OSSignpostID(log: log)
        openID = id
        os_signpost(.begin, log: log, name: "InsightsOpen", signpostID: id)
    }

    func endOpen() {
        guard let id = openID else { return }
        os_signpost(.end, log: log, name: "InsightsOpen", signpostID: id)
        openID = nil
    }

    func beginSheetMount() {
        let id = OSSignpostID(log: log)
        sheetMountID = id
        os_signpost(.begin, log: log, name: "InsightsSheetMount", signpostID: id)
    }

    func endSheetMount() {
        guard let id = sheetMountID else { return }
        os_signpost(.end, log: log, name: "InsightsSheetMount", signpostID: id)
        sheetMountID = nil
    }

    func beginSheetRise() {
        let id = OSSignpostID(log: log)
        sheetRiseID = id
        os_signpost(.begin, log: log, name: "InsightsSheetRise", signpostID: id)
    }

    func endSheetRise() {
        guard let id = sheetRiseID else { return }
        os_signpost(.end, log: log, name: "InsightsSheetRise", signpostID: id)
        sheetRiseID = nil
    }

    func beginClose() {
        let id = OSSignpostID(log: log)
        closeID = id
        os_signpost(.begin, log: log, name: "InsightsClose", signpostID: id)
    }

    func endClose() {
        guard let id = closeID else { return }
        os_signpost(.end, log: log, name: "InsightsClose", signpostID: id)
        closeID = nil
    }
}

@MainActor
final class InsightsHitchMonitor: NSObject {
    private let logger = Logger(subsystem: "RafeWomen", category: "InsightsDeck")
    private var displayLink: CADisplayLink?
    private var openState: InsightsOpenState?
    private var cardName = "summary"
    private var previousTimestamp: CFTimeInterval?

    func start(state: InsightsOpenState, card: InsightsCardID) {
        openState = state
        cardName = card.rawValue
        guard displayLink == nil else { return }
        previousTimestamp = nil
        let link = CADisplayLink(target: self, selector: #selector(frameDidRender(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func update(card: InsightsCardID) {
        cardName = card.rawValue
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        openState = nil
        previousTimestamp = nil
    }

    @objc private func frameDidRender(_ link: CADisplayLink) {
        guard let previousTimestamp else {
            self.previousTimestamp = link.timestamp
            return
        }
        let interval = link.timestamp - previousTimestamp
        self.previousTimestamp = link.timestamp
        guard interval > 0.024 else { return }
        let milliseconds = interval * 1_000
        let phase = phaseName(openState?.phase)
        let detent = detentName(openState?.sheetDetent)
        logger.warning("[InsightsHitch] \(milliseconds, format: .fixed(precision: 0))ms during \(phase, privacy: .public) card=\(self.cardName, privacy: .public) detent=\(detent, privacy: .public)")
    }

    private func phaseName(_ phase: InsightsDeckPhase?) -> String {
        guard let phase else { return "browsing" }
        switch phase {
        case .browsing: return "browsing"
        case .opening: return "opening"
        case .reading: return "reading"
        case .closing: return "closing"
        }
    }

    private func detentName(_ detent: InsightsSheetDetent?) -> String {
        guard let detent else { return "half" }
        switch detent {
        case .half: return "half"
        case .full: return "full"
        }
    }
}
#endif
