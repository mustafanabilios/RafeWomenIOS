import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-14-widget"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(catalogID)-\(build)"
    }

    static let title = "Your day, on the Home Screen"
    static let subtitle = "A bigger widget, a quicker sip, and a warmer welcome."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "widget-day",
            symbol: "square.grid.2x2.fill",
            title: "Medium and Large widgets",
            detail: "The Rafe widget now comes in Medium and Large. See today's calories, protein, carbs, fat, and a bottle that fills as you drink — in light or dark, following your theme."
        ),
        WhatsNewHighlight(
            id: "widget-actions",
            symbol: "drop.fill",
            title: "Log a sip, or a meal, from the widget",
            detail: "Tap +250 or +500 to add water, or Log meal to open the add-meal sheet. The widget only hands Rafe a request; your data is written in the app."
        ),
        WhatsNewHighlight(
            id: "welcome",
            symbol: "leaf.fill",
            title: "A welcome that starts with you",
            detail: "The first screen now lets you choose Cycle, Pregnancy, Nursing, or Normal, with a calm estimate of the day ahead, before you begin."
        )
    ]
}
