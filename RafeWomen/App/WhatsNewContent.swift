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
        id: "2026-11-08-b",
        title: "What's new in Rafe",
        items: [
            WhatsNewItem(
                id: "patron-plans",
                symbol: "leaf.fill",
                text: "Rafe Patron plans now load properly — pick weekly, monthly or yearly and subscribe right from the new page."
            ),
            WhatsNewItem(
                id: "premium-sync",
                symbol: "checkmark.seal.fill",
                text: "Once you subscribe, Pro unlocks everywhere in the app straight away, and Restore Purchases finds your plan again."
            ),
            WhatsNewItem(
                id: "polish",
                symbol: "sparkles",
                text: "A little polish here and there to keep your garden feeling calm and steady."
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
