import Foundation

enum RafeLegal {
    /// Rafe's pages on the site of all his apps. `release/<version>/app-store.json`
    /// ("links") holds the same addresses for the App Store page.
    static let privacyURL = URL(string: "https://mnapp.pages.dev/rafe/privacy")!
    static let supportURL = URL(string: "https://mnapp.pages.dev/rafe/support")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// Open Food Facts attribution: the database is ODbL, contents DbCL.
    static let openFoodFactsURL = URL(string: "https://world.openfoodfacts.org")!
    static let openFoodFactsLicenseURL = URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!

    static func renewalDisclosure(price: String, period: String) -> String {
        "\(price) per \(period). Payment is charged to your Apple ID at confirmation. The subscription renews automatically unless it is cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in Settings → Apple ID → Subscriptions."
    }
}
