import SwiftUI

struct GardenGridView: View {
    let days: [DaySummary]
    let selectedIndex: Int
    let cycleEnabled: Bool
    let isLoading: Bool
    let reduceMotion: Bool
    var onSelect: (Int) -> Void

    private let calendar: Calendar

    init(
        days: [DaySummary],
        selectedIndex: Int,
        cycleEnabled: Bool,
        isLoading: Bool,
        reduceMotion: Bool,
        calendar: Calendar = .current,
        onSelect: @escaping (Int) -> Void
    ) {
        self.days = days
        self.selectedIndex = selectedIndex
        self.cycleEnabled = cycleEnabled
        self.isLoading = isLoading
        self.reduceMotion = reduceMotion
        self.calendar = calendar
        self.onSelect = onSelect
    }

    private var leadingOffset: Int {
        guard let first = days.first else { return 0 }
        return GardenGridLayout.leadingOffset(for: first.date, calendar: calendar)
    }

    private var rowCount: Int {
        GardenGridLayout.rowCount(dayCount: days.count, leadingOffset: leadingOffset)
    }

    var body: some View {
        VStack(spacing: 3) {
            weekdayHeader
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(0..<rowCount, id: \.self) { week in
                        weekRow(week)
                    }
                }
            }
            phaseLegend
                .opacity(cycleEnabled ? 1 : 0)
                .accessibilityHidden(!cycleEnabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("sixtyDaysGardenGrid")
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let symbols = calendar.veryShortWeekdaySymbols
                let weekdayIndex = (calendar.firstWeekday - 1 + offset) % symbols.count
                Text(symbols[weekdayIndex])
                    .font(.rafeSans(9, .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(calendar.weekdaySymbols[weekdayIndex])
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Weekdays, starting with \(calendar.weekdaySymbols[calendar.firstWeekday - 1])")
    }

    private func weekRow(_ week: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { column in
                let index = week * 7 + column - leadingOffset
                if days.indices.contains(index) {
                    GardenDayCell(
                        day: days[index],
                        index: index,
                        isSelected: selectedIndex == index,
                        cycleEnabled: cycleEnabled,
                        animateEntrance: !isLoading,
                        reduceMotion: reduceMotion,
                        calendar: calendar
                    ) {
                        onSelect(index)
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Week \(week + 1)")
    }

    private var phaseLegend: some View {
        HStack(spacing: 4) {
            legendItem("menstrual", color: Self.phaseColor(.menstrual))
            Text("·").foregroundStyle(Theme.textSecondary)
            legendItem("follicular", color: Self.phaseColor(.follicular))
            Text("·").foregroundStyle(Theme.textSecondary)
            legendItem("mid-cycle", color: Self.phaseColor(.midCycle))
            Text("·").foregroundStyle(Theme.textSecondary)
            legendItem("luteal", color: Self.phaseColor(.luteal))
        }
        .font(.rafeSans(8.5, .medium))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, minHeight: 12, alignment: .center)
    }

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 4, height: 4)
            Text(title).foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    static func phaseColor(_ phase: SixtyDaysCyclePhase) -> Color {
        switch phase {
        case .menstrual: Theme.petal
        case .follicular: Theme.accent
        case .midCycle: Theme.butter
        case .luteal: Theme.periwinkle
        }
    }
}

private struct GardenDayCell: View {
    let day: DaySummary
    let index: Int
    let isSelected: Bool
    let cycleEnabled: Bool
    let animateEntrance: Bool
    let reduceMotion: Bool
    let calendar: Calendar
    var onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 0) {
                Text(day.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.rafeSans(9, .medium).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)

                DaySymbolView(meals: day.mealCount, size: 28)
                    .frame(width: 28, height: 24)
                    .scaleEffect(reduceMotion ? 1 : (appeared ? 1 : 0.3))
                    .opacity(appeared ? 1 : 0)

                Circle()
                    .fill(day.lifeStage.phase.map(GardenGridView.phaseColor) ?? .clear)
                    .frame(width: 4, height: 4)
                    .opacity(cycleEnabled && day.lifeStage.stage == .cycle && day.lifeStage.phase != nil ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(colorScheme == .dark ? 0.07 : 0.6))
                }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.accent, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onAppear(perform: prepareEntrance)
        .onChange(of: animateEntrance) { _, newValue in
            if newValue { prepareEntrance() }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.18) : nil, value: appeared)
    }

    private var accessibilityLabel: String {
        let date = day.date.formatted(date: .complete, time: .omitted)
        guard day.isTended else { return "\(date), resting day" }
        let calories = day.calories.formatted(.number.locale(Locale.current))
        var label = "\(date), \(day.mealCount) meals, \(calories) kilocalories"
        if cycleEnabled, day.lifeStage.stage == .cycle, let phase = day.lifeStage.phase {
            label += ", \(phase.title) phase"
        }
        return label
    }

    private func prepareEntrance() {
        guard animateEntrance else {
            appeared = true
            return
        }
        appeared = false
        let delay = 0.12 + Double(index) * 0.016
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.62)) {
                    appeared = true
                }
            }
        }
    }
}
