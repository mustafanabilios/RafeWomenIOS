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
    var portionLabel: String
    var date: Date
}

struct PlotCard: View {
    let title: String
    let icon: String
    let meals: [MealEntry]
    let expanded: Bool
    var onToggle: () -> Void
    var onEdit: (MealEntry) -> Void
    var onPantry: (MealEntry) -> Void
    var onDelete: (MealEntry) -> Void
    var onOpen: (MealEntry) -> Void
    var onPlant: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var total: Int { Int(meals.reduce(0) { $0 + $1.kcal }) }
    private var preview: String {
        guard let first = meals.first else { return "Nothing logged yet" }
        return meals.count > 1 ? "\(first.name)  +\(meals.count - 1) more" : first.name
    }

    var body: some View {
        VStack(spacing: 0) {
            headerButton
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

    private var headerButton: some View {
        Button(action: onToggle) {
            HStack(spacing: 11) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(expanded ? Color.rafeStroke : Color.rafeSub)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(expanded ? Color.rafeAccentSoft : Color.rafeSurf))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.themeSerif(size: 17, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(preview).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub).lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(total)").font(.themeSerif(size: 17, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .contentTransition(.numericText(value: Double(total)))
                        .animation(reduce ? nil : .rafeFade, value: total)
                    Text(meals.isEmpty ? "kcal" : "kcal · \(meals.count) stems")
                        .font(.system(size: 9.5, weight: .medium)).foregroundStyle(Color.rafeSub)
                }
            }
            .padding(14)
        }
        .buttonStyle(.plain)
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
        }
    }

    private func mealRow(_ meal: MealEntry, index: Int) -> some View {
        StemRow(meal: meal, onEdit: { onEdit(meal) }, onPantry: { onPantry(meal) },
                onDelete: { onDelete(meal) }, onOpen: { onOpen(meal) })
            .transition(reduce ? .identity : .opacity.combined(with: .move(edge: .top)))
            .animation(reduce ? nil : .spring(response: 0.5, dampingFraction: 0.85)
                .delay(Double(index) * 0.06), value: expanded)
    }

    private var emptyPlotPrompt: some View {
        HStack {
            Text("the plot is resting — plant something?")
                .font(.themeSerif(size: 12, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
            Spacer()
            Button(action: onPlant) {
                Text("+ plant").font(.system(size: 11, weight: .bold))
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
    var onOpen: () -> Void
    @State private var asking = false

    var body: some View {
        VStack(spacing: 0) {
            if asking {
                HStack {
                    Text("remove this stem?")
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
                HStack(spacing: 9) {
                    SproutStem().stroke(Color.rafeBrand,
                        style: .init(lineWidth: 1.6, lineCap: .round))
                        .frame(width: 15, height: 19)
                    Button(action: onOpen) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meal.name).font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.rafeStroke).lineLimit(1)
                            Text("\(meal.time) · \(Int(meal.kcal)) kcal")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.rafeSub)
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    HStack(spacing: 6) {
                        mini("pencil", "Edit meal", onEdit)
                        mini("bookmark", "Save to pantry", onPantry)
                        mini("trash", "Remove meal", {
                            withAnimation(.rafeFade) { asking = true }
                        }, danger: true)
                    }
                }
                .padding(.horizontal, 15).padding(.vertical, 10)
            }
        }
        .background(Color.rafeOat.opacity(0.35))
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
