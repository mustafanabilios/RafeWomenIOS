import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-20-garden-talk"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Something new is growing"
    static let subtitle = "A little garden of your own, and a softer way to log."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "garden",
            symbol: "leaf",
            title: "A seed of your own",
            detail: "A little seed is planted on Home. Keep logging and it grows with you, into a tree over the year. Prefer it hidden? You \u{2192} Appearance \u{2192} Garden."
        ),
        WhatsNewHighlight(
            id: "talk-to-log",
            symbol: "waveform",
            title: "Talk to log",
            detail: "Just tell Rafe what you ate, like talking to a friend, in your own words and dialect. It asks if something is unclear, you can correct it by voice, then it logs it."
        ),
        WhatsNewHighlight(
            id: "talk-free",
            symbol: "sparkles",
            title: "Three free talks",
            detail: "Your first 3 voice logs are on us. After that, Talk to log is part of Pro."
        )
    ]
}
