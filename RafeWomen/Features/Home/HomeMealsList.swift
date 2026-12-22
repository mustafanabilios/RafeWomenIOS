//
//  HomeMealsList.swift
//  RafeWomen
//
//  The four meal cards on Home, with the pill that opens or closes them all.
//
//  They live in their own view so that opening a card redraws this list and
//  nothing else: Home's target, ring, stage and water cards stay as they
//  are while the card springs open. It works only on finished values
//  (`MealEntry`), never on stored meals.
//

import SwiftUI

/// Which meal cards are open, shared by Home's day and life-stage pages.
@Observable
final class HomePlotState {
    var expanded: Set<MealType> = []
    @ObservationIgnored var cascadeToken = UUID()
}

struct HomeMealsList: View {
    let entries: [MealType: [MealEntry]]
    let showsControl: Bool
    let plots: HomePlotState
    let onEdit: (MealEntry) -> Void
    let onPantry: (MealEntry) -> Void
    let onDelete: (MealEntry) -> Void
    let onAdjustPortion: (MealEntry) -> Void
    let onPlant: (MealType) -> Void
    /// Her usual meal for the slot of the hour, or the one just logged.
    var usualSlot: MealType?
    var usual: UsualMealRow.Phase?
    var onLogUsual: (UsualMeal) -> Void = { _ in }
    var onUndoUsual: (UsualReceipt) -> Void = { _ in }

    @AppStorage("rafe.portion.hintShown") private var portionHintShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsControl { control }
            VStack(spacing: 10) {
                ForEach(MealType.allCases) { type in
                    plotCard(for: type)
                }
            }
        }
        .task(id: portionHintType) {
            guard portionHintType != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            portionHintShown = true
        }
    }

    /// Quiet section label with the pill that opens or closes every plot.
    private var control: some View {
        let open = allExpanded
        return HStack(alignment: .center, spacing: 8) {
            Text("Meals")
                .rafeEyebrow()
                .foregroundStyle(Theme.textSecondary)

            Spacer(minLength: 8)

            Button { setAll(open: !open) } label: {
                HStack(spacing: 6) {
                    RafeDoubleChevron()
                        .stroke(Theme.accent,
                                style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                        .frame(width: 13, height: 13)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .animation(reduceMotion ? nil
                                   : .spring(response: 0.35, dampingFraction: 0.72), value: open)
                        .accessibilityHidden(true)

                    Text(open ? "Collapse all" : "Expand all").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.rafeSans(11.5, .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.interpolate)
                        .animation(.smooth(duration: 0.2), value: open)
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(Theme.surfaceInset))
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(RafePillButtonStyle())
            .accessibilityLabel(Text(open ? "Collapse all meals" : "Expand all meals"))
        }
    }

    /// True once every plot that has something logged is open.
    private var allExpanded: Bool {
        let logged = Set(entries.filter { !$0.value.isEmpty }.keys)
        return !logged.isEmpty && logged.isSubset(of: plots.expanded)
    }

    /// Opens or closes all four plots, cascading gently top to bottom.
    private func setAll(open: Bool) {
        RafeFeedback.haptic(.light(0.7))
        guard !reduceMotion else {
            withAnimation(.smooth(duration: 0.18)) {
                plots.expanded = open ? Set(MealType.allCases) : []
            }
            return
        }
        let token = UUID()
        plots.cascadeToken = token
        for (index, type) in MealType.allCases.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.04) {
                guard plots.cascadeToken == token else { return }
                withAnimation(.rafeSpring) {
                    if open {
                        plots.expanded.insert(type)
                    } else {
                        plots.expanded.remove(type)
                    }
                }
            }
        }
    }

    private func plotCard(for type: MealType) -> some View {
        PlotCard(
            title: type == .snack ? "Snacks" : type.title,
            mealType: type,
            meals: entries[type] ?? [],
            expanded: plots.expanded.contains(type),
            onToggle: {
                RafeFeedback.haptic(.light(0.7))
                withAnimation(reduceMotion ? nil : .rafeSpring) {
                    if plots.expanded.contains(type) {
                        plots.expanded.remove(type)
                    } else {
                        plots.expanded.insert(type)
                    }
                }
            },
            onEdit: onEdit,
            onPantry: onPantry,
            onDelete: onDelete,
            onAdjustPortion: { entry in
                portionHintShown = true
                onAdjustPortion(entry)
            },
            onPlant: { onPlant(type) },
            showsPortionHint: portionHintType == type,
            usual: usualSlot == type ? usual : nil,
            onLogUsual: onLogUsual,
            onUndoUsual: onUndoUsual
        )
    }

    /// The first open plot, while the one-time portion hint is still unread.
    private var portionHintType: MealType? {
        guard !portionHintShown else { return nil }
        return MealType.allCases.first { plots.expanded.contains($0) }
    }
}
