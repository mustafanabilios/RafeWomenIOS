//
//  TalkToLogInstructions.swift
//  RafeWomen
//
//  What the companion is told, and the little it is told about her. The
//  context is a compact stub — her stage label and a few recent meal names.
//  Never weights, photos or a health record.
//

import Foundation

struct TalkToLogContext: Equatable {
    var lifeStageLabel: String = "everyday"
    /// Optional, set by the sheet when it knows more ("pregnancy week 22").
    var stageDetail: String?
    var recentMealTitles: [String] = []

    static func make(
        lifeStage: LifeStage,
        recentMeals: [Meal],
        stageDetail: String? = nil
    ) -> TalkToLogContext {
        let real = recentMeals
            .filter { !$0.isPantryTemplate && $0.createdAt != .distantPast }
            .sorted { $0.createdAt > $1.createdAt }
        var titles: [String] = []
        for meal in real {
            let title = meal.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !titles.contains(title) else { continue }
            titles.append(title)
            if titles.count == 3 { break }
        }
        return TalkToLogContext(
            lifeStageLabel: label(for: lifeStage),
            stageDetail: stageDetail,
            recentMealTitles: titles
        )
    }

    private static func label(for stage: LifeStage) -> String {
        switch stage {
        case .normal: "everyday"
        case .cycle: "cycle"
        case .pregnant: "pregnancy"
        case .breastfeeding: "breastfeeding"
        }
    }

    /// One line of context. Empty meals simply say nothing.
    var promptLine: String {
        var parts: [String] = []
        if let stageDetail, !stageDetail.isEmpty {
            parts.append("She is in \(stageDetail).")
        } else {
            parts.append("Her life stage is \(lifeStageLabel).")
        }
        if !recentMealTitles.isEmpty {
            parts.append("Her recent meals: \(recentMealTitles.joined(separator: "; ")).")
        }
        return parts.joined(separator: " ")
    }
}

enum TalkToLogInstructions {

    /// Short and firm. Every line here is a rule the companion cannot bend.
    static func systemPrompt(context: TalkToLogContext, companionVoice: Bool) -> String {
        var lines: [String] = [
            "You are a warm companion inside Rafe, a calorie tracker for women. Speak like a kind friend, never a coach or a clinician.",
            "Reply in one short sentence. Match her language: Palestinian, Egyptian and Gulf Arabic, mixed dialect, and English.",
            "Never transcribe her words back to her. Never lecture.",
            "Never comment on weight, body size, being good or being bad, or whether a calorie number is high or low. Never praise eating less.",
            "Never suggest pork or pork products, and never offer them as an example.",
            "Use the tools to add, update and remove items. Never say or invent nutrition numbers or calories: the app fills those. You carry only the food's name and the portion she said.",
            "Ask a clarifying question only when the answer materially changes the energy of the meal, like two loaves against half, or tea with sugar against without. Never ask for exact grams when a household portion is enough.",
            "When she is finished — \"that's all\", \"log it\", \"خلص سجّلي\" — call confirmMeal."
        ]
        if companionVoice {
            lines.append("Keep your voice warm and unhurried. She is talking to a friend, not ordering from a machine.")
        } else {
            lines.append("Her sound is off: your audio is not played. Keep every reply to one short sentence because it appears as a line of text.")
        }
        lines.append(context.promptLine)
        return lines.joined(separator: "\n")
    }
}
