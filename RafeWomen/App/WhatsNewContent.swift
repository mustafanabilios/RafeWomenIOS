import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-12-01-insights-deck"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Your story, in cards"
    static let subtitle = "A new Insights deck, and a gentler way to look at weight."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "insights-deck",
            symbol: "rectangle.stack",
            title: "Insights, as a deck of cards",
            detail: "Your week as garden, macros, rhythm, weight, and a summary. The Summary card is free; the others come with Rafe Pro."
        ),
        WhatsNewHighlight(
            id: "weight-path",
            symbol: "chart.line.uptrend.xyaxis",
            title: "A quieter weight path",
            detail: "Hide the numbers if you like, use the unit you prefer, and check in without a pace to meet if you're pregnant or nursing."
        ),
        WhatsNewHighlight(
            id: "live-links",
            symbol: "link",
            title: "Privacy and Support",
            detail: "In You, Privacy Policy and Support open the live Rafe site."
        )
    ]
}
