import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-10-final"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(catalogID)-\(build)"
    }

    static let title = "Your garden, level by level"
    static let subtitle = "A few new things to grow into with Rafe."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "levels",
            symbol: "leaf",
            title: "Levels",
            detail: "Every meal you log grows your garden through 8 levels."
        ),
        WhatsNewHighlight(
            id: "themes",
            symbol: "paintpalette",
            title: "Earn themes as you go",
            detail: "Pearl & Peony at Level 4, Ivory & Onyx at Level 5, Velvet & Verdigris at Level 7, or buy any of them once."
        ),
        WhatsNewHighlight(
            id: "pro-gift",
            symbol: "gift",
            title: "A month of Pro, on us",
            detail: "Reach Level 6 (500 meals) and get one month of Rafe Pro."
        ),
        WhatsNewHighlight(
            id: "your-choice",
            symbol: "hand.raised",
            title: "Your privacy, your choice",
            detail: "Rafe now asks before sending a meal to its AI estimate service, and you can turn it off anytime in You."
        )
    ]
}
