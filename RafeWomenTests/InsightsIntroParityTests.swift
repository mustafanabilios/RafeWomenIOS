import CoreGraphics
import Foundation
import Testing
@testable import RafeWomen

struct InsightsIntroParityTests {
    @Test func introLettersStaggerAtThePosterDesignCadence() {
        let expectedDelays: [TimeInterval] = [0, 0.065, 0.13, 0.195, 0.26, 0.325, 0.39, 0.455]

        #expect(InsightsIntroLetterPolicy.letterCount == expectedDelays.count)
        #expect(InsightsIntroLetterPolicy.handoffFadeDelay == .milliseconds(800))
        #expect(expectedDelays.dropFirst().first == 0.065)
        for index in expectedDelays.indices {
            #expect(InsightsIntroLetterPolicy.delay(for: index) == expectedDelays[index])
        }
        #expect(InsightsIntroLetterPolicy.delay(for: -1) == 0)
        #expect(InsightsIntroLetterPolicy.delay(for: expectedDelays.count) == 0)
    }

    @Test func headerAndIntroHandoffShareASafeAreaLocalOriginWithoutOverlappingTheCards() {
        let canvases = [
            CGSize(width: 390, height: 844),
            CGSize(width: 393, height: 852),
            CGSize(width: 430, height: 932),
            CGSize(width: 375, height: 667)
        ]
        let safeAreaTopInsets: [CGFloat] = [0, 20, 47, 59, 62]

        for canvas in canvases {
            for safeAreaTopInset in safeAreaTopInsets {
                let header = InsightsDeckHeaderGeometry.headerTitleOrigin(
                    canvas: canvas,
                    safeAreaTopInset: safeAreaTopInset
                )
                let handoff = InsightsDeckHeaderGeometry.introHandoffOrigin(
                    canvas: canvas,
                    safeAreaTopInset: safeAreaTopInset
                )
                #expect(header == CGPoint(x: canvas.width * 24 / 390, y: 8))
                #expect(handoff == header)
                #expect(InsightsDeckHeaderGeometry.fits(
                    canvas: canvas,
                    safeAreaTopInset: safeAreaTopInset
                ))
            }
        }
    }

    @Test func deckCardsUseTheDesignedStaggerAndSettleWithoutDelay() {
        let expectedDelays: [TimeInterval] = [0.05, 0.12, 0.19, 0.26, 0.33]

        for index in expectedDelays.indices {
            #expect(abs(InsightsDeckDealPolicy.delay(for: index, settled: false) - expectedDelays[index]) < 0.0001)
            #expect(InsightsDeckDealPolicy.delay(for: index, settled: true) == 0)
        }
        #expect(InsightsDeckDealPolicy.delay(for: -1, settled: false) == 0)
        #expect(InsightsDeckDealPolicy.delay(for: InsightsDeckDealPolicy.cardCount, settled: false) == 0)
    }

    @Test func wholePagePaywallWaitsAndCannotContinueAfterThePageIsHidden() {
        let eligible = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: true,
            sceneIsActive: true,
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false
        )
        let hidden = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: false,
            sceneIsActive: true,
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false
        )
        let inactive = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: true,
            sceneIsActive: false,
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false
        )
        let unresolved = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: true,
            sceneIsActive: true,
            hasResolvedPremium: false,
            premiumResolutionTimedOut: false,
            introShowing: false
        )
        let duringIntro = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: true,
            sceneIsActive: true,
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: true
        )
        let timeoutFallback = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: true,
            sceneIsActive: true,
            hasResolvedPremium: false,
            premiumResolutionTimedOut: true,
            introShowing: false
        )
        let premiumFlip = InsightsLockPageContext(
            isPro: true,
            summaryFree: false,
            alreadyPresented: false,
            isVisible: true,
            sceneIsActive: true,
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false
        )

        #expect(InsightsLockPagePolicy.premiumResolutionTimeout == .milliseconds(1_500))
        #expect(InsightsLockPagePolicy.lockCardDelay == .milliseconds(350))
        #expect(InsightsLockPagePolicy.autoPresentDelay == .milliseconds(1_900))
        #expect(InsightsLockPagePolicy.delayAfterLockCard == .milliseconds(1_550))
        #expect(InsightsLockPagePolicy.shouldContinue(scheduled: eligible, current: eligible))
        #expect(!InsightsLockPagePolicy.shouldContinue(scheduled: eligible, current: hidden))
        #expect(!InsightsLockPagePolicy.shouldContinue(scheduled: eligible, current: inactive))
        #expect(!InsightsLockPagePolicy.shouldPresentPaywall(context: unresolved))
        #expect(!InsightsLockPagePolicy.shouldPresentPaywall(context: duringIntro))
        #expect(InsightsLockPagePolicy.shouldPresentPaywall(context: timeoutFallback))
        #expect(!InsightsLockPagePolicy.shouldContinue(scheduled: timeoutFallback, current: premiumFlip))

        let alreadyPresented = InsightsLockPageContext(
            isPro: false,
            summaryFree: false,
            alreadyPresented: true,
            isVisible: false,
            sceneIsActive: false,
            hasResolvedPremium: true,
            premiumResolutionTimedOut: false,
            introShowing: false
        )
        #expect(InsightsLockPagePolicy.shouldKeepLockCardVisible(context: alreadyPresented))
        #expect(!InsightsLockPagePolicy.shouldKeepLockCardVisible(context: eligible))
        #expect(!InsightsLockPagePolicy.shouldKeepLockCardVisible(context: duringIntro))
    }
}
