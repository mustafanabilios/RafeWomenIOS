//
//  InsightsSheetBody.swift
//  RafeWomen
//
//  What the sheet draws from each prepared card state. Empty, locked and
//  failed cards share one calm message body.
//

import SwiftUI

struct InsightsSheetBody: View, Equatable {
    let content: InsightsSheetContent
    @Binding var macroExtraGrams: Int
    @Binding var macroRange: MacrosCardRange
    let reduceMotion: Bool
    let onRetry: () -> Void
    let onOpenLightnessPath: () -> Void
    let onSelectSummaryTile: (SummaryTileModel) -> Void

    static func == (lhs: InsightsSheetBody, rhs: InsightsSheetBody) -> Bool {
        lhs.content == rhs.content
            && lhs.macroExtraGrams == rhs.macroExtraGrams
            && lhs.macroRange == rhs.macroRange
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            DeferredSection(placeholderHeight: placeholderHeight) {
                bodyContent
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var bodyContent: some View {
        switch content {
        case .summary(let model):
            SummaryCardSheet(model: model, onSelectTile: onSelectSummaryTile)
        case .garden(let model):
            GardenCardSheet(model: model, reduceMotion: reduceMotion)
        case .macros(let model):
            MacrosCardSheet(model: model, range: $macroRange, extraGrams: $macroExtraGrams, reduceMotion: reduceMotion)
        case .weight(let model):
            WeightCardSheet(model: model, onOpenLightnessPath: onOpenLightnessPath)
        case .rhythm(let model):
            RhythmCardSheet(model: model)
        case .placeholder(let card):
            InsightsPlaceholderSheetBody(content: card)
        case .message(let title, let message, let nextStep, let actionTitle):
            InsightsMessageSheetBody(
                title: title,
                message: message,
                nextStep: nextStep,
                actionTitle: actionTitle,
                action: onRetry
            )
        }
    }

    private var placeholderHeight: CGFloat {
        switch content {
        case .summary: 620
        case .garden: 900
        case .macros: 760
        case .weight: 1_100
        case .rhythm: 820
        case .placeholder: 460
        case .message: 220
        }
    }
}

/// Empty, locked and failed all speak in one quiet voice.
struct InsightsMessageSheetBody: View {
    let title: String
    let message: String
    let nextStep: String?
    let actionTitle: String?
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.rafeSerif(23, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .font(.rafeSans(13.5, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)

            if let nextStep {
                Text(nextStep)
                    .font(.rafeSans(13, .medium))
                    .foregroundStyle(InsightsDeckPalette.cream.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle {
                Button(actionTitle, action: action)
                    .font(.rafeSans(13, .semibold))
                    .foregroundStyle(InsightsDeckPalette.pine)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(InsightsDeckPalette.mintGlow))
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
