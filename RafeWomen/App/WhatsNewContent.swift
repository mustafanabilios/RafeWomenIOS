import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-11-16-fresh-in-rafe"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Fresh in Rafe"
    static let subtitle = "A few little touches to make every day feel lighter."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "smoother",
            symbol: "sparkles",
            title: "Smoother everywhere",
            detail: "Switching tabs, logging water and scanning now feel lighter and quicker."
        ),
        WhatsNewHighlight(
            id: "barcodes",
            symbol: "barcode.viewfinder",
            title: "Barcodes from around the world",
            detail: "Products are now found worldwide through Open Food Facts. No match? Snap the nutrition label and Rafe reads it for you."
        ),
        WhatsNewHighlight(
            id: "lock-screen",
            symbol: "lock.iphone",
            title: "Rafe on your Lock Screen",
            detail: "Your calories as a petal ring and your water bottle, one glance away."
        ),
        WhatsNewHighlight(
            id: "control-center",
            symbol: "switch.2",
            title: "One tap from Control Center",
            detail: "Add water, log or snap a meal and log your weight without opening the app."
        ),
        WhatsNewHighlight(
            id: "haptics-sounds",
            symbol: "bell",
            title: "Gentle haptics and little chimes",
            detail: "Three soft chimes made just for Rafe. Turn them off anytime in You \u{2192} Haptics & sounds."
        )
    ]
}
