import SwiftUI

struct MeadowDrawerView: View {
    let days: [MeadowDay]
    let target: Int

    @ObservedObject private var gatekeeper = Gatekeeper.shared

    private struct TidePhase: Identifiable {
        let name: String
        let lowerDay: Int
        let upperDay: Int
        let color: Color
        var id: String { name }
    }

    private struct MacroAverage: Identifiable {
        let name: String
        let color: Color
        let grams: Double
        var id: String { name }
    }

    private let phases: [TidePhase] = [
        TidePhase(name: "Menstrual", lowerDay: 1, upperDay: 5, color: Theme.periwinkle),
        TidePhase(name: "Follicular", lowerDay: 6, upperDay: 13, color: Theme.aquaMist),
        TidePhase(name: "Mid-cycle", lowerDay: 14, upperDay: 16, color: Theme.petal),
        TidePhase(name: "Luteal", lowerDay: 17, upperDay: 28, color: Theme.butter)
    ]

    private var lastSeven: [MeadowDay] { Array(days.suffix(7)) }
    private var loggedDays: [MeadowDay] { lastSeven.filter { !$0.isFallow } }

    private var macroAverages: [MacroAverage] {
        guard !loggedDays.isEmpty else {
            return [MacroAverage(name: "Protein", color: Theme.protein, grams: 0),
                    MacroAverage(name: "Carbohydrates", color: Theme.butter, grams: 0),
                    MacroAverage(name: "Fat", color: Theme.periwinkle, grams: 0)]
        }
        let divisor = Double(loggedDays.count)
        return [
            MacroAverage(name: "Protein", color: Theme.protein,
                         grams: loggedDays.reduce(0) { $0 + $1.proteinGrams } / divisor),
            MacroAverage(name: "Carbohydrates", color: Theme.butter,
                         grams: loggedDays.reduce(0) { $0 + $1.carbohydrateGrams } / divisor),
            MacroAverage(name: "Fat", color: Theme.periwinkle,
                         grams: loggedDays.reduce(0) { $0 + $1.fatGrams } / divisor)
        ]
    }

    private var maximumMacro: Double {
        max(macroAverages.map(\.grams).max() ?? 0, 1)
    }

    private var averageCalories: Int {
        guard !loggedDays.isEmpty else { return 0 }
        return loggedDays.reduce(0) { $0 + $1.kcal } / loggedDays.count
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Capsule()
                    .fill(Theme.track)
                    .frame(width: 38, height: 5)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 5)

                Text("Peek deeper")
                    .font(.system(size: 24, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.textPrimary)

                tideCard
                waveCard
                macroCard
                bloomTimeCard

                Text("Computed on your device. Nothing leaves Rafe.")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary.opacity(0.75))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 18)
            }
            .padding(.horizontal, 20)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    @ViewBuilder
    private var bloomTimeCard: some View {
        if gatekeeper.premium {
            bloomTimeControls
        } else {
            Button {
                gatekeeper.requestGate(.bloomNotify)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Morning bloom note · Premium")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var bloomTimeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { BloomNotifications.isEnabled },
                set: { enabled in
                    if enabled {
                        Task { await BloomNotifications.enableFromDrawer() }
                    } else {
                        BloomNotifications.setEnabled(false)
                    }
                }
            )) {
                Text("Morning bloom note")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.accent)

            HStack {
                Text("Bloom time")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                DatePicker("Bloom time", selection: Binding(
                    get: { BloomNotifications.preferredTime },
                    set: { BloomNotifications.preferredTime = $0 }
                ), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .tint(Theme.accent)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Theme.hairline, lineWidth: 1))
    }

    @ViewBuilder
    private var tideCard: some View {
        if gatekeeper.premium {
            fullTideCard
        } else {
            Button {
                gatekeeper.requestGate(.tideInsights)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Cycle tide")
                            .font(.system(size: 17, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text("See your nutrition tides across your cycle —")
                        .font(.system(size: 12, weight: .medium, design: .serif).italic())
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Text("Unlock cycle tide insights")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var fullTideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cycle tide")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)

            HStack(spacing: 16) {
                ZStack {
                    ForEach(phases) { phase in
                        Circle()
                            .trim(from: CGFloat(phase.lowerDay - 1) / 28,
                                  to: CGFloat(phase.upperDay) / 28)
                            .stroke(phase.color.opacity(0.72),
                                    style: StrokeStyle(lineWidth: 9, lineCap: .butt))
                            .rotationEffect(.degrees(-90))
                    }
                    VStack(spacing: 1) {
                        Text("\(days.count)")
                            .font(.system(size: 19, weight: .bold, design: .serif))
                            .monospacedDigit()
                        Text("days")
                            .font(.system(size: 9, weight: .medium))
                    }
                    .foregroundStyle(Theme.textPrimary)
                }
                .frame(width: 78, height: 78)
                .accessibilityLabel("Illustrative 28-day cycle ring")

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(phases) { phase in
                        HStack(spacing: 6) {
                            Circle().fill(phase.color).frame(width: 8, height: 8)
                            Text(phase.name)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer(minLength: 4)
                            Text("\(daysInPhase(phase))")
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                        }
                    }
                }
            }

            Text("Illustrative 28-day bands; cycle timing varies. Counts show the days represented in this meadow.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var waveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week, as a wave")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("kcal")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }

            GeometryReader { geometry in
                let values = lastSeven.map { CGFloat($0.kcal) }
                let maxValue = max(max(CGFloat(max(target, 1)), values.max() ?? 0), 1)
                let chartHeight = geometry.size.height - 16
                let points = values.enumerated().map { index, value in
                    CGPoint(
                        x: values.count <= 1 ? geometry.size.width / 2 : CGFloat(index) / CGFloat(values.count - 1) * (geometry.size.width - 12) + 6,
                        y: chartHeight - (value / maxValue) * chartHeight + 4
                    )
                }
                let targetY = chartHeight - (CGFloat(max(target, 0)) / maxValue) * chartHeight + 4

                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: targetY))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: targetY))
                    }
                    .stroke(Theme.textSecondary.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    if let first = points.first {
                        Path { path in
                            path.move(to: first)
                            for point in points.dropFirst() { path.addLine(to: point) }
                        }
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }

                    ForEach(points.indices, id: \.self) { index in
                        Circle()
                            .fill(lastSeven[index].isFallow ? Theme.track : Theme.accent)
                            .frame(width: 7, height: 7)
                            .position(points[index])
                    }
                }
            }
            .frame(height: 92)
            .accessibilityLabel("Daily calorie totals for the last seven days, with a line showing your target of \(target) calories")

            HStack {
                HStack(spacing: 5) {
                    Circle().fill(Theme.accent).frame(width: 7, height: 7)
                    Text("Intake")
                }
                HStack(spacing: 5) {
                    Capsule().fill(Theme.textSecondary.opacity(0.55)).frame(width: 13, height: 2)
                    Text("Target")
                }
                Spacer()
                Text("Average \(averageCalories.formatted()) · target \(target.formatted())")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var macroCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Your average macros")
                .font(.system(size: 17, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)
            Text("Grams per logged day · last 7 days")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, -8)

            ForEach(macroAverages) { macro in
                macroRow(macro)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func macroRow(_ macro: MacroAverage) -> some View {
        HStack(spacing: 9) {
            Circle().fill(macro.color).frame(width: 9, height: 9)
            Text(macro.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 92, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track).frame(height: 6)
                    Capsule()
                        .fill(macro.color)
                        .frame(width: geometry.size.width * CGFloat(min(macro.grams / maximumMacro, 1)), height: 6)
                }
            }
            .frame(height: 6)

            Text("\(Int(macro.grams.rounded())) g")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func daysInPhase(_ phase: TidePhase) -> Int {
        days.filter { $0.cycleDay >= phase.lowerDay && $0.cycleDay <= phase.upperDay }.count
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1))
    }
}
