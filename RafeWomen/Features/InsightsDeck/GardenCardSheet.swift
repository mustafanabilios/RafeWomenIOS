//
//  GardenCardSheet.swift
//  RafeWomen
//
//  The Garden card, drawn from the visible day window. Older free-window
//  dates remain date-only locked cells; the selected day keeps meal editing
//  and portion adjustment on the app's existing sheet flows.
//

import SwiftUI
import SwiftData

struct GardenCardSheet: View {
    let model: GardenCardModel
    let reduceMotion: Bool

    @Environment(\.modelContext) private var modelContext

    @State private var selectedIndex: Int
    @State private var editingMeal: Meal?
    @State private var portionMeal: Meal?

    init(model: GardenCardModel, reduceMotion: Bool) {
        self.model = model
        self.reduceMotion = reduceMotion
        _selectedIndex = State(initialValue: model.selectedDayIndex)
    }

    private var safeIndex: Int {
        model.days.indices.contains(selectedIndex) ? selectedIndex : model.selectedDayIndex
    }

    private var selectedDay: GardenDay? {
        let index = safeIndex
        guard model.days.indices.contains(index) else { return model.days.last }
        return model.days[index]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading
            statistics
            calendarGrid
            selectedDayCard
            streakNote
            Text("Information, never a grade.")
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Existing editor requires an item sheet for its selectable medium/large detents.
        .sheet(item: $editingMeal) { meal in
            MealQuickEditSheet(meal: meal) {
                try? MealRepository(modelContext: modelContext).update(meal)
            }
        }
        // Existing portion editor owns its adaptive detent and save/cancel flow.
        .sheet(item: $portionMeal) { meal in
            PortionAdjustSheet(meal: meal)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR · LAST \(model.dayCount) DAYS")
                .font(.rafeSans(11.5, .bold))
                .tracking(1.84)
                .foregroundStyle(InsightsDeckPalette.mintGlow)
            Text("One flower for every day. Tap any day to open it.")
                .font(.rafeSans(14, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 16)
    }

    private var statistics: some View {
        HStack(spacing: 10) {
            statistic(value: model.bloomingDays, label: "blooming days", color: InsightsDeckPalette.mintGlow)
            statistic(value: model.lightDays, label: "light days", color: InsightsDeckPalette.summaryButter)
            statistic(value: model.restingDays, label: "rest days", color: InsightsDeckPalette.cream)
        }
    }

    private func statistic(value: Int, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .font(.rafeSerif(30, .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(InsightsDeckPalette.cream.opacity(0.045))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(InsightsDeckPalette.cream.opacity(0.09), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var calendarGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            GardenDeckGrid(
                cells: model.gridCells,
                weekdayLabels: model.weekdayLabels,
                selectedIndex: safeIndex,
                cycleEnabled: model.currentStage == .cycle,
                onSelect: selectDay
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 9) {
                ForEach(GardenLegendItem.items) { item in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 10, height: 10)
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(.rafeSans(12, .medium))
                            .foregroundStyle(InsightsDeckPalette.softSage)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(.top, 12)
        .padding(.horizontal, 6)
        .padding(.bottom, 8)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(InsightsDeckPalette.cream.opacity(0.04))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(InsightsDeckPalette.cream.opacity(0.08), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var selectedDayCard: some View {
        if let gardenDay = selectedDay {
            let day = gardenDay.summary
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            .font(.rafeSerif(20, .semibold))
                            .foregroundStyle(InsightsDeckPalette.cream)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(selectedDayLine(day))
                            .font(.rafeSans(13, .medium).monospacedDigit())
                            .foregroundStyle(InsightsDeckPalette.softSage)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if let badge = stageBadge(for: gardenDay) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(badge.color)
                                .frame(width: 8, height: 8)
                                .accessibilityHidden(true)
                            Text(badge.title)
                                .font(.rafeSans(12, .bold))
                                .foregroundStyle(InsightsDeckPalette.cream)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(InsightsDeckPalette.cream.opacity(0.07), in: Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if day.isTended, hasMacroValues(day) {
                    HStack(spacing: 14) {
                        macroText(day.proteinGrams, label: "protein", color: InsightsDeckPalette.mintGlow)
                        macroText(day.carbohydrateGrams, label: "carbs", color: InsightsDeckPalette.summaryButter)
                        macroText(day.fatGrams, label: "fat", color: InsightsDeckPalette.macrosPeriwinkle)
                    }
                    .padding(.top, 12)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(InsightsDeckPalette.cream.opacity(0.10))
                            .frame(height: 1)
                            .offset(y: 9)
                    }
                }

                if let topMeal = day.meals.max(by: { $0.calories < $1.calories }) {
                    Text("Top meal: \(topMeal.title)")
                        .font(.rafeSans(13, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                } else {
                    Text("A resting day. The meadow waits for you.")
                        .font(.rafeSerif(15, .medium).italic())
                        .foregroundStyle(InsightsDeckPalette.softSage)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                }

                if day.isTended {
                    mealSection(day)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(InsightsDeckPalette.cream.opacity(0.045))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(InsightsDeckPalette.cream.opacity(0.10), lineWidth: 1)
            }
            .environment(\.colorScheme, .dark)
            .id(gardenDay.id)
        }
    }

    private func mealSection(_ day: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text("MEALS")
                    .font(.rafeSans(9, .bold))
                    .tracking(1.5)
                    .foregroundStyle(InsightsDeckPalette.softSage)
                Spacer()
                Text("\(day.mealCount) logged")
                    .font(.rafeSans(9, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
            }

            VStack(spacing: 0) {
                ForEach(Array(day.meals.enumerated()), id: \.element.id) { index, meal in
                    MealTimelineRow(meal: meal, index: index, isLast: index == day.meals.count - 1) {
                        editMeal(meal)
                    } onAdjustPortion: {
                        adjustPortion(meal)
                    }
                }
            }
        }
        .padding(.top, 12)
    }

    private var streakNote: some View {
        let dayWord = model.longestBloomStreak == 1 ? "day" : "days"
        return Text("Your longest bloom streak is \(model.longestBloomStreak) \(dayWord). Rest days never break a garden.")
            .font(.rafeSerif(17, .regular).italic())
            .foregroundStyle(InsightsDeckPalette.cream)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 1)
    }

    private func selectedDayLine(_ day: DaySummary) -> String {
        guard day.isTended else { return "Nothing logged" }
        let water = day.waterMilliliters > 0
            ? "\((day.waterMilliliters / 1_000).formatted(.number.precision(.fractionLength(1)))) L water"
            : "Water not logged"
        return "\(day.calories.formatted(.number.locale(Locale.current))) kcal · \(water)"
    }

    private func macroText(_ grams: Double, label: String, color: Color) -> some View {
        let amount = MacroAmountText.nonnegativeInteger(grams).map(String.init) ?? "—"
        return HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text("\(amount) g \(label)")
                .font(.rafeSans(13, .semibold).monospacedDigit())
                .foregroundStyle(InsightsDeckPalette.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func hasMacroValues(_ day: DaySummary) -> Bool {
        !day.meals.isEmpty && day.meals.allSatisfy { $0.macros != nil }
    }

    private func stageBadge(for gardenDay: GardenDay) -> GardenStageBadge? {
        let day = gardenDay.summary
        switch model.currentStage {
        case .cycle:
            guard day.lifeStage.stage == .cycle else { return nil }
            guard let phase = day.lifeStage.phase else {
                return GardenStageBadge(title: "Cycle details unavailable", color: InsightsDeckPalette.softSage)
            }
            return GardenStageBadge(title: phase.title, color: phaseColor(phase))
        case .pregnant:
            guard day.lifeStage.stage == .pregnant, let week = day.lifeStage.pregnancyWeek else { return nil }
            return GardenStageBadge(title: "Week \(week)", color: InsightsDeckPalette.summaryButter)
        case .breastfeeding:
            guard day.lifeStage.stage == .breastfeeding else { return nil }
            return GardenStageBadge(title: "Nursing", color: InsightsDeckPalette.rhythmAqua)
        case .normal:
            return nil
        }
    }

    private func phaseColor(_ phase: SixtyDaysCyclePhase) -> Color {
        switch phase {
        case .menstrual: InsightsDeckPalette.phaseMenstrual
        case .follicular: InsightsDeckPalette.phaseFollicular
        case .midCycle: InsightsDeckPalette.phaseMidCycle
        case .luteal: InsightsDeckPalette.phaseLuteal
        }
    }

    private func selectDay(_ index: Int) {
        guard model.days.indices.contains(index) else { return }
        if reduceMotion {
            selectedIndex = index
        } else {
            withAnimation(.easeOut(duration: 0.3)) {
                selectedIndex = index
            }
        }
    }

    // MARK: - The app's existing meal editors

    private func editMeal(_ entry: SixtyDaysMealEntry) {
        let mealID = entry.id
        var descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { $0.id == mealID })
        descriptor.fetchLimit = 1
        editingMeal = try? modelContext.fetch(descriptor).first
    }

    private func adjustPortion(_ entry: SixtyDaysMealEntry) {
        let mealID = entry.id
        var descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { $0.id == mealID })
        descriptor.fetchLimit = 1
        portionMeal = try? modelContext.fetch(descriptor).first
    }
}

private struct GardenStageBadge {
    let title: String
    let color: Color
}

private struct GardenLegendItem: Identifiable {
    let title: String
    let color: Color
    var id: String { title }

    static let items = [
        GardenLegendItem(title: "Protein", color: InsightsDeckPalette.mintGlow),
        GardenLegendItem(title: "Carbs", color: InsightsDeckPalette.summaryButter),
        GardenLegendItem(title: "Fat", color: InsightsDeckPalette.macrosPeriwinkle),
        GardenLegendItem(title: "Coral heart: over goal", color: InsightsDeckPalette.gardenOverGoal),
        GardenLegendItem(title: "Seed: a rest day", color: InsightsDeckPalette.cream.opacity(0.35))
    ]
}
