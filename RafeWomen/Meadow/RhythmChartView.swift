import SwiftUI

struct RhythmChartView: View {
    let days: [DaySummary]
    let selectedIndex: Int
    let goalKcal: Int
    let averageKcal: Int
    let cycleEnabled: Bool
    let isLoading: Bool
    var onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private let plotHeight: CGFloat = 224
    private let barSpacing: CGFloat = 1.7

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Calories, day by day")
                    .font(.rafeSans(15, .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Taller stems are fuller days. Short ones are resting days.")
                    .font(.rafeSans(10.5, .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            chartPlot

            if cycleEnabled {
                phaseStrip
            }

            HStack {
                Text("first day")
                Spacer()
                Text("day 30")
                Spacer()
                Text("today")
            }
            .font(.rafeSans(9, .medium))
            .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 12) {
                legendItem("logged", color: Theme.accent)
                legendItem("resting day", color: Theme.accentWarm)
                legendItem("selected", color: Theme.petal)
                Spacer(minLength: 0)
            }
            .font(.rafeSans(9, .medium))
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chartAccessibilityLabel)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint("Swipe up or down to select a day")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onSelect(min(selectedIndex + 1, max(days.count - 1, 0)))
            case .decrement: onSelect(max(selectedIndex - 1, 0))
            @unknown default: break
            }
        }
        .onAppear {
            guard !isLoading else { return }
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.2)) { appeared = true }
            } else {
                appeared = true
            }
        }
        .onChange(of: isLoading) { _, loading in
            if !loading { appeared = true }
        }
    }

    private var chartPlot: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let count = max(days.count, 1)
            let barWidth = max((width - CGFloat(max(count - 1, 0)) * barSpacing) / CGFloat(count), 1)
            let goalY = plotHeight - min(max(CGFloat(goalKcal) / 2_000 * plotHeight, 0), plotHeight)

            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: barSpacing) {
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                        let barHeight = height(for: day)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(barColor(for: day, at: index))
                            .frame(width: barWidth, height: barHeight)
                            .scaleEffect(
                                x: 1,
                                y: reduceMotion ? 1 : (appeared ? 1 : 0),
                                anchor: .bottom
                            )
                            .opacity(appeared ? 1 : 0)
                            .animation(
                                reduceMotion
                                    ? .easeInOut(duration: 0.2)
                                    : .spring(response: 0.42, dampingFraction: 0.82)
                                        .delay(0.1 + Double(index) * 0.012),
                                value: appeared
                            )
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: width, height: plotHeight, alignment: .bottom)

                if goalKcal > 0 {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: goalY))
                        path.addLine(to: CGPoint(x: width, y: goalY))
                    }
                    .stroke(
                        Theme.textSecondary.opacity(0.8),
                        style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [3, 3])
                    )
                    .accessibilityHidden(true)

                    Text("your daily goal").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.rafeSans(8, .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 4)
                        .background(Theme.surface.opacity(0.86), in: Capsule())
                        .position(x: min(max(width - 34, 38), width - 34), y: min(max(goalY - 9, 9), plotHeight - 9))
                        .accessibilityHidden(true)
                }
            }
            .frame(width: width, height: plotHeight)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let fraction = min(max(value.location.x / max(width, 1), 0), 0.9999)
                        onSelect(Int(fraction * CGFloat(count)))
                    }
            )
        }
        .frame(height: plotHeight)
    }

    private var phaseStrip: some View {
        GeometryReader { geometry in
            let count = max(days.count, 1)
            let barWidth = max((geometry.size.width - CGFloat(max(count - 1, 0)) * barSpacing) / CGFloat(count), 1)
            HStack(spacing: barSpacing) {
                ForEach(days) { day in
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(day.lifeStage.phase.map(GardenGridView.phaseColor) ?? Theme.track.opacity(0.5))
                        .frame(width: barWidth, height: 3)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }

    private var chartAccessibilityLabel: String {
        "Calories across sixty days, average \(averageKcal) kilocalories per tended day"
    }

    private var accessibilityValue: String {
        guard days.indices.contains(selectedIndex) else { return "No day selected" }
        let day = days[selectedIndex]
        return "\(day.date.formatted(date: .complete, time: .omitted)), \(day.isTended ? "\(day.calories) kilocalories" : "resting day")"
    }

    private func height(for day: DaySummary) -> CGFloat {
        guard day.isTended else { return 6 }
        let scaled = CGFloat(day.calories) / 2_000 * plotHeight
        return min(max(scaled, 6), plotHeight)
    }

    private func barColor(for day: DaySummary, at index: Int) -> Color {
        if index == selectedIndex { return Theme.petal }
        return day.isTended ? Theme.accent : Theme.accentWarm
    }

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(color).frame(width: 8, height: 4)
            Text(title)
        }
        .accessibilityElement(children: .combine)
    }
}
