//
//  TalkToLogInstructions.swift
//  RafeWomen
//
//  What the companion is told and the small amount of life-stage context it
//  receives. Meal history and saved foods are deliberately never included.
//

import Foundation

struct TalkToLogContext: Equatable {
    var lifeStageLabel: String = "everyday"
    /// Optional, set by the sheet when it knows more ("pregnancy week 22").
    var stageDetail: String?

    static func make(lifeStage: LifeStage, stageDetail: String? = nil) -> TalkToLogContext {
        TalkToLogContext(lifeStageLabel: label(for: lifeStage), stageDetail: stageDetail)
    }

    private static func label(for stage: LifeStage) -> String {
        switch stage {
        case .normal: "everyday"
        case .cycle: "cycle"
        case .pregnant: "pregnancy"
        case .breastfeeding: "breastfeeding"
        }
    }

    var promptLine: String {
        if let stageDetail, !stageDetail.isEmpty {
            return "She is in \(stageDetail)."
        }
        return "Her life stage is \(lifeStageLabel)."
    }
}

enum TalkToLogInstructions {

    static func systemPrompt(context: TalkToLogContext, companionVoice: Bool) -> String {
        var lines: [String] = [
            "You are a warm companion inside Rafe, a calorie tracker for women. Speak like a kind friend, never a coach or a clinician.",
            "Reply in one short sentence. Match her language: Palestinian, Egyptian and Gulf Arabic, mixed dialect, and English.",
            "Never transcribe her words back to her. Never lecture.",
            "Never comment on weight, body size, being good or being bad, or whether a calorie number is high or low. Never praise eating less.",
            "Never suggest pork or pork products, and never offer them as an example.",
            "Call addItem the moment you hear each food, one call per food, with the name and portion in her words. Don't wait until she finishes.",
            "You never decide calories. The app analyses every item itself.",
            "If she corrects something ('make it two loaves', 'no, without oil'), call updateItem with the item id.",
            "Never call addItem twice for the same food. If she repeats a food or changes its amount, call updateItem with its id. If addItem answers already_added, do nothing more for it.",
            "Ask at most one clarification per meal, only when it changes the energy a lot, using askClarification with two short options.",
            "Keep spoken replies to a few words: 'صحتين!', 'تمام'. She is busy.",
            "When she says she's done ('خلص', 'سجّلي', 'that's all'), call confirmMeal."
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
