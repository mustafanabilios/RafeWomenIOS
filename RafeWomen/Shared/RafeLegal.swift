import Foundation

enum RafeLegal {
    static let privacyURL = URL(string: "https://rafe-marketing-site.replit.app/privacy/index.html")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    static func renewalDisclosure(price: String, period: String) -> String {
        "\(price) per \(period). Payment is charged to your Apple ID at confirmation. The subscription renews automatically unless it is cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in Settings → Apple ID → Subscriptions."
    }
}
