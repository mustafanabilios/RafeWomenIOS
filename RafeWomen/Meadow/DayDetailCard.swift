import SwiftUI

struct DayDetailCard: View {
    let day: DaySummary
    let snapshot: SixtyDaysSnapshot
    let cycleEnabled: Bool
    var onEditMeal: (SixtyDaysMealEntry) -> Void
    var onAdjustPortion: ((SixtyDaysMealEntry) -> Void)? = nil

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let radius: CGFloat = 26

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if day.isTended {
                totals
                macroStrip
                mealSection
            } else {
                Text(snapshot.hasEverLoggedMeal
                     ? "A resting day. The meadow waits for you."
                     : "Your meadow is just beginning.")
                    .font(.rafeSerif(15, .semibold).italic())
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 14)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Theme.surface.opacity(reduceTransparency ? 1 : 0.76))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityIdentifier("selectedDayDetail")
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(Theme.surfaceInset)
                    .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                DaySymbolView(meals: day.mealCount, size: 28)
            }
            .frame(width: 38, height: 38)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.custom("Fraunces-9ptBlack", size: 17, relativeTo: .headline).weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let stageLine {
                    HStack(spacing: 5) {
                        if let phase = displayedPhase {
                            Circle()
                                .fill(GardenGridView.phaseColor(phase))
                                .frame(width: 7, height: 7)
                                .accessibilityHidden(true)
                        }
                        Text(stageLine)
                            .font(.rafeSans(10, .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var totals: some View {
        HStack(spacing: 7) {
            summaryValue(value: day.calories.formatted(.number.locale(Locale.current)), label: "kcal", number: Double(day.calories))
            summaryDivider
            summaryValue(value: "\(day.mealCount)", label: day.mealCount == 1 ? "meal" : "meals", number: Double(day.mealCount))
            summaryDivider
            summaryValue(value: waterText, label: "water", number: day.waterMilliliters)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity)
        .background(Theme.surfaceInset.opacity(0.75), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: 1, height: 28)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }

    private func summaryValue(value: String, label: String, number: Double) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.rafeSerif(15, .semibold))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText(value: number))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(label)
                .font(.rafeSans(9, .medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var macroStrip: some View {
        HStack(alignment: .top, spacing: 12) {
            macroReadout(
                title: "Protein",
                consumed: day.hasMacroValues ? Int(day.proteinGrams.rounded()) : nil,
                goal: snapshot.goalProtein,
                color: Theme.protein
            )
            macroReadout(
                title: "Carbs",
                consumed: day.hasMacroValues ? Int(day.carbohydrateGrams.rounded()) : nil,
                goal: snapshot.goalCarbs,
                color: Theme.carbs
            )
            macroReadout(
                title: "Fat",
                consumed: day.hasMacroValues ? Int(day.fatGrams.rounded()) : nil,
                goal: snapshot.goalFat,
                color: Theme.fat
            )
        }
    }

    private func macroReadout(title: String, consumed: Int?, goal: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.rafeSans(9, .medium))
                .foregroundStyle(Theme.textSecondary)
            Text(consumed.map { "\($0) / \(goal) g" } ?? "— / \(goal) g")
                .font(.rafeSans(9, .semibold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track.opacity(0.55))
                    Capsule()
                        .fill(color)
                        .frame(width: consumed.map { value in
                            goal > 0 ? geometry.size.width * min(max(Double(value) / Double(goal), 0), 1) : 0
                        } ?? 0)
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var mealSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text("MEALS")
                    .font(.rafeSans(9, .bold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(day.mealCount) logged")
                    .font(.rafeSans(9, .medium))
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(day.meals.enumerated()), id: \.element.id) { index, meal in
                    if let onAdjustPortion {
                        MealTimelineRow(meal: meal, index: index, isLast: index == day.meals.count - 1) {
                            onEditMeal(meal)
                        } onAdjustPortion: {
                            onAdjustPortion(meal)
                        }
                    } else {
                        MealTimelineRow(meal: meal, index: index, isLast: index == day.meals.count - 1) {
                            onEditMeal(meal)
                        }
                    }
                }
            }
        }
        .padding(.top, 1)
    }

    private var waterText: String {
        guard day.waterMilliliters > 0 else { return "Not logged" }
        return "\((day.waterMilliliters / 1_000).formatted(.number.precision(.fractionLength(1)))) L"
    }

    private var displayedPhase: SixtyDaysCyclePhase? {
        guard cycleEnabled, day.lifeStage.stage == .cycle else { return nil }
        return day.lifeStage.phase
    }

    private var stageLine: String? {
        switch day.lifeStage.stage {
        case .cycle where cycleEnabled:
            guard let cycleDay = day.lifeStage.cycleDay,
                  let phase = day.lifeStage.phase else { return "Cycle day unavailable" }
            return "Cycle day \(cycleDay) · \(phase.title)"
        case .pregnant:
            return day.lifeStage.pregnancyWeek.map { "Week \($0)" }
        case .normal, .cycle, .breastfeeding:
            return nil
        }
    }
}

private extension DaySummary {
    var hasMacroValues: Bool {
        meals.contains { $0.macros != nil }
    }
}
