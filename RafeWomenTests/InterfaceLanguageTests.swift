import Foundation
import Testing
@testable import RafeWomen

/// Rafe's interface is written in English only. A single translation into
/// a right-to-left language (one Arabic string did this in 1.0.5) makes
/// iOS run the whole app right-to-left on that iPhone, with English words
/// mirrored and letters of drawn titles reversed. Add a language only with
/// the whole interface translated.
struct InterfaceLanguageTests {
    @Test func appShipsEnglishOnly() {
        let rightToLeft = ["ar", "he", "fa", "ur"]
        let shipped = Bundle.main.localizations
        for language in rightToLeft {
            #expect(!shipped.contains(language), "\(language) would flip the whole app right-to-left")
        }
    }
}
