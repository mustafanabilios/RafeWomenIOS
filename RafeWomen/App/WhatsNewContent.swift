import Foundation

struct WhatsNewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

enum WhatsNewContent {
    /// One per version with news. She sees a sheet once, not once per build.
    static let catalogID = "v1.0.10"

    static var presentationID: String { catalogID }

    static let title = "Your plate, food by food"
    static let subtitle = "Adding a meal is quicker, and easier to put right."

    static let highlights: [WhatsNewHighlight] = [
        WhatsNewHighlight(
            id: "photo",
            symbol: "camera",
            title: "Your photo answers right away",
            detail: "One tap takes the picture, and each food is written on it as soon as Rafe sees it. No food in the photo? It says so."
        ),
        WhatsNewHighlight(
            id: "one-food",
            symbol: "plusminus",
            title: "Change one food, not the whole meal",
            detail: "Tap a food in the review: a little less, a little more, or take it off the plate. Each has its own numbers, and the total follows."
        ),
        WhatsNewHighlight(
            id: "barcode",
            symbol: "barcode.viewfinder",
            title: "The scanner knows a can from a bag",
            detail: "Drinks are counted in ml, a small pack can be added whole, and your usual amount comes first. A QR code beside the barcode no longer gets in the way."
        ),
        WhatsNewHighlight(
            id: "label",
            symbol: "text.viewfinder",
            title: "A pack nobody knows? Show its label",
            detail: "Hold the camera over the nutrition table, in English, Arabic and more. The numbers fill in by themselves, and Rafe knows that pack next time."
        ),
        WhatsNewHighlight(
            id: "sooner",
            symbol: "bolt",
            title: "Answers come sooner",
            detail: "When one line is slow, Rafe asks another at the same time. If nobody answers, it says so, keeps your words or photo, and you can try again."
        ),
        WhatsNewHighlight(
            id: "touches",
            symbol: "leaf",
            title: "Small fixes and touches",
            detail: "Amounts follow the serving size, and photos are no longer lost when an estimate doesn't finish."
        )
    ]
}
