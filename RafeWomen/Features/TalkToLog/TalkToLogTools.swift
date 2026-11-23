//
//  TalkToLogTools.swift
//  RafeWomen
//
//  Thin, fast live-session tools. The companion supplies only food names and
//  portions; Rafe's text-analysis pipeline supplies all nutrition values.
//

import Foundation

@MainActor
enum TalkToLogTools {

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

    static var declarations: [[String: Any]] {
        [
            function(
                "addItem",
                "Add one food she just mentioned. Call it the moment you hear each food; do not wait for the end of her sentence. One call per food, once. Never add a food that is already on her plate; use updateItem to change it.",
                properties: [
                    "name": string("The food's name, in the words she used."),
                    "portion": string("The portion in her own words, if she said one.")
                ],
                required: ["name"]
            ),
            function(
                "updateItem",
                "Correct a food or portion already in the meal.",
                properties: [
                    "id": string("The item id returned when it was added."),
                    "name": string("The corrected food name, in her words."),
                    "portion": string("The corrected portion, in her words.")
                ],
                required: []
            ),
            function(
                "removeItem",
                "Remove a food she says she did not eat.",
                properties: [
                    "id": string("The item id returned when it was added."),
                    "name": string("The exact item name when there is no id.")
                ],
                required: []
            ),
            function(
                "askClarification",
                "Ask one short question only when the answer changes the energy a lot (oil or not, sugar or not, one loaf or two). Always give 2 short options.",
                properties: [
                    "prompt": string("One short question in her language."),
                    "options": [
                        "type": "ARRAY",
                        "items": ["type": "STRING"],
                        "maxItems": 3,
                        "description": "Two or three short tappable answers in her language."
                    ],
                    "itemID": string("The related item id, if there is one.")
                ],
                required: ["prompt", "options"]
            ),
            function(
                "confirmMeal",
                "Save the meal when she says she is done.",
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
        var parameters: [String: Any] = ["type": "OBJECT", "properties": properties]
        if !required.isEmpty { parameters["required"] = required }
        return ["name": name, "description": description, "parameters": parameters]
    }

    private static func string(_ description: String) -> [String: Any] {
        ["type": "STRING", "description": description]
    }

    static func handle(_ call: Call, in store: TalkToLogDraftStore) async -> Outcome {
        switch call.name {
        case "addItem":
            guard let name = string(call.args["name"]) else { return Outcome(response: notUnderstood) }
            let change = store.addItem(name: name, portion: string(call.args["portion"]))
            return Outcome(response: itemResponse(change))

        case "updateItem":
            let id = string(call.args["id"])
            let name = string(call.args["name"])
            let portion = string(call.args["portion"])
            guard id != nil || name != nil else { return Outcome(response: notUnderstood) }
            let change = store.updateItem(id: id, name: name, portion: portion)
            guard change.itemID != nil else {
                return Outcome(response: ["ok": false, "status": "not_found"])
            }
            return Outcome(response: itemResponse(change))

        case "removeItem":
            let id = string(call.args["id"])
            let name = string(call.args["name"])
            guard id != nil || name != nil else { return Outcome(response: notUnderstood) }
            let change = store.removeItem(id: id, name: name)
            return Outcome(response: itemResponse(change))

        case "askClarification":
            guard let prompt = string(call.args["prompt"]) else { return Outcome(response: notUnderstood) }
            let options = (call.args["options"] as? [String] ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(3)
            let values = Array(options)
            guard !values.isEmpty else { return Outcome(response: notUnderstood) }
            let itemID = string(call.args["itemID"]).flatMap(UUID.init(uuidString:))
            store.setClarification(.init(prompt: prompt, options: values, itemID: itemID))
            return Outcome(response: ["ok": true])

        case "confirmMeal":
            let slot = string(call.args["mealType"]).flatMap { MealType(rawValue: $0.lowercased()) }
            let result = await store.confirm(mealType: slot)
            switch result.status {
            case .saved:
                return Outcome(
                    response: ["ok": true, "saved": true, "excluded": result.excluded],
                    endsSession: true,
                    savedMeal: true
                )
            case .alreadySaved:
                // She already tapped Save; end quietly without storing it again.
                return Outcome(response: ["ok": true, "saved": true, "excluded": []], endsSession: true, savedMeal: true)
            case .empty:
                return Outcome(response: ["ok": false, "empty": true, "excluded": result.excluded])
            case .saveFailed:
                return Outcome(response: ["ok": false, "retry": true, "excluded": result.excluded])
            }

        default:
            return Outcome(response: ["ok": false, "status": "unknown_tool"])
        }
    }

    private static func itemResponse(_ change: TalkToLogDraftStore.ItemChange) -> [String: Any] {
        var response: [String: Any] = [
            "ok": change.itemID != nil,
            "itemCount": change.itemCount,
            "status": change.status
        ]
        if let itemID = change.itemID { response["itemID"] = itemID.uuidString }
        return response
    }

    private static let notUnderstood: [String: Any] = [
        "ok": false,
        "status": "missing_name_or_id"
    ]

    static func toolResponseMessage(functionResponses: [[String: Any]]) -> [String: Any] {
        ["toolResponse": ["functionResponses": functionResponses]]
    }

    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
