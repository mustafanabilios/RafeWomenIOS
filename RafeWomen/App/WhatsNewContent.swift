import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-15-icloud-sync"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Your garden, in iCloud"
    static let subtitle = "A more private, dependable way to keep Rafe in sync."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "private-sync",
            symbol: "icloud",
            title: "Your garden travels with you",
            detail: "Rafe now keeps your synced data in your private iCloud Drive."
        ),
        WhatsNewHighlight(
            id: "sync-control",
            symbol: "hand.raised",
            title: "Your copy stays yours",
            detail: "Pause syncing whenever you like. Your iCloud copy stays until you choose to delete it."
        ),
        WhatsNewHighlight(
            id: "sharing-paused",
            symbol: "leaf",
            title: "A quieter kind of sharing",
            detail: "Anonymous meal-estimate donations are turned off for now."
        )
    ]
}
