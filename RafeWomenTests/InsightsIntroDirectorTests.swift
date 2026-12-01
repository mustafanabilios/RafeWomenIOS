import Foundation
import Testing
@testable import RafeWomen

@Suite(.serialized)
struct InsightsIntroDirectorTests {
    @Test @MainActor func fullIntroFollowsTheTimedPhasesAndMarksSeenWhenFinished() async throws {
        let temporary = try makeDefaults()
        defer { temporary.defaults.removePersistentDomain(forName: temporary.name) }
        let clock = ImmediateIntroClock()
        let director = InsightsIntroDirector(clock: clock, defaults: temporary.defaults)

        director.start(.full)
        await director.waitForCompletion()

        #expect(director.phaseHistory == [
            .veil, .glide1, .glide2, .glide3, .pullback, .blur, .title, .subtitle, .handoff, .done
        ])
        let expectedDurations: [Duration] = [
            .milliseconds(60), .milliseconds(1_690), .milliseconds(1_250), .milliseconds(1_250),
            .milliseconds(250), .milliseconds(300),
            .milliseconds(65), .milliseconds(65), .milliseconds(65), .milliseconds(65),
            .milliseconds(65), .milliseconds(65), .milliseconds(65), .milliseconds(65),
            .milliseconds(180), .milliseconds(1_800), .milliseconds(650), .milliseconds(850)
        ]
        #expect(clock.durations == expectedDurations)
        #expect(director.phase == .done)
        #expect(InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
        #expect(clock.elapsedCheckpoints == [
            60, 1_750, 3_000, 4_250, 4_500, 4_800,
            4_865, 4_930, 4_995, 5_060, 5_125, 5_190, 5_255, 5_320,
            5_500, 7_300, 7_950, 8_800
        ])
        #expect(clock.elapsedMilliseconds == 8_800)
    }

    @Test @MainActor func deliberateSkipMarksSeenWhenItEntersHandoff() async throws {
        let temporary = try makeDefaults()
        defer { temporary.defaults.removePersistentDomain(forName: temporary.name) }
        let director = InsightsIntroDirector(clock: ImmediateIntroClock(), defaults: temporary.defaults)

        director.start(.full)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
        director.skip()
        #expect(director.phase == .handoff)
        #expect(InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
        await director.waitForCompletion()
        #expect(director.phase == .done)
        #expect(director.phaseHistory.contains(.handoff))
    }

    @Test @MainActor func backgroundHandoffAndCancellationDoNotMarkSeen() async throws {
        let temporary = try makeDefaults()
        defer { temporary.defaults.removePersistentDomain(forName: temporary.name) }
        let director = InsightsIntroDirector(clock: ImmediateIntroClock(), defaults: temporary.defaults)

        director.start(.full)
        director.jumpToHandoff()
        #expect(director.phase == .handoff)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
        await director.waitForCompletion()
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))

        director.start(.full)
        director.cancel()
        #expect(director.phase == .done)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
    }

    @Test @MainActor func shortIntroCrossfadesAndNotificationSuppressionDoesNotMarkSeen() async throws {
        let temporary = try makeDefaults()
        defer { temporary.defaults.removePersistentDomain(forName: temporary.name) }
        let director = InsightsIntroDirector(clock: ImmediateIntroClock(), defaults: temporary.defaults)

        director.start(.short)
        await director.waitForCompletion()
        #expect(director.phase == .done)
        #expect(InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))

        InsightsIntroPolicy.reset(defaults: temporary.defaults)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
        director.start(.none)
        #expect(!director.isShowing)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temporary.defaults))
    }

    @Test func absentOrFailedVideoChoosesTheFallback() {
        #expect(InsightsWallFallbackPolicy.shouldUseFallback(hasVideoAsset: false, playbackFailed: false))
        #expect(InsightsWallFallbackPolicy.shouldUseFallback(hasVideoAsset: true, playbackFailed: true))
        #expect(!InsightsWallFallbackPolicy.shouldUseFallback(hasVideoAsset: true, playbackFailed: false))
    }

    @Test @MainActor func lockedCardRoutePresentsTheInsightsPaywall() {
        let savedPremium = Gatekeeper.shared.premium
        defer { Gatekeeper.shared.premium = savedPremium }
        Gatekeeper.shared.premium = false
        let coordinator = PaywallCoordinator()
        coordinator.activeTrigger = nil

        InsightsLockedCardRouter.presentPaywall(using: coordinator)

        #expect(coordinator.activeTrigger == .insights)
        coordinator.activeTrigger = nil
    }

    private struct TemporaryDefaults {
        let defaults: UserDefaults
        let name: String
    }

    private func makeDefaults() throws -> TemporaryDefaults {
        let name = "rafe.tests.insightsIntro.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return TemporaryDefaults(defaults: defaults, name: name)
    }
}

@MainActor
private final class ImmediateIntroClock: InsightsIntroClock {
    private(set) var durations: [Duration] = []
    private(set) var elapsedMilliseconds = 0
    private(set) var elapsedCheckpoints: [Int] = []

    func sleep(for duration: Duration) async throws {
        durations.append(duration)
        let components = duration.components
        elapsedMilliseconds += Int(components.seconds * 1_000 + components.attoseconds / 1_000_000_000_000_000)
        elapsedCheckpoints.append(elapsedMilliseconds)
        await Task.yield()
    }
}
