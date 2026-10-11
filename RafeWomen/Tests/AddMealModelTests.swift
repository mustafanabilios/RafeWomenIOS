//
//  AddMealModelTests.swift
//  RafeWomen
//
//  Unit tests for the Add meal presentation model: chip parsing
//  (English and Arabic commas, duplicates, case-insensitivity) and
//  suggestion ranking with fallback. This environment has no standalone
//  test bundle, so the suite follows the same collected-assertions
//  pattern as NutritionCalculatorTests and runs on every DEBUG launch.
//

import Foundation

enum AddMealModelTests {

    @discardableResult
    static func runAll() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name) }
        }

        // MARK: Parsing

        expect(AddMealPresentationModel.textItems(in: "Pita bread, cheese, tea")
                == ["Pita bread", "cheese", "tea"],
               "parse: english commas split and trim")
        expect(AddMealPresentationModel.textItems(in: "خبز، جبن")
                == ["خبز", "جبن"],
               "parse: arabic comma splits")
        expect(AddMealPresentationModel.textItems(in: " , Pita ,, ")
                == ["Pita"],
               "parse: empty segments are dropped")

        // MARK: Selection

        expect(AddMealPresentationModel.isSelected("CHEESE", in: "pita bread, Cheese"),
               "selection: case-insensitive match")
        expect(!AddMealPresentationModel.isSelected("cheese", in: "pita bread"),
               "selection: absent item is not selected")
        expect(AddMealPresentationModel.isSelected("خبز", in: "خبز، جبن"),
               "selection: works with arabic comma text")

        // MARK: Toggling (explicit separators keep the tests deterministic)

        expect(AddMealPresentationModel.text(byToggling: "Olives", in: "Cheese", separator: ",")
                == "Cheese, Olives",
               "toggle: appends to existing text")
        expect(AddMealPresentationModel.text(byToggling: "Dates", in: "   ", separator: ",")
                == "Dates",
               "toggle: fills an empty field")
        expect(AddMealPresentationModel.text(byToggling: "cheese", in: "Pita, Cheese, Tea", separator: ",")
                == "Pita, Tea",
               "toggle: removes the selected item case-insensitively")
        expect(AddMealPresentationModel.text(byToggling: "خبز", in: "خبز، جبن", separator: "،")
                == "جبن",
               "toggle: removes with arabic separator")

        // MARK: Suggestions

        let now = Date(timeIntervalSince1970: 1_000_000_000)
        func entry(_ title: String, _ mealType: MealType, daysAgo: Int) -> AddMealPresentationModel.HistoryEntry {
            let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            return .init(title: title, mealType: mealType, date: date)
        }

        let history = [
            entry("Pita bread", .breakfast, daysAgo: 1),
            entry("pita bread", .breakfast, daysAgo: 9),   // same item, different case
            entry("Cheese", .breakfast, daysAgo: 2),
            entry("Rice", .lunch, daysAgo: 1)
        ]

        let breakfast = AddMealPresentationModel.suggestions(for: .breakfast, history: history, now: now)
        expect(breakfast.first == "Pita bread", "suggestions: the most frequent item ranks first")
        expect(breakfast.contains("Cheese"), "suggestions: second item is included")
        expect(breakfast.contains("Tea with sugar"), "suggestions: defaults fill thin history")
        expect(breakfast.count == 5, "suggestions: thin history is filled up to five")
        expect(!breakfast.contains("Rice"), "suggestions: other meal types are excluded")

        let lunch = AddMealPresentationModel.suggestions(for: .lunch, history: history, now: now)
        expect(lunch.first == "Rice", "suggestions: lunch history ranks for lunch")
        expect(lunch.contains("Grilled chicken"), "suggestions: lunch defaults fill the rest")

        // Rich history (three or more distinct items) is not padded.
        let richHistory = history + [
            entry("Boiled egg", .breakfast, daysAgo: 3),
            entry("Olives", .breakfast, daysAgo: 4)
        ]
        let rich = AddMealPresentationModel.suggestions(for: .breakfast, history: richHistory, now: now)
        expect(rich.count == 4 && !rich.contains("Tea with sugar"),
               "suggestions: three or more history items are not padded")

        // Empty history falls back to the full default list.
        let empty = AddMealPresentationModel.suggestions(for: .dinner, history: [], now: now)
        expect(empty == AddMealPresentationModel.defaultSuggestions(for: .dinner),
               "suggestions: empty history uses the defaults")

        // MARK: Recents

        let recents = AddMealPresentationModel.recents(for: .breakfast, history: history)
        expect(recents.count == 3, "recents: only the selected meal type, capped")
        expect(recents.first?.title == "Pita bread", "recents: newest first")
        expect(AddMealPresentationModel.recents(for: .snack, history: history).isEmpty,
               "recents: empty for a slot with no history")

        // MARK: Report

        if failures.isEmpty {
            print("[RafeTests] AddMealModelTests: all passed.")
        } else {
            for failure in failures {
                print("[RafeTests] FAIL: \(failure)")
            }
        }
        // Failures are reported in the console but never crash the app:
        // this suite runs inside the production launch path, where a
        // failing assertion would kill the app the moment it opens.
        return failures
    }
}
