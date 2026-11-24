import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-24-first-run"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "A gentler first week"
    static let subtitle = "Your first plate is easier to start, and your garden can come home."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "first-plate",
            symbol: "fork.knife",
            title: "Your first plate",
            detail: "On an empty Home, Type, Snap, or Say is right there — a quiet way to log your first meal."
        ),
        WhatsNewHighlight(
            id: "quiet-start",
            symbol: "leaf",
            title: "A quieter start",
            detail: "Rafe Pro waits until you've logged a few meals, and only then in a later session, as a soft sheet you can dismiss."
        ),
        WhatsNewHighlight(
            id: "welcome-back",
            symbol: "icloud",
            title: "Welcome back",
            detail: "If your garden is in iCloud, you can continue with your previous settings or start again."
        ),
        WhatsNewHighlight(
            id: "one-number",
            symbol: "flame",
            title: "One calorie number",
            detail: "Your daily target is the same on every screen, with a safer goal if you're pregnant or nursing."
        )
    ]
}
