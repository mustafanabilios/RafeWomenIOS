//
//  InsightsDeckModel.swift
//  RafeWomen
//
//  One CardState per poster. Each ready card and the Summary are composed
//  from the same snapshot. Pure: the builder takes a snapshot and settings.
//

import Foundation

/// What a ready card hands its sheet.
enum InsightsCardModel: Equatable {
    case summary(SummaryCardModel)
    case garden(GardenCardModel)
    case macros(MacrosCardModel)
    case weight(WeightCardModel)
    case rhythm(RhythmCardModel)
    case placeholder(InsightsDeckCardContent)
}

/// What the sheet draws, whichever state the card is in.
enum InsightsSheetContent: Equatable {
    case summary(SummaryCardModel)
    case garden(GardenCardModel)
    case macros(MacrosCardModel)
    case weight(WeightCardModel)
    case rhythm(RhythmCardModel)
    case placeholder(InsightsDeckCardContent)
    case message(title: String, message: String, nextStep: String?, actionTitle: String?)
}

struct InsightsDeckModel: Equatable {
    var states: [InsightsCardID: CardState<InsightsCardModel>]
    var isPro: Bool

    func state(for card: InsightsCardID) -> CardState<InsightsCardModel> {
        states[card] ?? .loading
    }

    static var loading: InsightsDeckModel {
        var states: [InsightsCardID: CardState<InsightsCardModel>] = [:]
        for card in InsightsCardID.allCases { states[card] = .loading }
        return InsightsDeckModel(states: states, isPro: false)
    }

    static var failed: InsightsDeckModel {
        var states: [InsightsCardID: CardState<InsightsCardModel>] = [:]
        for card in InsightsCardID.allCases { states[card] = .failed }
        return InsightsDeckModel(states: states, isPro: false)
    }
}

enum InsightsDeckModelBuilder {

    static func build(
        snapshot: SixtyDaysSnapshot,
        isPro: Bool,
        now: Date,
        calendar: Calendar = .current,
        weightEntries: [WeightRecord] = [],
        weightGoalKilograms: Double? = nil,
        locale: Locale = .current
    ) -> InsightsDeckModel {
        let windowDays = InsightsDeckAccess.historyWindowDays(isPro: isPro)
        var states: [InsightsCardID: CardState<InsightsCardModel>] = [:]

        // Build the four source states before composing their digest.
        for card in InsightsCardID.allCases where card != .summary {
            let access = InsightsDeckAccess.access(
                for: card,
                isPro: isPro,
                summaryFree: PlanConfig.insightsDeckSummaryFree
            )
            guard access == .open else {
                // A locked card's builder never runs (RULES A6).
                states[card] = .locked(LockedReason(
                    title: card.title,
                    message: "Every Insights card is part of Rafe Pro."
                ))
                continue
            }

            switch card {
            case .summary:
                continue
            case .garden:
                states[card] = GardenCardBuilder
                    .build(snapshot: snapshot, windowDays: windowDays, now: now, calendar: calendar)
                    .map(InsightsCardModel.garden)
            case .macros:
                states[card] = MacrosCardBuilder
                    .build(snapshot: snapshot, now: now, calendar: calendar)
                    .map(InsightsCardModel.macros)
            case .weight:
                states[card] = WeightCardBuilder
                    .build(
                        entries: weightEntries,
                        stage: snapshot.currentStage,
                        now: now,
                        goalKilograms: weightGoalKilograms,
                        calendar: calendar
                    )
                    .map(InsightsCardModel.weight)
            case .rhythm:
                states[card] = RhythmCardBuilder
                    .build(snapshot: snapshot, now: now, calendar: calendar)
                    .map(InsightsCardModel.rhythm)
            }
        }

        let summaryAccess = InsightsDeckAccess.access(
            for: .summary,
            isPro: isPro,
            summaryFree: PlanConfig.insightsDeckSummaryFree
        )
        guard summaryAccess == .open else {
            states[.summary] = .locked(LockedReason(
                title: InsightsCardID.summary.title,
                message: "Every Insights card is part of Rafe Pro."
            ))
            return InsightsDeckModel(states: states, isPro: isPro)
        }

        let today = calendar.startOfDay(for: now)
        let availableDays = snapshot.days
            .filter { calendar.startOfDay(for: $0.date) <= today }
            .sorted { calendar.startOfDay(for: $0.date) < calendar.startOfDay(for: $1.date) }
        let statistics = SummaryWindowStatistics.calculate(
            days: availableDays,
            historyDays: windowDays,
            now: now,
            calendar: calendar,
            goalProteinGrams: snapshot.goalProtein,
            goalCarbsGrams: snapshot.goalCarbs,
            goalFatGrams: snapshot.goalFat,
            includeGardenDetails: isPro,
            includeWeeklyMacros: isPro
        )
        let summary = SummaryComposer.compose(
            cardStates: states,
            statistics: statistics,
            stage: snapshot.currentStage,
            isPro: isPro,
            now: now,
            calendar: calendar,
            locale: locale
        )
        states[.summary] = .ready(.summary(summary))

        return InsightsDeckModel(states: states, isPro: isPro)
    }
}
