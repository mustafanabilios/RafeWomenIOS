//
//  InsightsDeckAccess.swift
//  RafeWomen
//
//  Who sees which poster of the Insights Deck. Pure and testable: no
//  singletons, no stored state, no dates. Call sites pass
//  `isPro: Gatekeeper.shared.premium` — the same source InsightsV2View
//  uses for the garden history route.
//

import Foundation

/// The five posters, in the order the deck deals them (SPEC.md).
enum InsightsCardID: String, CaseIterable, Identifiable, Equatable {
    case summary
    case garden
    case macros
    case weight
    case rhythm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .summary: "Summary"
        case .garden: "Garden"
        case .macros: "Macros"
        case .weight: "Weight"
        case .rhythm: "Rhythm"
        }
    }
}

enum InsightsCardAccess: Equatable {
    case open
    case locked
}

enum InsightsDeckAccess {

    /// Pro opens every card. A free user opens the Summary only when the
    /// owner leaves it free in PlanConfig; the other four are always Pro.
    static func access(
        for card: InsightsCardID,
        isPro: Bool,
        summaryFree: Bool
    ) -> InsightsCardAccess {
        if isPro { return .open }
        guard card == .summary else { return .locked }
        return summaryFree ? .open : .locked
    }

    /// The window the Summary reads: Pro sees the whole sixty days, free
    /// sees exactly what the Meadow history already gives her.
    static func historyWindowDays(isPro: Bool) -> Int {
        isPro ? 60 : max(PlanConfig.freeMeadowHistoryDays, 0)
    }
}



enum InsightsPaywallPolicy {
    /// Only a post-intro, whole-deck free state gets one direct page per session.
    /// A timeout is a safe fallback if subscription resolution never completes.
    static func shouldAutoPresent(
        hasResolvedPremium: Bool,
        premiumResolutionTimedOut: Bool,
        introShowing: Bool,
        isPro: Bool,
        summaryFree: Bool,
        alreadyPresented: Bool
    ) -> Bool {
        (hasResolvedPremium || premiumResolutionTimedOut)
            && !introShowing
            && !isPro
            && !summaryFree
            && !alreadyPresented
    }
}
