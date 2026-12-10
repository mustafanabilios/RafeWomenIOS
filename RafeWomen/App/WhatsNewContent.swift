import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    static let catalogID = "2026-12-10-v1.0.2"

    static var presentationID: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "15"
        return "\(catalogID)-\(build)"
    }

    static let title = "Fresh from the garden"
    static let subtitle = "A smarter scanner, and a few kind touches."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "barcode-portion",
            symbol: "barcode.viewfinder",
            title: "Scan it, see your portion",
            detail: "Scan a barcode and the calories for your real portion come first: one serving, 100 g or your own amount. One tap adds it to your meal."
        ),
        WhatsNewHighlight(
            id: "nutrition-label",
            symbol: "text.viewfinder",
            title: "Snap any nutrition label",
            detail: "No match for the barcode? Switch to Nutrition label and photograph the table. Rafe reads it on your iPhone and remembers it by its code."
        ),
        WhatsNewHighlight(
            id: "fair-scans",
            symbol: "gift",
            title: "Fair free scans",
            detail: "A free scan is used only when you add the food or open it to adjust, never just for opening the scanner."
        ),
        WhatsNewHighlight(
            id: "garden-marks",
            symbol: "camera.macro",
            title: "Garden numbers you can read",
            detail: "Blooming, light and rest days each have their own small mark in Insights, clear in every theme."
        ),
        WhatsNewHighlight(
            id: "kind-word",
            symbol: "heart",
            title: "A kind word",
            detail: "Leave Rafe a review from You in one tap. Every review is read, every single one."
        )
    ]
}
