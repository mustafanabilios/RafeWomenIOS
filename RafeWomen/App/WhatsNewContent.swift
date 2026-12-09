import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-12-09-v1.0.1"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Fresh from the garden"
    static let subtitle = "Six small things that make Rafe easier to live with."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "meal-stem",
            symbol: "leaf",
            title: "Every meal, a growing stem",
            detail: "Tap a meal on Home and it opens into a stem. Each leaf is one item, sized to what you logged, and together they always add up to the meal."
        ),
        WhatsNewHighlight(
            id: "widget-water",
            symbol: "drop",
            title: "Water without opening Rafe",
            detail: "+250 and +500 on the Home Screen widget now add water right there. The widget updates in place and Rafe saves it next time you open the app."
        ),
        WhatsNewHighlight(
            id: "amounts",
            symbol: "scalemass",
            title: "Your amounts, in your words",
            detail: "200 g, 200 gr, 200 grams, 200 جرام or 200 غرام all mean the same meal now. Rafe reads amounts the same way in 10 languages."
        ),
        WhatsNewHighlight(
            id: "insights-theme",
            symbol: "paintpalette",
            title: "Insights in your colours",
            detail: "The Insights deck follows your theme and light or dark mode, and the meals in a Garden day stay easy to read in every theme."
        ),
        WhatsNewHighlight(
            id: "garden-calendar",
            symbol: "calendar",
            title: "A Garden you can read",
            detail: "Every day shows its date, one petal is one meal, and each bloom stays in its own square."
        ),
        WhatsNewHighlight(
            id: "polish",
            symbol: "sparkles",
            title: "Small polish",
            detail: "The Home ring sits centred in Meadow, and the “Estimated by AI” badge no longer covers the meal name."
        )
    ]
}
