//
//  TalkToLogTools.swift
//  RafeWomen
//
//  The model's hands. Every tool lands on the live MealDraft and nothing
//  else: the model carries names and portions, `TalkToLogNutrition` decides
//  the numbers, and no tool result ever contains a calorie.
//

import Foundation

enum TalkToLogTools {

    /// What one tool call did, and whether it closed the session.
    struct Outcome {
        var response: [String: Any]
        var endsSession = false
        var savedMeal = false
    }

    struct Call {
        let id: String
        let name: String
        let args: [String: Any]
    }

    // MARK: - Declarations

    /// Sent in the live session setup. Descriptions are deliberately plain:
    /// this is a conversation, not a schema tour.
    static var declarations: [[String: Any]] {
        [
            function(
                "addItem",
                "Add one food she just mentioned to the meal.",
                properties: [
                    "name": string("The food's name, in the words she used."),
                    "portion": string("The portion in her own words, like 'a small bowl' or 'two slices'. Leave out if she did not say.")
                ],
                required: ["name"]
            ),
            function(
                "updateItem",
                "Change an item that is already in the meal: a new portion, or a corrected name.",
                properties: [
                    "id": string("The item id returned when it was added. Use it whenever you have it."),
                    "name": string("The item's current name, to find it when there is no id. If you also send an id, this is the new name."),
                    "portion": string("The corrected portion in her words.")
                ],
                required: []
            ),
            function(
                "removeItem",
                "Take an item out of the meal.",
                properties: [
                    "id": string("The item id returned when it was added."),
                    "name": string("The item's name, when there is no id.")
                ],
                required: []
            ),
            function(
                "askClarification",
                "Ask one short question, only when the answer changes the meal's energy.",
                properties: [
                    "prompt": string("One short sentence, in her language, that she will hear or read.")
                ],
                required: ["prompt"]
            ),
            function(
                "confirmMeal",
                "Save the meal. Call this when she is done and agrees.",
                properties: [
                    "mealType": [
                        "type": "STRING",
                        "description": "Only when she named the slot.",
                        "enum": ["breakfast", "lunch", "dinner", "snack"]
                    ]
                ],
                required: []
            )
        ]
    }

    private static func function(
        _ name: String,
        _ description: String,
        properties: [String: Any],
        required: [String]
    ) -> [String: Any] {
        var parameters: [String: Any] = [
            "type": "OBJECT",
            "properties": properties
        ]
        if !required.isEmpty { parameters["required"] = required }
        return [
            "name": name,
            "description": description,
            "parameters": parameters
        ]
    }

    private static func string(_ description: String) -> [String: Any] {
        ["type": "STRING", "description": description]
    }

    // MARK: - Dispatch

    @MainActor
    static func handle(_ call: Call, in store: TalkToLogDraftStore) -> Outcome {
        switch call.name {
        case "addItem":
            let name = string(call.args["name"]) ?? ""
            let portion = string(call.args["portion"])
            guard !name.isEmpty else { return Outcome(response: notUnderstood) }
            let change = store.addItem(name: name, portion: portion)
            return Outcome(response: itemResponse(
                change,
                extra: change.resolved
                    ? [:]
                    : ["note": "Rafe has no numbers for this food yet. Ask one short question about what it was, then call updateItem with her answer."]
            ))

        case "updateItem":
            let id = string(call.args["id"])
            let name = string(call.args["name"])
            let portion = string(call.args["portion"])
            guard id != nil || name != nil else { return Outcome(response: notUnderstood) }
            let change = store.updateItem(id: id, name: name, portion: portion)
            guard change.itemID != nil else {
                return Outcome(response: ["ok": false, "note": "No item matched. Add it again with addItem."])
            }
            return Outcome(response: itemResponse(change, extra: [:]))

        case "removeItem":
            let id = string(call.args["id"])
            let name = string(call.args["name"])
            guard id != nil || name != nil else { return Outcome(response: notUnderstood) }
            let change = store.removeItem(id: id, name: name)
            return Outcome(response: itemResponse(change, extra: [:]))

        case "askClarification":
            let prompt = string(call.args["prompt"]) ?? ""
            guard !prompt.isEmpty else { return Outcome(response: notUnderstood) }
            store.setCaption(prompt)
            return Outcome(response: ["ok": true])

        case "confirmMeal":
            let slot = string(call.args["mealType"]).flatMap { MealType(rawValue: $0.lowercased()) }
            let result = store.confirm(mealType: slot)
            switch result.status {
            case .saved:
                return Outcome(response: ["ok": true, "saved": true], endsSession: true, savedMeal: true)
            case .needsResolution:
                return Outcome(response: [
                    "ok": false,
                    "saved": false,
                    "needsClarification": true,
                    "unresolved": result.unresolved
                ])
            case .empty:
                return Outcome(response: ["ok": false, "saved": false, "empty": true])
            case .saveFailed:
                return Outcome(response: ["ok": false, "saved": false, "retry": true])
            }

        default:
            return Outcome(response: ["ok": false, "note": "Unknown tool."])
        }
    }

    /// Results carry identity and portion only — never energy.
    private static func itemResponse(_ change: TalkToLogDraftStore.ItemChange, extra: [String: Any]) -> [String: Any] {
        var response: [String: Any] = [
            "ok": change.itemID != nil,
            "resolved": change.resolved,
            "itemCount": change.itemCount
        ]
        if let itemID = change.itemID { response["itemID"] = itemID.uuidString }
        for (key, value) in extra { response[key] = value }
        return response
    }

    private static let notUnderstood: [String: Any] = [
        "ok": false,
        "note": "That call was missing a name or an id."
    ]

    // MARK: - Wire format

    static func toolResponseMessage(functionResponses: [[String: Any]]) -> [String: Any] {
        ["toolResponse": ["functionResponses": functionResponses]]
    }

    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
