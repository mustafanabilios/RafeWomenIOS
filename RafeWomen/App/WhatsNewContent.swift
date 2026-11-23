import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-23-palettes-sheets"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Try Rafe on, in every color"
    static let subtitle = "Softer little moments, and a Talk to log that holds on to your plate."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "palettes-preview",
            symbol: "paintpalette",
            title: "See each palette first",
            detail: "Swipe through the palettes and watch Home wear each one before you choose. App icons swipe the same way."
        ),
        WhatsNewHighlight(
            id: "bottom-sheets",
            symbol: "rectangle.bottomhalf.inset.filled",
            title: "Gentler little moments",
            detail: "Reminders, permissions and celebrations now rise softly from the bottom, and most can be swiped away."
        ),
        WhatsNewHighlight(
            id: "talk-keeps-plate",
            symbol: "waveform",
            title: "Talk to log keeps your plate",
            detail: "If the connection blinks, Rafe pauses and keeps your foods. Nothing gets added twice, and Rafe asks before letting an unsaved meal go."
        ),
        WhatsNewHighlight(
            id: "talk-editing",
            symbol: "hand.draw",
            title: "Smoother editing",
            detail: "Swipe all the way to remove a food, tap Done on the keyboard to re-analyze, and the keyboard no longer hides your buttons."
        )
    ]
}
