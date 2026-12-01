//
//  RhythmCardSheet.swift
//  RafeWomen
//
//  Stage-specific Rhythm details, drawn only from the card's prepared model.
//

import SwiftUI

struct RhythmCardSheet: View {
    let model: RhythmCardModel
    @State private var selectedCycleDay: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            heading
            switch model.content {
            case .cycle(let cycle): cycleContent(cycle)
            case .pregnancy(let pregnancy): pregnancyContent(pregnancy)
            case .nursing(let nursing): nursingContent(nursing)
            case .normal(let normal): normalContent(normal)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.kicker)
                .font(.rafeSans(10, .semibold))
                .tracking(2)
                .foregroundStyle(InsightsDeckPalette.rhythmAqua)
            Text(model.headline)
                .font(.rafeSerif(23, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(model.supportingLine)
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func cycleContent(_ cycle: CycleRhythmModel) -> some View {
        VStack(alignment: .leading, spacing: 17) {
            cycleRing(cycle)
            if let selected = selectedLoggedDay(in: cycle) {
                factLine(
                    title: "Logged day",
                    value: selected.phase?.title ?? "Cycle day \(selected.cycleDay)",
                    detail: "Day \(selected.cycleDay) · \(selected.date.formatted(date: .abbreviated, time: .omitted))"
                )
                loggedDayNote(selected)
            } else if let phaseName = cycle.phaseName {
                factLine(title: "Current phase", value: phaseName, detail: "Day \(cycle.dayOfCycle) of \(cycle.cycleLength)")
            } else {
                factLine(title: "Cycle day", value: "\(cycle.dayOfCycle)", detail: "\(cycle.cycleLength) logged cycle days")
            }
            if cycle.loggedDays.isEmpty {
                Text("No cycle-day notes appear in the loaded history. The ring follows your logged period dates.")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .fixedSize(horizontal: false, vertical: true)
            } else if selectedLoggedDay(in: cycle) == nil {
                Text("Tap a marked day to review the meal notes saved for it.")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .fixedSize(horizontal: false, vertical: true)
            }
            phaseAverages(cycle)
            if let observation = cycle.observation {
                observationLine(observation)
            }
        }
    }

    private func cycleRing(_ cycle: CycleRhythmModel) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let radius = side * 0.36
            let loggedDays = Dictionary(uniqueKeysWithValues: cycle.loggedDays.map { ($0.cycleDay, $0) })
            let selected = selectedLoggedDay(in: cycle)
            ZStack {
                Circle()
                    .stroke(InsightsDeckPalette.rhythmAqua.opacity(0.16), lineWidth: 1)
                    .frame(width: radius * 2, height: radius * 2)
                    .accessibilityHidden(true)
                ForEach(Array(cycle.tickStates.enumerated()), id: \.offset) { index, state in
                    let cycleDay = index + 1
                    let divisor = Double(max(cycle.tickStates.count, 1))
                    let angle = Double(index) * 2 * .pi / divisor - .pi / 2
                    let point = CGPoint(
                        x: geometry.size.width / 2 + CGFloat(cos(angle)) * radius,
                        y: geometry.size.height / 2 + CGFloat(sin(angle)) * radius
                    )
                    Circle()
                        .fill(cycleDotColor(state, loggedPhase: loggedDays[cycleDay]?.phase))
                        .frame(width: state == .today ? 10 : 6, height: state == .today ? 10 : 6)
                        .position(point)
                        .accessibilityHidden(true)
                    if selectedCycleDay == cycleDay {
                        Circle()
                            .strokeBorder(InsightsDeckPalette.cream, lineWidth: 1.6)
                            .frame(width: 18, height: 18)
                            .position(point)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(cycle.loggedDays) { day in
                    let index = day.cycleDay - 1
                    let divisor = Double(max(cycle.tickStates.count, 1))
                    let angle = Double(index) * 2 * .pi / divisor - .pi / 2
                    Button {
                        selectedCycleDay = day.cycleDay
                        RafeFeedback.haptic(.selection)
                    } label: {
                        Circle().fill(Color.clear)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
                    .position(
                        x: geometry.size.width / 2 + CGFloat(cos(angle)) * radius,
                        y: geometry.size.height / 2 + CGFloat(sin(angle)) * radius
                    )
                    .accessibilityLabel(Text(cycleDayAccessibilityLabel(day)))
                    .accessibilityHint(Text("Shows the meal notes saved for this date."))
                    .accessibilityAddTraits(selectedCycleDay == day.cycleDay ? .isSelected : [])
                }
                VStack(spacing: 2) {
                    Text("DAY")
                        .font(.rafeSans(9, .semibold))
                        .tracking(1.5)
                        .foregroundStyle(InsightsDeckPalette.softSage)
                    Text("\(selected?.cycleDay ?? cycle.dayOfCycle)")
                        .font(.rafeSerif(34, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(InsightsDeckPalette.cream)
                    Text(selected?.phase?.title ?? cycle.phaseName ?? "Cycle")
                        .font(.rafeSans(11, .medium))
                        .foregroundStyle(InsightsDeckPalette.rhythmAqua)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(selected.map(cycleDayAccessibilityLabel) ?? "Cycle day \(cycle.dayOfCycle) of \(cycle.cycleLength)"))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
        }
        .frame(height: 310)
    }

    private func cycleDotColor(_ state: RhythmCycleDotState, loggedPhase: SixtyDaysCyclePhase?) -> Color {
        if state == .today { return InsightsDeckPalette.mintGlow }
        if let loggedPhase { return cyclePhaseColor(loggedPhase) }
        switch state {
        case .period: return InsightsDeckPalette.rhythmAqua
        case .passed: return InsightsDeckPalette.cream.opacity(0.64)
        case .today: return InsightsDeckPalette.mintGlow
        case .future: return InsightsDeckPalette.cream.opacity(0.22)
        }
    }

    private func cyclePhaseColor(_ phase: SixtyDaysCyclePhase) -> Color {
        switch phase {
        case .menstrual: InsightsDeckPalette.phaseMenstrual
        case .follicular: InsightsDeckPalette.phaseFollicular
        case .midCycle: InsightsDeckPalette.phaseMidCycle
        case .luteal: InsightsDeckPalette.phaseLuteal
        }
    }

    private func selectedLoggedDay(in cycle: CycleRhythmModel) -> RhythmCycleLoggedDay? {
        guard let selectedCycleDay else { return nil }
        return cycle.loggedDays.first { $0.cycleDay == selectedCycleDay }
    }

    private func cycleDayAccessibilityLabel(_ day: RhythmCycleLoggedDay) -> String {
        let phase = day.phase.map { ", \($0.title) phase" } ?? ""
        let meals = day.mealCount == 1 ? "1 meal note" : "\(day.mealCount) meal notes"
        return "Cycle day \(day.cycleDay)\(phase), \(day.date.formatted(date: .abbreviated, time: .omitted)), \(meals)"
    }

    private func loggedDayNote(_ day: RhythmCycleLoggedDay) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("MEAL NOTES FROM THIS DAY")
                .font(.rafeSans(10, .semibold))
                .tracking(1.5)
                .foregroundStyle(InsightsDeckPalette.softSage)
            HStack(alignment: .firstTextBaseline) {
                Text(day.mealCount == 1 ? "1 meal note" : "\(day.mealCount) meal notes")
                    .font(.rafeSans(13, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                Spacer()
                if let calories = day.calories {
                    Text("\(calories.formatted(.number.locale(Locale.current))) kcal")
                        .font(.rafeSans(13, .semibold).monospacedDigit())
                        .foregroundStyle(InsightsDeckPalette.rhythmAqua)
                } else {
                    Text("No meals logged")
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(InsightsDeckPalette.cream.opacity(0.045), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func phaseAverages(_ cycle: CycleRhythmModel) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("AVERAGE CALORIES BY PHASE")
                .font(.rafeSans(10, .semibold))
                .tracking(1.5)
                .foregroundStyle(InsightsDeckPalette.softSage)
            if cycle.phaseAverages.count >= RhythmCardBuilder.minimumPhasesForBars {
                let maximum = cycle.phaseAverages.map(\.averageCalories).max() ?? 0
                ForEach(cycle.phaseAverages) { phase in
                    HStack(spacing: 8) {
                        Text(phase.phase.title)
                            .font(.rafeSans(10.5, .medium))
                            .foregroundStyle(InsightsDeckPalette.cream)
                            .frame(width: 72, alignment: .leading)
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(InsightsDeckPalette.cream.opacity(0.10))
                                Capsule()
                                    .fill(InsightsDeckPalette.rhythmAqua.opacity(0.82))
                                    .frame(width: geometry.size.width * barFraction(phase.averageCalories, maximum: maximum))
                            }
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                        Text("\(phase.averageCalories.formatted(.number.locale(Locale.current))) kcal")
                            .font(.rafeSans(10, .medium).monospacedDigit())
                            .foregroundStyle(InsightsDeckPalette.softSage)
                            .frame(width: 70, alignment: .trailing)
                        Text("\(phase.tendedDays)d")
                            .font(.rafeSans(9, .medium).monospacedDigit())
                            .foregroundStyle(InsightsDeckPalette.softSage.opacity(0.8))
                            .frame(width: 26, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text("\(phase.phase.title), average \(phase.averageCalories) kilocalories across \(phase.tendedDays) tended days"))
                }
            } else {
                Text("Phase averages appear after two phases have at least two tended days each.")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func pregnancyContent(_ pregnancy: PregnancyRhythmModel) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            pregnancyRing(week: pregnancy.week, trimesterTitle: pregnancy.trimesterTitle)
            factLine(
                title: "This week",
                value: pregnancy.averageCalories.map { "\($0.formatted(.number.locale(Locale.current))) kcal" } ?? "No tended days yet",
                detail: pregnancy.calorieTarget.map { "of \($0.formatted(.number.locale(Locale.current))) kcal target" }
            )
            Text("Typical size comparison: \(pregnancy.babySize).")
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
            focusChips(pregnancy.focusChips)
        }
    }

    private func pregnancyRing(week: Int, trimesterTitle: String) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let radius = side * 0.36
            ZStack {
                Circle()
                    .stroke(InsightsDeckPalette.rhythmAqua.opacity(0.16), lineWidth: 1)
                    .frame(width: radius * 2, height: radius * 2)
                ForEach(1...40, id: \.self) { currentWeek in
                    let progress = Double(currentWeek - 1) / 40.0
                    let angle = progress * 2.0 * Double.pi - Double.pi / 2.0
                    Circle()
                        .fill(currentWeek == week ? InsightsDeckPalette.mintGlow : InsightsDeckPalette.rhythmAqua.opacity(0.28))
                        .frame(width: currentWeek == week ? 9 : 5, height: currentWeek == week ? 9 : 5)
                        .position(
                            x: geometry.size.width / 2 + CGFloat(cos(angle)) * radius,
                            y: geometry.size.height / 2 + CGFloat(sin(angle)) * radius
                        )
                }
                VStack(spacing: 2) {
                    Text("WEEK")
                        .font(.rafeSans(9, .semibold))
                        .tracking(1.5)
                        .foregroundStyle(InsightsDeckPalette.softSage)
                    Text("\(week)")
                        .font(.rafeSerif(34, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(InsightsDeckPalette.cream)
                    Text(trimesterTitle)
                        .font(.rafeSans(10, .medium))
                        .foregroundStyle(InsightsDeckPalette.rhythmAqua)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 202)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Week \(week) of pregnancy, 40-week ring"))
    }

    private func focusChips(_ chips: [String]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("THIS TRIMESTER")
                .font(.rafeSans(10, .semibold))
                .tracking(1.5)
                .foregroundStyle(InsightsDeckPalette.softSage)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                ForEach(chips, id: \.self) { chip in
                    Text(chip)
                        .font(.rafeSans(11, .medium))
                        .foregroundStyle(InsightsDeckPalette.cream)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(InsightsDeckPalette.cream.opacity(0.07), in: Capsule())
                }
            }
        }
    }

    private func nursingContent(_ nursing: NursingRhythmModel) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                nursingMoon
                VStack(alignment: .leading, spacing: 3) {
                    Text(nursing.ageWeeks == 1 ? "1 week" : "\(nursing.ageWeeks) weeks")
                        .font(.rafeSerif(22, .semibold))
                        .foregroundStyle(InsightsDeckPalette.cream)
                    Text("Baby's age, from the date you entered")
                        .font(.rafeSans(11, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                }
            }
            factLine(
                title: "Calories",
                value: nursing.averageCalories.map { "\($0.formatted(.number.locale(Locale.current))) kcal" } ?? "No meal days yet",
                detail: nursing.calorieTarget.map { "of \($0.formatted(.number.locale(Locale.current))) kcal target" }
            )
            factLine(
                title: "Water",
                value: nursing.averageWaterMilliliters.map { "\($0.formatted(.number.locale(Locale.current))) ml" } ?? "Not logged yet",
                detail: "of \(nursing.hydrationGoalMilliliters.formatted(.number.locale(Locale.current))) ml daily aim"
            )
            Text("Calorie averages use \(nursing.tendedMealDays) tended days; water averages use \(nursing.waterDays) days with a water entry, over the last 30 days.")
                .font(.rafeSans(10.5, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            if let note = nursing.calorieFloorNote {
                observationLine(note)
            }
        }
    }

    private var nursingMoon: some View {
        ZStack {
            Circle()
                .fill(InsightsDeckPalette.rhythmAqua)
                .frame(width: 32, height: 32)
            Circle()
                .fill(InsightsDeckPalette.deepMoss)
                .frame(width: 31, height: 31)
                .offset(x: 10, y: -5)
        }
        .frame(width: 46, height: 46)
        .accessibilityHidden(true)
    }

    private func normalContent(_ normal: NormalRhythmModel) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("AVERAGE CALORIES BY WEEKDAY")
                .font(.rafeSans(10, .semibold))
                .tracking(1.5)
                .foregroundStyle(InsightsDeckPalette.softSage)
            let maximum = normal.weekdays.compactMap(\.averageCalories).max() ?? 0
            ForEach(normal.weekdays) { day in
                HStack(spacing: 9) {
                    Text(day.label)
                        .font(.rafeSans(11, .medium))
                        .foregroundStyle(InsightsDeckPalette.cream)
                        .frame(width: 35, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(InsightsDeckPalette.cream.opacity(0.10))
                            if let average = day.averageCalories {
                                Capsule()
                                    .fill(InsightsDeckPalette.rhythmAqua.opacity(0.82))
                                    .frame(width: geometry.size.width * barFraction(average, maximum: maximum))
                            }
                        }
                    }
                    .frame(height: 7)
                    .accessibilityHidden(true)
                    Text(day.averageCalories.map { "\($0.formatted(.number.locale(Locale.current))) kcal" } ?? "—")
                        .font(.rafeSans(10, .medium).monospacedDigit())
                        .foregroundStyle(InsightsDeckPalette.softSage)
                        .frame(width: 68, alignment: .trailing)
                    Text("\(day.tendedDays)d")
                        .font(.rafeSans(9, .medium).monospacedDigit())
                        .foregroundStyle(InsightsDeckPalette.softSage.opacity(0.8))
                        .frame(width: 24, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("\(day.label), \(day.averageCalories.map { "\($0) kilocalories" } ?? "no tended days"), \(day.tendedDays) tended days"))
            }
            Text("Averages use \(normal.tendedDays) tended days from your own logs.")
                .font(.rafeSans(10.5, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage.opacity(0.85))
            if let observation = normal.observation {
                observationLine(observation)
            }
        }
    }

    private func barFraction(_ value: Int, maximum: Int) -> CGFloat {
        guard maximum > 0, value > 0 else { return 0 }
        return CGFloat(min(max(Double(value) / Double(maximum), 0), 1))
    }

    private func factLine(title: String, value: String, detail: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.rafeSans(12, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
                .frame(width: 82, alignment: .leading)
            Text(value)
                .font(.rafeSans(12, .medium).monospacedDigit())
                .foregroundStyle(InsightsDeckPalette.rhythmAqua)
            if let detail {
                Text(detail)
                    .font(.rafeSans(10.5, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func observationLine(_ text: String) -> some View {
        Text(text)
            .font(.rafeSerif(13, .medium).italic())
            .foregroundStyle(InsightsDeckPalette.cream.opacity(0.92))
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(InsightsDeckPalette.cream.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
