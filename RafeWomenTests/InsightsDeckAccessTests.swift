import Foundation
import Testing
@testable import RafeWomen

/// P1 plumbing: who sees which card, whether the intro plays, and the
/// difference between a quiet-period evaluation and an explicit tap.
@Suite(.serialized)
struct InsightsDeckAccessTests {

    private let declinedKey = "rafe.paywall.lastDeclineEpoch"
    private let firstBloomKey = "rafe.paywall.firstBloomShown"

    // MARK: - Access

    @Test func proOpensEveryCard() {
        for card in InsightsCardID.allCases {
            #expect(InsightsDeckAccess.access(for: card, isPro: true, summaryFree: true) == .open)
            #expect(InsightsDeckAccess.access(for: card, isPro: true, summaryFree: false) == .open)
        }
    }

    @Test func freeOpensOnlyTheSummaryAndOnlyWhileItIsFree() {
        #expect(InsightsCardID.allCases.count == 5)
        for card in InsightsCardID.allCases {
            let whileSummaryIsFree: InsightsCardAccess = card == .summary ? .open : .locked
            #expect(InsightsDeckAccess.access(for: card, isPro: false, summaryFree: true) == whileSummaryIsFree)
            #expect(InsightsDeckAccess.access(for: card, isPro: false, summaryFree: false) == .locked)
        }
    }

    @Test func theDeckKeepsTheSpecOrder() {
        #expect(InsightsCardID.allCases == [.summary, .garden, .macros, .weight, .rhythm])
    }

    @Test func historyWindowFollowsProAndTheOwnerSetting() {
        #expect(InsightsDeckAccess.historyWindowDays(isPro: true) == 60)
        #expect(InsightsDeckAccess.historyWindowDays(isPro: false) == PlanConfig.freeMeadowHistoryDays)

        let saved = PlanConfig.freeMeadowHistoryDays
        PlanConfig.freeMeadowHistoryDays = 14
        defer { PlanConfig.freeMeadowHistoryDays = saved }

        #expect(InsightsDeckAccess.historyWindowDays(isPro: false) == 14)
        #expect(InsightsDeckAccess.historyWindowDays(isPro: true) == 60)
    }

    // MARK: - Automatic paywall policy

    @Test func automaticPaywallWaitsForPremiumResolutionAndTheIntro() {
        let base = (hasResolvedPremium: true, premiumResolutionTimedOut: false, introShowing: false)
        #expect(InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: base.hasResolvedPremium,
            premiumResolutionTimedOut: base.premiumResolutionTimedOut,
            introShowing: base.introShowing,
            isPro: false,
            summaryFree: false,
            alreadyPresented: false
        ))
        #expect(!InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: false,
            premiumResolutionTimedOut: false,
            introShowing: false,
            isPro: false,
            summaryFree: false,
            alreadyPresented: false
        ))
        #expect(!InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: true,
            isPro: false,
            summaryFree: false,
            alreadyPresented: false
        ))
        #expect(InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: false,
            premiumResolutionTimedOut: true,
            introShowing: false,
            isPro: false,
            summaryFree: false,
            alreadyPresented: false
        ))
        #expect(!InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false,
            isPro: true,
            summaryFree: false,
            alreadyPresented: false
        ))
        #expect(!InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false,
            isPro: false,
            summaryFree: true,
            alreadyPresented: false
        ))
        #expect(!InsightsPaywallPolicy.shouldAutoPresent(
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false,
            isPro: false,
            summaryFree: false,
            alreadyPresented: true
        ))
    }

    // MARK: - Intro once

    @Test func theIntroKeyIsTheDocumentedOne() {
        #expect(InsightsIntroPolicy.seenKey == "rafe.insightsDeck.introSeen.v1")
    }

    @Test func theIntroPolicyIsIndependentOfSubscriptionAndHonoursReduceMotion() throws {
        let temp = try ephemeralDefaults()
        defer { temp.defaults.removePersistentDomain(forName: temp.suiteName) }

        let subscriptionCases: [(isPro: Bool, expected: InsightsIntroMode)] = [
            (false, .full),
            (true, .full)
        ]
        #expect(subscriptionCases.map(\.isPro) == [false, true])
        for subscriptionCase in subscriptionCases {
            let mode = InsightsIntroPolicy.shouldPlay(
                reduceMotion: false,
                openedFromNotification: false,
                defaults: temp.defaults
            )
            #expect(mode == subscriptionCase.expected)
        }
        #expect(InsightsIntroPolicy.shouldPlay(
            reduceMotion: true, openedFromNotification: false, defaults: temp.defaults
        ) == .short)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temp.defaults))

        #expect(InsightsIntroPolicy.shouldPlay(
            reduceMotion: false, openedFromNotification: true, defaults: temp.defaults
        ) == .none)
        #expect(InsightsIntroPolicy.shouldPlay(
            reduceMotion: true, openedFromNotification: true, defaults: temp.defaults
        ) == .none)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temp.defaults))

        InsightsIntroPolicy.markSeen(defaults: temp.defaults)
        #expect(InsightsIntroPolicy.hasSeen(defaults: temp.defaults))
        #expect(InsightsIntroPolicy.shouldPlay(
            reduceMotion: false, openedFromNotification: false, defaults: temp.defaults
        ) == .none)
        InsightsIntroPolicy.reset(defaults: temp.defaults)
        #expect(!InsightsIntroPolicy.hasSeen(defaults: temp.defaults))
    }

    // MARK: - Paywall hook

    @Test func theInsightsTriggerIsNotTheSoftAsk() {
        // RootView opens the full plans page for every trigger but .firstBloom.
        #expect(PaywallTrigger.insights != .firstBloom)
        #expect(PaywallTrigger.insights.id == "insights")
    }

    @Test @MainActor func anExplicitTapBypassesTheQuietPeriodWhileEvaluateRespectsIt() {
        let savedDecline = UserDefaults.standard.object(forKey: declinedKey)
        let savedFirstBloom = UserDefaults.standard.object(forKey: firstBloomKey)
        let savedPremium = Gatekeeper.shared.premium
        defer {
            Gatekeeper.shared.premium = savedPremium
            restore(savedDecline, forKey: declinedKey)
            restore(savedFirstBloom, forKey: firstBloomKey)
        }

        Gatekeeper.shared.premium = false
        let coordinator = PaywallCoordinator()
        coordinator.activeTrigger = nil
        coordinator.declined()                          // she said "not now" a moment ago
        coordinator.evaluate(.insights, isPro: false)
        #expect(coordinator.activeTrigger == nil)       // the 14 days still hold

        coordinator.present(.insights)                  // an explicit tap does not wait
        #expect(coordinator.activeTrigger == .insights)
        coordinator.activeTrigger = nil
    }

    @Test @MainActor func presentRefusesForProAndOverAnActivePage() {
        let savedDecline = UserDefaults.standard.object(forKey: declinedKey)
        let savedFirstBloom = UserDefaults.standard.object(forKey: firstBloomKey)
        let savedPremium = Gatekeeper.shared.premium
        defer {
            Gatekeeper.shared.premium = savedPremium
            restore(savedDecline, forKey: declinedKey)
            restore(savedFirstBloom, forKey: firstBloomKey)
        }

        let coordinator = PaywallCoordinator()
        coordinator.activeTrigger = nil

        Gatekeeper.shared.premium = true
        coordinator.present(.insights)
        #expect(coordinator.activeTrigger == nil)

        Gatekeeper.shared.premium = false
        coordinator.activeTrigger = .gardenHistory
        coordinator.present(.insights)
        #expect(coordinator.activeTrigger == .gardenHistory)
        coordinator.activeTrigger = nil
    }

    @Test @MainActor func evaluateStillPresentsOnceTheQuietPeriodHasPassed() {
        let savedDecline = UserDefaults.standard.object(forKey: declinedKey)
        let savedFirstBloom = UserDefaults.standard.object(forKey: firstBloomKey)
        let savedPremium = Gatekeeper.shared.premium
        defer {
            Gatekeeper.shared.premium = savedPremium
            restore(savedDecline, forKey: declinedKey)
            restore(savedFirstBloom, forKey: firstBloomKey)
        }

        Gatekeeper.shared.premium = false
        UserDefaults.standard.set(0, forKey: declinedKey)   // declined a long time ago
        let coordinator = PaywallCoordinator()
        coordinator.activeTrigger = nil
        coordinator.evaluate(.insights, isPro: false)
        #expect(coordinator.activeTrigger == .insights)
        coordinator.activeTrigger = nil

        // Pro never gets a page, whatever the quiet period says.
        coordinator.evaluate(.insights, isPro: true)
        #expect(coordinator.activeTrigger == nil)
    }

    // MARK: - Helpers

    private struct TemporaryDefaults {
        let defaults: UserDefaults
        let suiteName: String
    }

    private func ephemeralDefaults() throws -> TemporaryDefaults {
        let name = "rafe.tests.insightsDeck.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return TemporaryDefaults(defaults: defaults, suiteName: name)
    }

    private func restore(_ value: Any?, forKey key: String) {
        if let value {
            UserDefaults.standard.set(value, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
