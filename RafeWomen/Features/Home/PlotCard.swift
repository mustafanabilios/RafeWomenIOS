import SwiftUI

struct MealEntry: Identifiable {
    let id: UUID
    var name: String
    var time: String
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double
    var grams: Double?
    /// How much of the reference serving this entry was logged with.
    var multiplier: Double = 1
    var portionLabel: String
    var date: Date
    /// What the meal was made of, at its logged serving. Empty for a meal
    /// logged before breakdowns were kept — its stem then grows bare.
    var leaves: [MealBreakdownLeaf] = []
    /// Where the numbers came from, shown under a grown stem.
    var sourceNote: StemSourceNote = .noBreakdown
}

struct PlotCard: View {
    let title: String
    let mealType: MealType
    let meals: [MealEntry]
    let expanded: Bool
    var onToggle: () -> Void
    var onEdit: (MealEntry) -> Void
    var onPantry: (MealEntry) -> Void
    var onDelete: (MealEntry) -> Void
    /// Kept for callers that still pass it; a meal now opens in place, as a stem.
    var onOpen: (MealEntry) -> Void = { _ in }
    /// Opens the portion slider for one row.
    var onAdjustPortion: (MealEntry) -> Void = { _ in }
    var onPlant: () -> Void
    /// Shows the one-time "Tap to adjust" hint under the first row.
    var showsPortionHint = false
    /// Her usual for this slot, or the one she just logged with it.
    var usual: UsualMealRow.Phase?
    var onLogUsual: (UsualMeal) -> Void = { _ in }
    var onUndoUsual: (UsualReceipt) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var total: Int { Int(meals.reduce(0) { $0 + $1.kcal }) }
    /// Localized with a plural variation, so one logged meal reads "item".
    private var itemsLabel: LocalizedStringKey {
        meals.isEmpty ? "kcal" : "kcal · \(meals.count) items"
    }
    private var preview: String {
        guard let first = meals.first else { return "Nothing logged yet" }
        return meals.count > 1 ? "\(first.name)  +\(meals.count - 1) more" : first.name
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let usual {
                UsualMealRow(phase: usual, onLog: onLogUsual, onUndo: onUndoUsual)
                    .transition(rowsTransition)
            }
            expandedContent
        }
        .background(
            Theme.surface,
            in: RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius, style: .continuous)
                .stroke(expanded ? Color.rafeBrand : Color.clear, lineWidth: 1.6)
        }
    }

    /// The whole row is one tap target — title, subtitle, kcal figure and the
    /// space between them — so the card expands from anywhere on it.
    private var header: some View {
        Button(action: onToggle) { headerLabel }
            .buttonStyle(.rafePress)
            .accessibilityValue(Text(expanded ? "Expanded" : "Collapsed"))
            .accessibilityHint(Text(expanded ? "Collapse the meal" : "Expand the meal"))
    }

    private var headerLabel: some View {
        HStack(spacing: 11) {
            MealSlotGlyph(slot: mealType, color: expanded ? Color.rafeStroke : Color.rafeSub)
                .frame(width: 16, height: 16)
                .frame(width: 40, height: 40)
                .background(Circle().fill(expanded ? Color.rafeAccentSoft : Color.rafeSurf))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(preview).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(total)").font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: Double(total)))
                    .animation(reduce ? nil : .rafeFade, value: total)
                Text(itemsLabel)
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(Color.rafeSub)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var rowsTransition: AnyTransition {
        guard !reduce else { return AnyTransition.opacity }
        return AnyTransition.asymmetric(
            insertion: AnyTransition.opacity.combined(with: AnyTransition.offset(x: 0, y: -12)),
            removal: AnyTransition.opacity.animation(Animation.smooth(duration: 0.14))
        )
    }

    @ViewBuilder
    private var expandedContent: some View {
        if expanded {
            VStack(spacing: 0) {
                ForEach(Array(meals.enumerated()), id: \.element.id) { index, meal in
                    mealRow(meal, index: index)
                }
                if meals.isEmpty {
                    emptyPlotPrompt
                }
            }
            // The rows drop out from under the header as the card grows, and
            // fold back up faster than they came.
            .transition(rowsTransition)
            // Taps that miss the rows' own controls land here, so the whole
            // card below the header toggles too.
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onToggle)
            }
        }
    }

    private func mealRow(_ meal: MealEntry, index: Int) -> some View {
        StemRow(meal: meal, onEdit: { onEdit(meal) }, onPantry: { onPantry(meal) },
                onDelete: { onDelete(meal) },
                onAdjustPortion: { onAdjustPortion(meal) },
                showsPortionHint: showsPortionHint && index == 0)
            .transition(reduce ? .identity : .opacity.combined(with: .move(edge: .top)))
    }

    private var emptyPlotPrompt: some View {
        HStack {
            Text("the plot is resting — plant something?")
                .font(.themeSerif(size: 12, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
            Spacer()
            Button(action: onPlant) {
                Text("+ plant").font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(Color.rafeStroke)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(Color.rafeAccentSoft))
            }
        }
        .padding(14)
    }
}

struct StemRow: View {
    let meal: MealEntry
    var onEdit: () -> Void
    var onPantry: () -> Void
    var onDelete: () -> Void
    var onAdjustPortion: () -> Void
    var showsPortionHint = false
    @State private var asking = false
    /// Seconds into the stem's opening film; the one value everything reads.
    @State private var stemTime: Double = 0
    @State private var stemOpen = false
    @State private var rowHeight: CGFloat = 60
    @AppStorage("rafe.stem.hintSeen") private var stemHintSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(spacing: 0) {
            if asking {
                HStack {
                    Text("remove this stem?").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.themeSerif(size: 12, weight: .medium).italic())
                        .foregroundStyle(Color.rafeSub)
                    Spacer()
                    Button("keep") { withAnimation(.rafeFade) { asking = false } }
                        .font(.system(size: 11.5, weight: .bold)).foregroundStyle(Color.rafeSub)
                    Button("remove", action: onDelete)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Color.rafeBerry))
                }
                .padding(.horizontal, 15).padding(.vertical, 10)
            } else {
                stemRow
            }
        }
        .background(Color.rafeOat.opacity(0.35))
    }

    // MARK: - The row and its stem

    private var showsStemHint: Bool {
        !stemHintSeen && !showsPortionHint
    }

    private var stemRow: some View {
        ZStack(alignment: .topLeading) {
            // A tap anywhere on the row or the grown stem folds or opens it.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: toggleStem)

            MealStemView(
                t: stemTime,
                leaves: meal.leaves,
                totalCalories: Int(meal.kcal.rounded()),
                proteinGrams: Int(meal.p.rounded()),
                carbohydrateGrams: Int(meal.c.rounded()),
                fatGrams: Int(meal.f.rounded()),
                note: meal.sourceNote,
                rowHeight: rowHeight
            )

            rowContent
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
        }
        .accessibilityElement(children: .contain)
    }

    private var rowContent: some View {
        HStack(spacing: 9) {
            // The sprout lives on the stem canvas; this keeps its place.
            Color.clear.frame(width: 28, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.name).font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: toggleStem)
                    .accessibilityAddTraits(.isButton)
                HStack(spacing: 5) {
                    Text(meal.time)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .lineLimit(1)
                    PortionBadge(multiplier: meal.multiplier,
                                 gramsPerServing: meal.grams,
                                 onTap: onAdjustPortion)
                    Text("\(Int(meal.kcal)) kcal")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .fixedSize()
                    Spacer(minLength: 0)
                }
                if showsPortionHint {
                    Text("Tap to adjust how much you ate")
                        .font(.themeSerif(size: 9.5, weight: .medium).italic())
                        .foregroundStyle(Color.rafeSub)
                        .transition(.opacity)
                } else if showsStemHint {
                    Text("tap to see what grew")
                        .font(.themeSerif(size: 10.5, weight: .medium).italic())
                        .foregroundStyle(Color.rafeSub)
                        .opacity(1 - StemEase.clamp(stemTime / 0.15))
                }
            }
            HStack(spacing: 6) {
                mini("pencil", "Edit meal", onEdit)
                mini("bookmark", "Save to pantry", onPantry)
                mini("trash", "Remove meal", {
                    withAnimation(.rafeFade) { asking = true }
                }, danger: true)
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(stemOpen ? "Fold what grew" : "Show what grew"), toggleStem)
        .accessibilityValue(Text(stemSpokenSummary))
    }

    /// Spoken once, in place of the drawing: "Falafel 340, hummus 210 … total 820".
    private var stemSpokenSummary: String {
        guard stemOpen else { return "" }
        let parts = meal.leaves.map { leaf -> String in
            let name = leaf.isAdjustment ? String(localized: "Your adjustment") : leaf.name
            return "\(name) \(leaf.calories)"
        }
        let total = String(localized: "total \(Int(meal.kcal.rounded())) kilocalories")
        return (parts + [total]).joined(separator: ", ")
    }

    /// Opens or folds the stem. One explicit animation drives the whole film,
    /// so an interrupted tap simply retargets from wherever `stemTime` is now.
    private func toggleStem() {
        let opening = !stemOpen
        stemOpen = opening
        if opening { RafeFeedback.haptic(.light(0.5)) }
        else { stemHintSeen = true }

        let target: Double = opening ? StemLayout.duration : 0
        guard !reduce else {
            stemTime = target
            return
        }
        let speed = opening ? 1.0 : 1.9
        let duration = max(0.15, abs(target - stemTime) / speed)
        withAnimation(.linear(duration: duration)) { stemTime = target }
    }

    private func mini(_ icon: String, _ label: String, _ act: @escaping () -> Void,
                      danger: Bool = false) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(danger ? Color.rafeBerry : Color.rafeSub)
                .frame(width: 28, height: 28).background(Circle().fill(Color.rafeSurf))
        }
        .buttonStyle(RafePillButtonStyle())
        .accessibilityLabel(label)
    }
}
