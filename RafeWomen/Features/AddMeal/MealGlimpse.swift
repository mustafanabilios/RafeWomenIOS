//
//  MealGlimpse.swift
//  RafeWomen
//
//  With two pages, Home stays in view while she reviews a meal. This lets
//  the day answer back: the ring and the numbers already show the day with
//  this plate in it, and follow her finger as she changes the portion.
//  Nothing is saved until she saves, and closing puts the day back.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class MealGlimpse {
    static let shared = MealGlimpse()

    enum Source { case answer, review }

    private var answer: HomeDayTotals?
    private var review: HomeDayTotals?

    /// The plate being looked at: the review page if it is open, or the
    /// answer card of the conversation.
    var totals: HomeDayTotals? { review ?? answer }

    func show(_ draft: MealDraft?, from source: Source) {
        let next = draft.map {
            HomeDayTotals(
                calories: $0.calories,
                proteinGrams: $0.proteinGrams,
                carbohydrateGrams: $0.carbohydrateGrams,
                fatGrams: $0.fatGrams
            )
        }
        switch source {
        case .answer: if answer != next { answer = next }
        case .review: if review != next { review = next }
        }
    }

    /// Goes up each time a plate she could see on Home is saved.
    private(set) var landings = 0

    /// Where the plant stands in the window, and whether Home is showing it.
    @ObservationIgnored var plant: CGPoint = .zero
    @ObservationIgnored var isPlantShown = false
    var visiblePlant: CGPoint? { isPlantShown && plant != .zero ? plant : nil }

    /// The plate is in the diary now, so it must not be counted twice.
    func land() {
        let wasSeen = totals != nil
        clear()
        if wasSeen { landings += 1 }
    }

    func clear() {
        if answer != nil { answer = nil }
        if review != nil { review = nil }
    }

    init() {}
}

private struct MealGlimpseSource: ViewModifier {
    let draft: MealDraft?
    let source: MealGlimpse.Source

    func body(content: Content) -> some View {
        content
            .onChange(of: draft, initial: true) { _, next in
                MealGlimpse.shared.show(next, from: source)
            }
            .onDisappear { MealGlimpse.shared.show(nil, from: source) }
    }
}

extension View {
    /// Lets Home show the day with this plate in it.
    func glimpsedOnHome(_ draft: MealDraft?, from source: MealGlimpse.Source) -> some View {
        modifier(MealGlimpseSource(draft: draft, source: source))
    }
}

/// Reads the glimpse in a view of its own, so moving the portion redraws the
/// summary card and nothing else on Home.
struct MealGlimpseReader<Content: View>: View {
    /// Only where Home can be seen behind the sheet.
    let isOn: Bool
    let day: HomeDayTotals
    @ViewBuilder let content: (HomeDayTotals) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let plate = isOn ? MealGlimpse.shared.totals : nil
        let shown = plate.map { day.adding($0) } ?? day
        content(shown)
            .overlay(alignment: .top) {
                if plate != nil {
                    Text("With this meal")
                        .font(.themeSans(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.rafeBrand))
                        .offset(y: -13)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: plate != nil)
    }
}
