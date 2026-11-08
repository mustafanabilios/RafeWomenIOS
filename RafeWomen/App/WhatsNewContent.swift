import Foundation

/// One bullet in the in-app changelog sheet.
struct WhatsNewItem: Identifiable, Equatable {
    let id: String
    let symbol: String
    let text: String
}

/// Changelog copy for the current beta.
/// `id` is a short date/token so each notes package is distinct (for example `"2026-11-08"`).
struct WhatsNewNotes: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [WhatsNewItem]
}

enum WhatsNewCatalog {
    /// Edit this entry (id + bullets) each time Mustafa sends a new zip.
    static let current = WhatsNewNotes(
        id: "2026-11-08",
        title: "What's new in Rafe",
        items: [
            WhatsNewItem(
                id: "palettes",
                symbol: "paintpalette.fill",
                text: "Four palettes now live under You → Appearance: Meadow Linen, Pearl & Peony, Velvet & Verdigris, and Ivory & Onyx for Gardeners."
            ),
            WhatsNewItem(
                id: "weight",
                symbol: "chart.xyaxis.line",
                text: "Weight Journey keeps a gentle chart of your check-ins — not just the last number you logged."
            ),
            WhatsNewItem(
                id: "pdf",
                symbol: "doc.richtext",
                text: "You can export a PDF meal report from You whenever you want a private copy for yourself."
            ),
            WhatsNewItem(
                id: "delete",
                symbol: "hand.raised.fill",
                text: "Clearing data now asks you to hold, so nothing disappears on a single tap."
            )
        ]
    )

    /// Optional keyed archive. Lookup falls back to `current` so the sheet never opens empty.
    static let notesByID: [String: WhatsNewNotes] = [
        current.id: current
    ]

    static var currentBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? "1"
    }

    static func notes(for id: String? = nil) -> WhatsNewNotes {
        if let id, let match = notesByID[id], !match.items.isEmpty {
            return match
        }
        return current
    }
}

enum WhatsNewStore {
    static let lastSeenBuildKey = "rafe.whatsNew.lastSeenBuild"

    static var lastSeenBuild: String? {
        get {
            guard UserDefaults.standard.object(forKey: lastSeenBuildKey) != nil else { return nil }
            return UserDefaults.standard.string(forKey: lastSeenBuildKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: lastSeenBuildKey) }
    }

    static func markCurrentBuildSeen() {
        lastSeenBuild = WhatsNewCatalog.currentBuild
    }

    /// Fresh installs record the build silently while onboarding is still showing.
    /// Updates (including the first launch of this feature on an already-onboarded profile)
    /// return notes to present once. Call `markCurrentBuildSeen()` after the sheet goes away.
    static func notesIfNeeded(hasCompletedOnboarding: Bool) -> WhatsNewNotes? {
        let current = WhatsNewCatalog.currentBuild
        let seen = lastSeenBuild

        if !hasCompletedOnboarding {
            if seen == nil {
                lastSeenBuild = current
            }
            return nil
        }

        let shouldShow: Bool
        if seen == nil {
            // Existing user updating from a build that did not have What's New.
            shouldShow = true
        } else {
            shouldShow = seen != current
        }

        guard shouldShow else { return nil }
        let notes = WhatsNewCatalog.notes()
        guard !notes.items.isEmpty else {
            lastSeenBuild = current
            return nil
        }
        return notes
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
