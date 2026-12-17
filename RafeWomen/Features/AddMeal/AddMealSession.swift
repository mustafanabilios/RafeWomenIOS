//
//  AddMealSession.swift
//  RafeWomen
//
//  One opening of Add meal, measured for the layout test: when it opened,
//  what she tapped, whether and how a meal got logged, and how long she
//  stayed. Talk hands the session on, so a meal spoken right after still
//  counts for the layout she came from.
//

import Foundation

@MainActor
final class AddMealSession {
    private(set) static var current: AddMealSession?

    let layout: AddMealLayout
    let counted: Bool
    let openedAt = Date()
    private var loggedMeals = 0
    private var handedToTalk = false

    private init(layout: AddMealLayout, counted: Bool) {
        self.layout = layout
        self.counted = counted
    }

    /// Properties on every event: the layout, under PostHog's experiment
    /// property name when she is part of the test.
    private var base: [String: Any] {
        var properties: [String: Any] = ["layout": layout.rawValue, "counted": counted]
        if counted { properties["$feature/\(RafeExperiment.addMealLayout.rawValue)"] = layout.rawValue }
        return properties
    }

    private var secondsOpen: Double {
        (Date().timeIntervalSince(openedAt) * 10).rounded() / 10
    }

    // MARK: Lifecycle

    static func begin(layout: AddMealLayout, counted: Bool, mealSlot: String) {
        // A session handed to Talk that never logged ends here, unlogged.
        current?.finish()
        let session = AddMealSession(layout: layout, counted: counted)
        current = session
        var properties = session.base
        properties["meal_slot"] = mealSlot
        RafeAnalytics.capture("add_meal_opened", properties)
    }

    /// Add meal left the screen. Unless she went on to Talk, that is the
    /// end of the session.
    static func sheetClosed() {
        guard let session = current, !session.handedToTalk else { return }
        session.finish()
    }

    static func tapped(_ control: String) {
        guard let session = current else { return }
        if control == "talk" { session.handedToTalk = true }
        var properties = session.base
        properties["control"] = control
        properties["seconds_open"] = session.secondsOpen
        RafeAnalytics.capture("add_meal_tap", properties)
    }

    /// Every meal saved from Add meal (and from Talk opened from it) passes
    /// through MealReviewView.log, which reports here.
    static func mealLogged(source: MealSource) {
        guard let session = current else { return }
        session.loggedMeals += 1
        var properties = session.base
        properties["method"] = source.rawValue
        properties["seconds_to_log"] = session.secondsOpen
        properties["meal_number"] = session.loggedMeals
        RafeAnalytics.capture("add_meal_logged", properties)
        if session.handedToTalk { session.finish() }
    }

    private func finish() {
        var properties = base
        properties["logged"] = loggedMeals > 0
        properties["seconds_open"] = secondsOpen
        properties["went_to_talk"] = handedToTalk
        RafeAnalytics.capture("add_meal_closed", properties)
        if Self.current === self { Self.current = nil }
    }
}
