import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-12-b17"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(catalogID)-\(build)"
    }

    static let title = "Fresh water, fresh look"
    static let subtitle = "A few new things to sip, tap, and slide in Rafe."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "water",
            symbol: "drop.fill",
            title: "A home for your water",
            detail: "Tap the bottle on Home to open your water page: quick pours, a custom amount, your own daily goal, and today's sips at a glance."
        ),
        WhatsNewHighlight(
            id: "water-widget",
            symbol: "square.grid.2x2",
            title: "Water on your Home Screen",
            detail: "With Pro, the Rafe widget shows a little bottle that fills as you drink. Tap it to jump straight to your water page."
        ),
        WhatsNewHighlight(
            id: "portion",
            symbol: "slider.horizontal.3",
            title: "How much did you have?",
            detail: "A new portion slider on the meal review lets you pick from a quarter to double the serving, and the numbers follow along."
        ),
        WhatsNewHighlight(
            id: "icons",
            symbol: "app.badge",
            title: "A new icon, and three more",
            detail: "Rafe has a fresh icon. Choose Meadow Linen, Pearl & Peony, Velvet & Verdigris, or Onyx Night under You → App icon."
        )
    ]
}
