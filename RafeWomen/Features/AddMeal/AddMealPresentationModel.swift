//
//  AddMealPresentationModel.swift
//  RafeWomen
//
//  Pure presentation logic for the redesigned Add meal screen: chip
//  parsing, suggestion ranking and recents selection. No side effects
//  and no persistence — everything is derived from the meal history
//  that already exists, so the whole model is unit-testable.
//

import Foundation

struct AddMealPresentationModel {

    /// A lightweight view of one logged meal, decoupled from SwiftData
    /// so the logic below can be tested without a model container.
    struct HistoryEntry: Identifiable {
        let title: String
        let mealType: MealType
        let date: Date
        let id = UUID()

        init(title: String, mealType: MealType, date: Date) {
            self.title = title
            self.mealType = mealType
            self.date = date
        }
    }

    // MARK: - Chip parsing

    /// Splits free text on English and Arabic commas, trims each piece
    /// and drops empties.
    static func textItems(in text: String) -> [String] {
        text
            .components(separatedBy: CharacterSet(charactersIn: ",،"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// A chip is selected when the text, split on commas and trimmed,
    /// contains that item case-insensitively.
    static func isSelected(_ item: String, in text: String) -> Bool {
        let lowered = item.lowercased()
        return textItems(in: text).contains { $0.lowercased() == lowered }
    }

    /// Tapping a chip: appends the item when it is not in the text yet,
    /// removes its first occurrence when it is.
    static func text(byToggling item: String, in text: String, separator: String = listSeparator) -> String {
        isSelected(item, in: text)
            ? removing(item, from: text, separator: separator)
            : adding(item, to: text, separator: separator)
    }

    static func adding(_ item: String, to text: String, separator: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return item }
        return "\(trimmed)\(separator) \(item)"
    }

    static func removing(_ item: String, from text: String, separator: String) -> String {
        let lowered = item.lowercased()
        var items = textItems(in: text)
        if let index = items.firstIndex(where: { $0.lowercased() == lowered }) {
            items.remove(at: index)
        }
        return items.joined(separator: "\(separator) ")
    }

    /// The list separator follows the app language: Arabic comma when
    /// the preferred language is Arabic, English comma otherwise.
    static var listSeparator: String {
        let primary = Locale.preferredLanguages.first ?? ""
        return primary.hasPrefix("ar") ? "،" : ","
    }

    // MARK: - Suggestions

    /// The user's most frequently logged titles for the selected meal
    /// type over the last 60 days, ranked by count then recency. When
    /// history has fewer than three items for that meal type, the rest
    /// of the five chips is filled from the localized default list.
    static func suggestions(
        for mealType: MealType,
        history: [HistoryEntry],
        now: Date = .now,
        limit: Int = 5
    ) -> [String] {
        let windowStart = Calendar.current.date(byAdding: .day, value: -60, to: now) ?? now
        let relevant = history.filter { $0.mealType == mealType && $0.date >= windowStart }

        struct Tally {
            var count = 0
            var latest = Date.distantPast
            var display = ""
        }

        var tallies: [String: Tally] = [:]
        for entry in relevant {
            let key = entry.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            var tally = tallies[key] ?? Tally()
            tally.count += 1
            tally.latest = max(tally.latest, entry.date)
            if tally.display.isEmpty { tally.display = entry.title }
            tallies[key] = tally
        }

        let ranked = tallies.values
            .sorted { lhs, rhs in
                lhs.count != rhs.count ? lhs.count > rhs.count : lhs.latest > rhs.latest
            }
            .prefix(limit)
            .map { $0.display }

        guard ranked.count < 3 else { return Array(ranked) }

        var result = ranked
        for fallback in defaultSuggestions(for: mealType) where result.count < limit {
            let lowered = fallback.lowercased()
            if !result.contains(where: { $0.lowercased() == lowered }) {
                result.append(fallback)
            }
        }
        return result
    }

    /// Small localized defaults per slot, used only when history is thin.
    static func defaultSuggestions(for mealType: MealType) -> [String] {
        switch mealType {
        case .breakfast: return ["Pita bread", "Cheese", "Tea with sugar", "Boiled egg", "Olives"]
        case .lunch: return ["Rice", "Grilled chicken", "Green salad", "Lentil soup", "Bread"]
        case .dinner: return ["Yogurt", "Pita bread", "Tuna", "Omelette", "Cucumber"]
        case .snack: return ["Dates", "Almonds", "Apple", "Tea with sugar", "Biscuits"]
        }
    }

    // MARK: - Recents

    /// The user's latest entries for the selected meal type, newest first.
    static func recents(for mealType: MealType, history: [HistoryEntry], limit: Int = 5) -> [HistoryEntry] {
        history
            .filter { $0.mealType == mealType && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.date > $1.date }
            .prefix(limit)
            .map { $0 }
    }

    /// Human relative date for a recent row ("Yesterday", "2 days ago").
    static func relativeDayLabel(for date: Date, now: Date = .now) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    // MARK: - Example lines

    /// Localized example shown while the field is empty; illustrative
    /// only, never data.
    static func exampleLine(for mealType: MealType) -> String {
        switch mealType {
        case .breakfast: return "e.g. 2 pita breads, a slice of cheese and tea with sugar"
        case .lunch: return "e.g. grilled chicken with rice and a green salad"
        case .dinner: return "e.g. an omelette with pita bread and labneh"
        case .snack: return "e.g. three dates and a cup of tea"
        }
    }
}
