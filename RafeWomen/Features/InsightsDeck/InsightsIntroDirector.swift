//
//  InsightsIntroDirector.swift
//  RafeWomen
//
//  One cancellable, clock-driven timeline for the first Insights visit.
//  The clock is injectable so the choreography can be tested without waiting.
//

import CoreGraphics
import Foundation
import Observation

@MainActor
protocol InsightsIntroClock {
    func sleep(for duration: Duration) async throws
}

@MainActor
private struct ContinuousInsightsIntroClock: InsightsIntroClock {
    func sleep(for duration: Duration) async throws {
        try await ContinuousClock().sleep(for: duration)
    }
}

@MainActor
@Observable
final class InsightsIntroDirector {
    enum Phase: Equatable {
        case veil
        case glide1
        case glide2
        case glide3
        case pullback
        case blur
        case title
        case subtitle
        case handoff
        case done
    }

    private(set) var phase: Phase = .done
    private(set) var mode: InsightsIntroMode = .none
    private(set) var isShowing = false
    private(set) var deckVisible = true
    private(set) var isDealing = true
    private(set) var isSettled = true
    private(set) var isTitleTravelling = false
    private(set) var titleCharacterCount = 0
    private(set) var shortTitleVisible = false
    @ObservationIgnored private(set) var phaseHistory: [Phase] = []

    var veilOn: Bool { mode == .full && phase == .veil }
    var blurOn: Bool { mode == .full && [.blur, .title, .subtitle, .handoff].contains(phase) }
    var titleOn: Bool { mode == .full && [.title, .subtitle, .handoff].contains(phase) }
    var subOn: Bool { mode == .full && [.subtitle, .handoff].contains(phase) }

    @ObservationIgnored private let clock: any InsightsIntroClock
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var task: Task<Void, Never>?

    init(clock: (any InsightsIntroClock)? = nil, defaults: UserDefaults = .standard) {
        self.clock = clock ?? ContinuousInsightsIntroClock()
        self.defaults = defaults
    }

    func start(_ mode: InsightsIntroMode) {
        guard mode != .none, !isShowing else { return }
        cancelTask()
        self.mode = mode
        isShowing = true
        deckVisible = mode == .short
        isDealing = mode == .short
        isSettled = mode != .full
        isTitleTravelling = false
        titleCharacterCount = mode == .short ? InsightsIntroLetterPolicy.letterCount : 0
        shortTitleVisible = false
        phaseHistory = []

        if mode == .full {
            setPhase(.veil)
        } else {
            setPhase(.title)
        }
        task = Task { @MainActor [weak self] in
            await self?.runTimeline()
        }
    }

    /// A deliberate tap skips the wall and title, then enters the hand-off.
    /// The first-visit flag is spent at that hand-off, not before it.
    func skip() {
        guard isShowing, phase != .handoff, phase != .done else { return }
        cancelTask()
        enterHandoff(titleTravelsImmediately: false, markSeen: true)
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.pause(.milliseconds(250))
                self.isTitleTravelling = true
                try await self.pause(.milliseconds(400))
                self.isDealing = true
                try await self.pause(.milliseconds(850))
                self.finish()
            } catch {
                return
            }
        }
    }

    /// Backgrounding ends the moving wall through hand-off without spending
    /// the first-visit moment. The next visit can replay the full sequence.
    func jumpToHandoff() {
        guard isShowing, phase != .handoff, phase != .done else { return }
        cancelTask()
        enterHandoff(titleTravelsImmediately: true, markSeen: false)
        isDealing = true
        isSettled = true
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.pause(.milliseconds(350))
                self.finish()
            } catch {
                return
            }
        }
    }

    /// Leaving the page before the sequence completes cancels it without
    /// spending the first-time moment.
    func cancel() {
        cancelTask()
        isShowing = false
        deckVisible = true
        isDealing = true
        isSettled = true
        isTitleTravelling = false
        shortTitleVisible = false
        titleCharacterCount = 0
        setPhase(.done)
    }

    func waitForCompletion() async {
        let runningTask = task
        await runningTask?.value
    }

    private func runTimeline() async {
        do {
            if mode == .short {
                await Task.yield()
                try Task.checkCancellation()
                shortTitleVisible = true
                try await pause(.milliseconds(600))
                setPhase(.handoff)
                InsightsIntroPolicy.markSeen(defaults: defaults)
                finish()
                return
            }

            // Camera changes at 60, 1,750, 3,000 and 4,250 ms.
            try await pause(.milliseconds(60))
            setPhase(.glide1)
            try await pause(.milliseconds(1_690))
            setPhase(.glide2)
            try await pause(.milliseconds(1_250))
            setPhase(.glide3)
            try await pause(.milliseconds(1_250))
            setPhase(.pullback)
            try await pause(.milliseconds(250))
            setPhase(.blur)
            try await pause(.milliseconds(300))
            setPhase(.title)

            for character in 1...InsightsIntroLetterPolicy.letterCount {
                titleCharacterCount = character
                try await pause(.milliseconds(65))
            }
            try await pause(.milliseconds(180))
            setPhase(.subtitle)
            try await pause(.milliseconds(1_800))
            enterHandoff(titleTravelsImmediately: true, markSeen: true)
            try await pause(.milliseconds(650))
            isDealing = true
            try await pause(.milliseconds(850))
            isSettled = true
            finish()
        } catch {
            // A skip, page change or background transition owns the next state.
        }
    }

    private func pause(_ duration: Duration) async throws {
        try await clock.sleep(for: duration)
        try Task.checkCancellation()
    }

    private func enterHandoff(titleTravelsImmediately: Bool, markSeen: Bool) {
        setPhase(.handoff)
        deckVisible = true
        isDealing = false
        isSettled = false
        isTitleTravelling = titleTravelsImmediately
        shortTitleVisible = false
        titleCharacterCount = InsightsIntroLetterPolicy.letterCount
        if markSeen { InsightsIntroPolicy.markSeen(defaults: defaults) }
    }

    private func finish() {
        isShowing = false
        deckVisible = true
        isDealing = true
        isSettled = true
        isTitleTravelling = false
        shortTitleVisible = false
        setPhase(.done)
        task = nil
    }

    private func setPhase(_ phase: Phase) {
        guard self.phase != phase else { return }
        self.phase = phase
        phaseHistory.append(phase)
    }

    private func cancelTask() {
        task?.cancel()
        task = nil
    }
}


enum InsightsDeckDealPolicy {
    static let cardCount = 5

    static func delay(for index: Int, settled: Bool) -> TimeInterval {
        guard !settled, (0..<cardCount).contains(index) else { return 0 }
        let delay = 0.05 + Double(index) * 0.07
        return delay.isFinite ? min(max(delay, 0), 1) : 0
    }
}

struct InsightsLockPageContext: Equatable {
    let isPro: Bool
    let summaryFree: Bool
    let alreadyPresented: Bool
    let isVisible: Bool
    let sceneIsActive: Bool
    let hasResolvedPremium: Bool
    let premiumResolutionTimedOut: Bool
    let introShowing: Bool

    var canEvaluatePremium: Bool {
        hasResolvedPremium || premiumResolutionTimedOut
    }
}

enum InsightsLockPagePolicy {
    static let premiumResolutionTimeout: Duration = .milliseconds(1_500)
    static let lockCardDelay: Duration = .milliseconds(350)
    static let autoPresentDelay: Duration = .milliseconds(1_900)
    static let delayAfterLockCard: Duration = .milliseconds(1_550)

    static func shouldPresentPaywall(context: InsightsLockPageContext) -> Bool {
        guard context.isVisible, context.sceneIsActive else { return false }
        return InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: context.hasResolvedPremium,
            premiumResolutionTimedOut: context.premiumResolutionTimedOut,
            introShowing: context.introShowing,
            isPro: context.isPro,
            summaryFree: context.summaryFree,
            alreadyPresented: context.alreadyPresented
        )
    }

    static func shouldContinue(
        scheduled: InsightsLockPageContext,
        current: InsightsLockPageContext
    ) -> Bool {
        guard scheduled == current else { return false }
        return shouldPresentPaywall(context: current)
    }

    static func shouldKeepLockCardVisible(context: InsightsLockPageContext) -> Bool {
        context.canEvaluatePremium
            && !context.introShowing
            && !context.isPro
            && !context.summaryFree
            && context.alreadyPresented
    }
}

enum InsightsIntroLetterPolicy {
    static let letterCount = 8
    static let handoffFadeDelay: Duration = .milliseconds(800)

    static func delay(for index: Int) -> TimeInterval {
        guard (0..<letterCount).contains(index) else { return 0 }
        return Double(index) * 0.065
    }
}

enum InsightsDeckHeaderGeometry {
    private static let designWidth: CGFloat = 390
    private static let horizontalInset: CGFloat = 24
    private static let topInset: CGFloat = 8
    /// Title, spacing, subtitle, and line-height slack below the title origin.
    static let headerContentExtent: CGFloat = 64

    static func horizontalInset(for canvasWidth: CGFloat) -> CGFloat {
        guard canvasWidth.isFinite, canvasWidth > 0 else { return 0 }
        return canvasWidth * horizontalInset / designWidth
    }

    /// The canvas is already laid out inside the safe area, so this is a local
    /// canvas coordinate; adding the inset here would apply it twice.
    static func headerTitleOrigin(canvas: CGSize, safeAreaTopInset _: CGFloat) -> CGPoint {
        CGPoint(
            x: horizontalInset(for: canvas.width),
            y: topInset
        )
    }

    static func introHandoffOrigin(canvas: CGSize, safeAreaTopInset: CGFloat) -> CGPoint {
        headerTitleOrigin(canvas: canvas, safeAreaTopInset: safeAreaTopInset)
    }

    static func fits(canvas: CGSize, safeAreaTopInset: CGFloat) -> Bool {
        guard canvas.width.isFinite, canvas.width > 0,
              canvas.height.isFinite, canvas.height > 0,
              safeAreaTopInset.isFinite else { return false }
        let sharedScreenOrigin = max(safeAreaTopInset, 0)
        let headerBottom = sharedScreenOrigin + topInset + headerContentExtent
        let cardTop = sharedScreenOrigin + canvas.height * DeckMetrics.windowY
        return headerBottom <= cardTop
    }
}
