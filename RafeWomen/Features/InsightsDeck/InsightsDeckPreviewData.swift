//
//  InsightsDeckPreviewData.swift
//  RafeWomen
//
//  Mock content so previews and the flag-on app show something in P2.
//  The later prompts replace every number here with the user's own days;
//  nothing in this file reads or writes data.
//

import Foundation

struct InsightsDeckStat: Identifiable, Equatable {
    var id: String { label }
    let label: String
    let value: String
}

struct InsightsDeckCardContent: Equatable {
    let card: InsightsCardID
    let title: String
    /// The header line under "Insights", and the card's VoiceOver suffix.
    let subtitle: String
    let eyebrow: String
    let headline: String
    let stats: [InsightsDeckStat]
    let notes: [String]
}

enum InsightsDeckPreviewData {

    static let all: [InsightsDeckCardContent] = [
        InsightsDeckCardContent(
            card: .summary,
            title: "Summary",
            subtitle: "At a glance",
            eyebrow: "Your week in one line",
            headline: "Four cards, one gentle picture.",
            stats: [
                InsightsDeckStat(label: "Tended days", value: "42"),
                InsightsDeckStat(label: "Longest streak", value: "9 days"),
                InsightsDeckStat(label: "Usual day", value: "1,860 kcal"),
                InsightsDeckStat(label: "Water", value: "2.1 L")
            ],
            notes: [
                "Days you logged, meals you wrote down, and the water beside them.",
                "Nothing here is a score. It is the shape your own notes made."
            ]
        ),
        InsightsDeckCardContent(
            card: .garden,
            title: "Garden",
            subtitle: "Last 60 days",
            eyebrow: "Your garden",
            headline: "Forty-two tended days, and one long streak.",
            stats: [
                InsightsDeckStat(label: "Tended days", value: "42"),
                InsightsDeckStat(label: "Longest streak", value: "9 days"),
                InsightsDeckStat(label: "Average day", value: "1,860 kcal"),
                InsightsDeckStat(label: "Resting days", value: "18")
            ],
            notes: [
                "A resting day is a day without a meal written down. It is part of the rhythm too.",
                "Your fullest day this month was a Sunday, at 2,240 kcal."
            ]
        ),
        InsightsDeckCardContent(
            card: .macros,
            title: "Macros",
            subtitle: "Protein, carbs, fat",
            eyebrow: "Your macros",
            headline: "Protein holds the steadiest line.",
            stats: [
                InsightsDeckStat(label: "Protein", value: "92 g"),
                InsightsDeckStat(label: "Carbs", value: "210 g"),
                InsightsDeckStat(label: "Fat", value: "62 g"),
                InsightsDeckStat(label: "Water", value: "2.1 L")
            ],
            notes: [
                "Averaged over the days you logged, not over the calendar.",
                "If you would like more protein, one handful at breakfast moves this number most."
            ]
        ),
        InsightsDeckCardContent(
            card: .weight,
            title: "Weight",
            subtitle: "The Lightness Path",
            eyebrow: "Your path",
            headline: "A quieter number, in your own time.",
            stats: [
                InsightsDeckStat(label: "Last note", value: "68.4 kg"),
                InsightsDeckStat(label: "Last 30 days", value: "1.2 kg down"),
                InsightsDeckStat(label: "Check-ins", value: "18"),
                InsightsDeckStat(label: "Your goal", value: "In view")
            ],
            notes: [
                "One reading is a moment; a longer view tells a kinder story.",
                "Sleep, seasons and daily rhythms can all shift the number a little."
            ]
        ),
    ]

    static func content(for card: InsightsCardID) -> InsightsDeckCardContent {
        if let match = all.first(where: { $0.card == card }) { return match }
        return InsightsDeckCardContent(
            card: card,
            title: card.title,
            subtitle: "Last 60 days",
            eyebrow: card.title,
            headline: card.title,
            stats: [],
            notes: []
        )
    }

    static func subtitle(for card: InsightsCardID) -> String {
        content(for: card).subtitle
    }
}



struct InsightsCardFaceCopy: Equatable {
    let kicker: String
    let headline: String
    let subtitle: String

    /// Cheap first-frame copy while the precomputed face cache is being built.
    static func placeholder(for card: InsightsCardID) -> InsightsCardFaceCopy {
        switch card {
        case .summary:
            InsightsCardFaceCopy(kicker: "AT A GLANCE", headline: "A softer week.", subtitle: "Reading your days")
        case .garden:
            InsightsCardFaceCopy(kicker: "YOUR", headline: "Sixty days, in bloom.", subtitle: "Reading your days")
        case .macros:
            InsightsCardFaceCopy(kicker: "YOUR", headline: "Your plate, averaged.", subtitle: "Reading your days")
        case .weight:
            InsightsCardFaceCopy(kicker: "YOUR", headline: "A calm trend.", subtitle: "The scale is one small note")
        case .rhythm:
            InsightsCardFaceCopy(kicker: "YOUR", headline: "Your rhythm, in time.", subtitle: "Reading your days")
        }
    }

    static func make(
        card: InsightsCardID,
        state: CardState<InsightsCardModel>,
        summaryStatistics: SummaryWindowStatistics? = nil
    ) -> InsightsCardFaceCopy {
        switch card {
        case .summary:
            if case .ready(.summary(let model)) = state {
                let count = model.statistics.lastSevenBloomDays
                return InsightsCardFaceCopy(
                    kicker: "AT A GLANCE",
                    headline: count >= 4 ? "A steady week." : "A softer week.",
                    subtitle: "\(count) of 7 days in bloom"
                )
            }
            return InsightsCardFaceCopy(
                kicker: "AT A GLANCE",
                headline: "A softer week.",
                subtitle: fallbackSubtitle(for: state, empty: "Your week is taking shape")
            )

        case .garden:
            let count = summaryStatistics?.bloomingDays
            return InsightsCardFaceCopy(
                kicker: "YOUR",
                headline: "Sixty days, in bloom.",
                subtitle: count.map { "\($0) blooming days so far" }
                    ?? fallbackSubtitle(for: state, empty: "Your blooms are taking shape")
            )

        case .macros:
            let subtitle: String
            if case .ready(.macros(let model)) = state,
               let percentage = proteinGoalPercentage(in: model) {
                subtitle = "Protein at \(percentage)% of your goal"
            } else {
                subtitle = fallbackSubtitle(for: state, empty: "Averages, once you log a few days")
            }
            return InsightsCardFaceCopy(
                kicker: "YOUR",
                headline: "Your plate, averaged.",
                subtitle: subtitle
            )

        case .weight:
            return InsightsCardFaceCopy(
                kicker: "YOUR",
                headline: "A calm trend.",
                subtitle: "The scale is one small note"
            )

        case .rhythm:
            if case .ready(.rhythm(let model)) = state {
                return InsightsCardFaceCopy(
                    kicker: "YOUR",
                    headline: rhythmHeadline(model),
                    subtitle: model.subtitle
                )
            }
            if case .empty(let reason) = state {
                return InsightsCardFaceCopy(kicker: "YOUR", headline: reason.title, subtitle: reason.message)
            }
            return InsightsCardFaceCopy(
                kicker: "YOUR",
                headline: "Your rhythm, in time.",
                subtitle: fallbackSubtitle(for: state, empty: "Your rhythm is taking shape")
            )
        }
    }

    private static func fallbackSubtitle(
        for state: CardState<InsightsCardModel>,
        empty: String
    ) -> String {
        switch state {
        case .loading: "Reading your days"
        case .empty(_): empty
        case .locked(_): "Part of Rafe Pro"
        case .failed: "Waiting to try again"
        case .ready(_): empty
        }
    }

    private static func proteinGoalPercentage(in model: MacrosCardModel) -> Int? {
        guard model.macroDayCount > 0,
              let protein = model.lines.first(where: { $0.kind == .protein }),
              protein.averageGrams.isFinite,
              protein.averageGrams >= 0,
              protein.goalGrams.isFinite,
              protein.goalGrams > 0 else { return nil }
        let percentage = protein.averageGrams / protein.goalGrams * 100
        guard percentage.isFinite, percentage >= 0 else { return nil }
        let rounded = percentage.rounded()
        guard rounded < Double(Int.max) else { return nil }
        return Int(rounded)
    }

    private static func rhythmHeadline(_ model: RhythmCardModel) -> String {
        guard case .cycle(let cycle) = model.content,
              let phaseName = cycle.phaseName?.lowercased() else { return model.headline }
        let season: String
        switch phaseName {
        case "menstrual": season = "Quiet winter"
        case "follicular": season = "Spring bloom"
        case "mid-cycle", "midcycle": season = "Summer light"
        case "luteal": season = "Autumn glow"
        default: return model.headline
        }
        return season + "."
    }
}
