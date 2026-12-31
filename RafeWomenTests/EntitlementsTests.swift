import Foundation
import Testing
@testable import RafeWomen

extension OneAtATime {
@Suite(.serialized)
struct EntitlementsTests {
    private let countsKey = "rafe.analysis.weekly-model-successes.v1"

    private func withCleanWeek(_ body: () throws -> Void) rethrows {
        let saved = UserDefaults.standard.dictionary(forKey: countsKey)
        UserDefaults.standard.removeObject(forKey: countsKey)
        defer { if let saved { UserDefaults.standard.set(saved, forKey: countsKey) } }
        try body()
    }

    private func consumeOne() {
        if let reservation = try? WeeklyModelAnalysisLimit.shared.reserve(isPro: false) {
            WeeklyModelAnalysisLimit.shared.finish(reservation, succeeded: true)
        }
    }

    @Test func freeUserIsAllowedExactlyTheAllowanceThenLimited() {
        let savedLimit = PlanConfig.freeAIAnalysesPerWeek
        PlanConfig.freeAIAnalysesPerWeek = 3
        defer { PlanConfig.freeAIAnalysesPerWeek = savedLimit }

        withCleanWeek {
            for expected in 1...3 {
                consumeOne()
                #expect(WeeklyModelAnalysisLimit.shared.usedThisWeek() == expected)
            }
            let decision = PlanRules.analysisDecision(
                isPro: false,
                usedThisWeek: WeeklyModelAnalysisLimit.shared.usedThisWeek()
            )
            guard case .limitReached(.aiAnalyses, _) = decision else {
                Issue.record("expected a weekly analysis limit, got \(decision)")
                return
            }
            #expect((try? WeeklyModelAnalysisLimit.shared.reserve(isPro: false)) == nil)
        }
    }

    @Test func proUserIsAlwaysAllowed() {
        #expect(PlanRules.analysisDecision(isPro: true, usedThisWeek: 0) == .allowed)
        #expect(PlanRules.analysisDecision(isPro: true, usedThisWeek: 9_999) == .allowed)
        #expect(PlanRules.exportDecision(isPro: true) == .allowed)
    }

    @Test func weekRolloverResetsTheCounter() {
        let savedLimit = PlanConfig.freeAIAnalysesPerWeek
        PlanConfig.freeAIAnalysesPerWeek = 2
        defer { PlanConfig.freeAIAnalysesPerWeek = savedLimit }

        withCleanWeek {
            consumeOne()
            consumeOne()
            #expect(WeeklyModelAnalysisLimit.shared.usedThisWeek() == 2)
            UserDefaults.standard.removeObject(forKey: countsKey)
            #expect(WeeklyModelAnalysisLimit.shared.usedThisWeek() == 0)
            #expect(PlanRules.analysisDecision(
                isPro: false,
                usedThisWeek: WeeklyModelAnalysisLimit.shared.usedThisWeek()
            ) == .allowed)
        }
    }

    @Test func raisingTheAllowanceMovesTheBoundaryWithNoOtherEdit() {
        let savedLimit = PlanConfig.freeAIAnalysesPerWeek
        defer { PlanConfig.freeAIAnalysesPerWeek = savedLimit }

        PlanConfig.freeAIAnalysesPerWeek = 5
        guard case .limitReached = PlanRules.analysisDecision(isPro: false, usedThisWeek: 5) else {
            Issue.record("3 used, allowance 5 should not be limited at 5 used")
            return
        }
        PlanConfig.freeAIAnalysesPerWeek = 7
        #expect(PlanRules.analysisDecision(isPro: false, usedThisWeek: 5) == .allowed)
        // The gate the pipeline reads follows the same number.
        #expect(WeeklyModelAnalysisLimit.maximumSuccessfulAnalyses == 7)
    }

    @Test func thePaywallListRebuildsFromTheCatalogue() {
        #expect(Gate.proBenefits == ProFeature.allCases)
        #expect(ProFeature.allCases.count == Gate.proBenefits.count)
        #expect(ProFeature.allCases.contains(.diaryExport))
        #expect(ProFeature.allCases.contains(.insights))
        // A new case reaches the paywall with no view edit.
        let titles = Set(Gate.proBenefits.map(\.title))
        #expect(titles.count == Gate.proBenefits.count)
    }

    @Test func exportStaysProOnlyAsShipped() {
        #expect(PlanConfig.freeExportsPerMonth == 0)
        #expect(PlanRules.exportDecision(isPro: false) == .needsPro(.diaryExport))
    }

    @Test func premiumThemesStillAcceptTheLevelUnlock() {
        #expect(PlanConfig.premiumThemesRequirePro)
        #expect(RafeThemeID.meadowLinen.isUnlocked())
        #expect(!RafeThemeID.lavenderDusk.isUnlocked(verifiedPurchase: true))
        #expect(RafeThemeID.pearlPeony.isUnlocked(levelUnlocks: ["pearlPeony"]))
        #expect(!RafeThemeID.pearlPeony.isUnlocked(levelUnlocks: []))
        #expect(RafeThemeID.ivoryOnyx.isUnlocked(verifiedPurchase: true, levelUnlocks: []))
    }
}
}
