//
//  WeightCardSheet.swift
//  RafeWomen
//
//  A private, stage-aware reading of the user's weight notes. All values and
//  chart points come from the prepared WeightCardModel.
//

import Charts
import SwiftUI

struct WeightCardSheet: View {
    let model: WeightCardModel
    var onOpenLightnessPath: () -> Void

    @EnvironmentObject private var settingsData: RafeOnboardingData
    @AppStorage(WeightNumberVisibility.key) private var hideNumbers = false
    @State private var selectedFact = 0
    @State private var showingLogSheet = false
    @State private var logKilograms = 0.0

    private let perspectiveFacts = [
        "One reading is a moment; a longer view tells a kinder story.",
        "Sleep, seasons and daily rhythms can all shift the number a little.",
        "Showing up for a note is enough. No number has to be earned."
    ]

    private var unit: WeightDisplayUnit { .preferred }
    private var latestEntry: WeightRecord? { model.range(.all).latestEntry }
    private var hidesPace: Bool { model.stage == .pregnant || model.stage == .breastfeeding }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading
            todayCard
            directionCard
            trendCard
            perspectiveCard
            milestonesCard
            logButton
            Text("Information, never a grade.")
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .padding(.horizontal, 4)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rafeSheet(isPresented: $showingLogSheet) {
            logWeightSheet
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.copy.eyebrow)
                .font(.rafeSans(11, .bold))
                .tracking(1.84)
                .foregroundStyle(InsightsDeckPalette.weightPetal)
            Text(model.copy.headline)
                .font(.rafeSerif(23, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !model.copy.supportingLine.isEmpty {
                Text(model.copy.supportingLine)
                    .font(.rafeSans(13, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TODAY")
                        .font(.rafeSans(11, .bold))
                        .tracking(1.5)
                        .foregroundStyle(InsightsDeckPalette.weightPetal)
                    Text(latestWeightText)
                        .font(.rafeSerif(38, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(InsightsDeckPalette.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("Your latest note")
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                }
                Spacer(minLength: 0)
                Button { hideNumbers.toggle() } label: {
                    Image(systemName: hideNumbers ? "eye.slash" : "eye")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(InsightsDeckPalette.cream)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(InsightsDeckPalette.cream.opacity(0.08)))
                        .overlay(Circle().strokeBorder(InsightsDeckPalette.cream.opacity(0.18), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(hideNumbers ? "Show weight numbers" : "Hide weight numbers"))
                .accessibilityHint(Text("Hides weight values and trend charts in Insights and Lightness Path"))
            }

            Rectangle()
                .fill(InsightsDeckPalette.cream.opacity(0.12))
                .frame(height: 1)

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(hidesPace ? "CHECK-INS" : "RECENT CHANGE")
                        .font(.rafeSans(11, .bold))
                        .tracking(1.35)
                        .foregroundStyle(InsightsDeckPalette.weightPetal)
                    Text(recentChangeText)
                        .font(.rafeSerif(25, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(InsightsDeckPalette.cream)
                    Text(hidesPace ? "moments recorded" : "across your notes")
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(InsightsDeckPalette.weightPetal.opacity(0.10))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(InsightsDeckPalette.weightPetal.opacity(0.28), lineWidth: 1)
        }
    }

    private var latestWeightText: String {
        guard let latestEntry else { return "No check-ins yet" }
        return WeightNumberVisibility.display(
            unit.formatted(kilograms: latestEntry.kg),
            label: "Weight",
            hidden: hideNumbers
        )
    }

    private var recentChangeText: String {
        if hidesPace { return "\(model.entryCount)" }
        guard let change = model.recentChangeKilograms else { return "—" }
        guard !hideNumbers else { return "Hidden" }
        return unit.formattedChange(kilograms: change)
    }

    private var directionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your direction")
                    .font(.rafeSerif(20, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                Spacer()
                Text(goalLabel)
                    .font(.rafeSans(12, .semibold).monospacedDigit())
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            if let goal = model.goalKilograms {
                if hidesPace {
                    HStack(alignment: .firstTextBaseline) {
                        Text(visibleWeight(goal))
                            .font(.rafeSerif(22, .semibold))
                            .foregroundStyle(InsightsDeckPalette.cream)
                        Spacer()
                        Text("Saved direction")
                            .font(.rafeSans(12, .semibold))
                            .foregroundStyle(InsightsDeckPalette.softSage)
                    }
                    Text("Your check-ins are a record, never a pace to meet.")
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                } else if hideNumbers {
                    Text("Your direction stays private while weight numbers are hidden.")
                        .font(.rafeSans(13, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let progress = model.directionProgress {
                    WeightDirectionLane(points: model.directionPoints, progress: progress)
                        .frame(height: 70)
                        .accessibilityHidden(true)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(Int((progress * 100).rounded()))% of the way")
                            .font(.rafeSans(13, .bold).monospacedDigit())
                            .foregroundStyle(InsightsDeckPalette.cream)
                        Spacer(minLength: 0)
                        Text("No deadline. Change it, or let it go, anytime.")
                            .font(.rafeSans(11, .medium))
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(InsightsDeckPalette.softSage)
                    }
                }
            } else {
                Text("No direction is set. A goal is optional and can be changed or removed anytime.")
                    .font(.rafeSans(13, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose a direction", action: onOpenLightnessPath)
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(InsightsDeckPalette.weightPetal)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background { cardSurface }
    }

    private var goalLabel: String {
        guard let goal = model.goalKilograms else { return "No goal set" }
        return hideNumbers ? "Goal · Hidden" : "Goal · \(unit.formatted(kilograms: goal))"
    }

    private func visibleWeight(_ kilograms: Double) -> String {
        WeightNumberVisibility.display(
            unit.formatted(kilograms: kilograms),
            label: "Weight",
            hidden: hideNumbers
        )
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your trend")
                    .font(.rafeSerif(20, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                Spacer()
                Text("last 60 days")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
            }

            if hideNumbers {
                Text("Your trend stays hidden while weight numbers are hidden.")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .frame(maxWidth: .infinity, minHeight: 124, alignment: .center)
                    .background(InsightsDeckPalette.cream.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else if model.sixtyDayTrend.chartEntries.isEmpty {
                Text("No check-ins in the last 60 days.")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .frame(maxWidth: .infinity, minHeight: 124, alignment: .center)
                    .background(InsightsDeckPalette.cream.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                WeightCardTrendChart(summary: model.sixtyDayTrend, unit: unit)
                    .frame(height: 124)
                HStack {
                    Text(model.sixtyDayTrend.chartStart.formatted(date: .abbreviated, time: .omitted))
                    Spacer()
                    Text("Today")
                }
                .font(.rafeSans(11, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("Trend pace")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                Spacer()
                if hidesPace {
                    Text("A record, never a pace to meet")
                        .font(.rafeSans(11, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                } else if hideNumbers {
                    Text("Hidden")
                        .font(.rafeSans(12, .semibold))
                        .foregroundStyle(InsightsDeckPalette.cream)
                } else if let pace = model.sixtyDayTrend.paceKilogramsPerWeek {
                    Text(unit.formattedChange(kilograms: pace) + "/week")
                        .font(.rafeSans(13, .bold).monospacedDigit())
                        .foregroundStyle(InsightsDeckPalette.cream)
                } else {
                    Text("More check-ins will reveal a pace")
                        .font(.rafeSans(11, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                }
            }
            .padding(.top, 8)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(InsightsDeckPalette.cream.opacity(0.1))
                    .frame(height: 1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background { cardSurface }
    }

    private var perspectiveCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("A little perspective")
                    .font(.rafeSerif(20, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                Spacer()
                Text("\(selectedFact + 1) / \(perspectiveFacts.count)")
                    .font(.rafeSans(12, .semibold).monospacedDigit())
                    .foregroundStyle(InsightsDeckPalette.softSage)
            }
            Text(perspectiveFacts[selectedFact])
                .font(.rafeSans(14, .medium))
                .foregroundStyle(InsightsDeckPalette.cream)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            HStack(spacing: 2) {
                ForEach(perspectiveFacts.indices, id: \.self) { index in
                    Button {
                        selectedFact = index
                        RafeFeedback.haptic(.selection)
                    } label: {
                        Capsule()
                            .fill(index == selectedFact ? InsightsDeckPalette.weightPetal : InsightsDeckPalette.cream.opacity(0.22))
                            .frame(width: index == selectedFact ? 22 : 8, height: 7)
                            .frame(width: 30, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Perspective note \(index + 1)"))
                    .accessibilityAddTraits(index == selectedFact ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background { cardSurface }
    }

    private var milestonesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Milestones")
                .font(.rafeSerif(20, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
            ForEach(model.milestones) { milestone in
                HStack(spacing: 12) {
                    Image(systemName: milestone.achieved ? "checkmark" : milestone.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(milestone.achieved ? InsightsDeckPalette.nightPine : InsightsDeckPalette.softSage)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(milestone.achieved ? InsightsDeckPalette.weightPetal : InsightsDeckPalette.cream.opacity(0.06)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(milestone.title)
                            .font(.rafeSans(13, .semibold))
                            .foregroundStyle(InsightsDeckPalette.cream)
                        Text(milestone.detail)
                            .font(.rafeSans(11, .medium))
                            .foregroundStyle(InsightsDeckPalette.softSage)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 52)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .background { cardSurface }
    }

    private var logButton: some View {
        Button(action: prepareLogSheet) {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                Text("Log today")
                    .font(.rafeSans(16, .bold))
            }
            .foregroundStyle(InsightsDeckPalette.nightPine)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(InsightsDeckPalette.weightPetal))
        }
        .buttonStyle(.plain)
    }

    private var logWeightSheet: some View {
        RafeSheetCard(
            eyebrow: Text("YOUR · LIGHTNESS PATH"),
            title: Text("Log today"),
            icon: { RafeSheetSymbol(systemName: "scalemass", tint: InsightsDeckPalette.weightPetal) }
        ) {
            VStack(spacing: 12) {
                Text("A check-in is a note, not a verdict.")
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                HStack(spacing: 18) {
                    Button { adjustLogWeight(by: -0.1) } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.rafeOat))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Decrease weight by 0.1 \(unit.symbol)"))
                    Text(hideNumbers ? "Hidden" : unit.formatted(kilograms: logKilograms))
                        .font(.themeSerif(size: 25, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.rafeBrand)
                        .frame(minWidth: 120)
                    Button { adjustLogWeight(by: 0.1) } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.rafeOat))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Increase weight by 0.1 \(unit.symbol)"))
                }
                .foregroundStyle(Color.rafeStroke)
            }
        } actions: {
            Button("Save check-in", action: saveWeight)
                .buttonStyle(RafeSheetPrimaryButtonStyle())
            Button("Not now") { showingLogSheet = false }
                .buttonStyle(RafeSheetSecondaryButtonStyle())
        }
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(InsightsDeckPalette.cream.opacity(0.045))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(InsightsDeckPalette.cream.opacity(0.09), lineWidth: 1)
            }
    }

    private func prepareLogSheet() {
        let current = latestEntry?.kg ?? YouLogic.currentWeight(settingsData)
        guard current.isFinite, (30...300).contains(current) else { return }
        logKilograms = current
        showingLogSheet = true
    }

    private func adjustLogWeight(by displayAmount: Double) {
        let current = unit.value(fromKilograms: logKilograms)
        let minimum = unit.value(fromKilograms: 30)
        let maximum = unit.value(fromKilograms: 300)
        let next = min(max(current + displayAmount, minimum), maximum)
        logKilograms = unit.kilograms(fromValue: next)
    }

    private func saveWeight() {
        guard (30...300).contains(logKilograms), WeightStore.shared.log(logKilograms) != nil else { return }
        settingsData.weight = logKilograms
        settingsData.persist()
        showingLogSheet = false
    }
}

private struct WeightCardTrendChart: View {
    let summary: WeightRangeSummary
    let unit: WeightDisplayUnit

    private var chartYDomain: ClosedRange<Double> {
        let values = summary.chartEntries.map { unit.value(fromKilograms: $0.kg) }
        guard let minimum = values.min(), let maximum = values.max() else { return 50...70 }
        let padding = max((maximum - minimum) * 0.18, 0.6)
        return (minimum - padding)...(maximum + padding)
    }

    var body: some View {
        Chart {
            if summary.chartEntries.count > 1 {
                ForEach(summary.chartEntries) { entry in
                    LineMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", unit.value(fromKilograms: entry.kg))
                    )
                    .interpolationMethod(.linear)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(InsightsDeckPalette.weightPetal)
                }
            }
            ForEach(summary.chartEntries) { entry in
                PointMark(
                    x: .value("Date", entry.date),
                    y: .value("Weight", unit.value(fromKilograms: entry.kg))
                )
                .symbolSize(22)
                .foregroundStyle(InsightsDeckPalette.cream)
            }
        }
        .chartXScale(domain: summary.chartDomain)
        .chartYScale(domain: chartYDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(InsightsDeckPalette.cream.opacity(0.08))
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    .foregroundStyle(InsightsDeckPalette.softSage)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(InsightsDeckPalette.cream.opacity(0.08))
                AxisValueLabel().foregroundStyle(InsightsDeckPalette.softSage)
            }
        }
        .chartPlotStyle { plot in
            plot.background(
                InsightsDeckPalette.cream.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
        }
        .accessibilityLabel(Text("Weight history for the last 60 days, values in \(unit.symbol)"))
    }
}

private struct WeightDirectionLane: View {
    let points: [WeightDirectionPoint]
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = 14
            let laneWidth = max(geometry.size.width - inset * 2, 1)
            let centerY = geometry.size.height / 2
            ZStack {
                Capsule()
                    .fill(InsightsDeckPalette.cream.opacity(0.12))
                    .frame(height: 3)
                    .position(x: geometry.size.width / 2, y: centerY)
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: CGPoint(x: inset + laneWidth * CGFloat(first.progress), y: centerY))
                    for point in points.dropFirst() {
                        path.addLine(to: CGPoint(x: inset + laneWidth * CGFloat(point.progress), y: centerY))
                    }
                }
                .stroke(InsightsDeckPalette.weightPetal.opacity(0.88), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                ForEach(points) { point in
                    Circle()
                        .fill(InsightsDeckPalette.cream.opacity(0.65))
                        .frame(width: 7, height: 7)
                        .position(x: inset + laneWidth * CGFloat(point.progress), y: centerY)
                }
                Circle()
                    .fill(InsightsDeckPalette.cream)
                    .overlay(Circle().strokeBorder(InsightsDeckPalette.nightPine, lineWidth: 2.5))
                    .frame(width: 16, height: 16)
                    .position(x: inset + laneWidth * CGFloat(progress), y: centerY)
                Image(systemName: "leaf.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(InsightsDeckPalette.summaryButter)
                    .position(x: inset + laneWidth, y: centerY - 20)
            }
        }
    }
}
