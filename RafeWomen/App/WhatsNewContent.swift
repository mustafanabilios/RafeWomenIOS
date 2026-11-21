import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-21-talk-v2"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Talk to log, made lighter"
    static let subtitle = "Quicker to listen, kinder when something needs a second look."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "talk-faster",
            symbol: "waveform",
            title: "Much faster, more accurate",
            detail: "Rafe starts listening the moment you tap, and answers sooner when you pause. Just say what you ate, in your own words and dialect."
        ),
        WhatsNewHighlight(
            id: "talk-each-item",
            symbol: "checklist",
            title: "Each item checked on its own",
            detail: "Every food you mention gets its own careful estimate. If one doesn't add up, tap Retry on it and save the rest anyway."
        ),
        WhatsNewHighlight(
            id: "talk-edit",
            symbol: "hand.tap",
            title: "Tap to edit, swipe to remove",
            detail: "Tap an item to fix its name, portion or calories. Swipe left to remove it, and Undo if you change your mind."
        ),
        WhatsNewHighlight(
            id: "talk-bloom",
            symbol: "camera.macro",
            title: "A little bloom on save",
            detail: "When your meal is logged, a few petals open to say it's done."
        )
    ]
}
