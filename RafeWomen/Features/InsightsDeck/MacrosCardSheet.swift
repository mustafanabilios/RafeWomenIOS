//
//  MacrosCardSheet.swift
//  RafeWomen
//
//  The Macros card, real: selectable 7- and 30-day averages, calories and
//  macro goals, a discrete protein what-if, and stage-aware water context.
//

import SwiftUI

struct MacrosCardSheet: View {
    let model: MacrosCardModel
    @Binding var range: MacrosCardRange
    @Binding var extraGrams: Int
    let reduceMotion: Bool

    private var period: MacrosCardPeriodModel { model.period(for: range) }
    private var idea: ProteinWhatIf.Result? { period.proteinIdea(extraGrams: extraGrams) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading
            rangePicker
            caloriesCard
            if period.isReady {
                macroRows
                whatIf
            } else {
                lowDataCard
            }
            waterCard
            Text("Targets come from your profile. Information, never a grade.")
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR · AVERAGES")
                .font(.rafeSans(11.5, .bold))
                .tracking(1.84)
                .foregroundStyle(InsightsDeckPalette.macrosPeriwinkle)
            Text("Your plate, averaged. Only the days you logged count.")
                .font(.rafeSans(14, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 16)
    }

    private var rangePicker: some View {
        HStack(spacing: 4) {
            ForEach(MacrosCardRange.allCases) { selection in
                let isSelected = selection == range
                Button {
                    selectRange(selection)
                } label: {
                    Text(selection.title)
                        .font(.rafeSans(14, .bold))
                        .foregroundStyle(isSelected ? InsightsDeckPalette.nightPine : InsightsDeckPalette.cream)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if isSelected {
                                Capsule().fill(InsightsDeckPalette.macrosPeriwinkle)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 44)
        .background(Capsule().fill(InsightsDeckPalette.cream.opacity(0.06)))
        .overlay(Capsule().strokeBorder(InsightsDeckPalette.cream.opacity(0.12), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Average period")
    }

    private var caloriesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CALORIES")
                    .font(.rafeSans(11, .bold))
                    .tracking(1.5)
                    .foregroundStyle(InsightsDeckPalette.softSage)
                Spacer()
                Text("\(period.calorieDayCount) logged days")
                    .font(.rafeSans(11, .medium).monospacedDigit())
                    .foregroundStyle(InsightsDeckPalette.softSage)
            }

            CaloriesGauge(averageCalories: period.averageCalories, goalCalories: period.goalCalories)
                .frame(height: 142)

            Text(period.calorieNote)
                .font(.rafeSans(13, .medium))
                .foregroundStyle(InsightsDeckPalette.cream)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(cardSurface)
    }

    private var macroRows: some View {
        VStack(alignment: .leading, spacing: 15) {
            ForEach(period.lines) { line in
                macroRow(line)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(cardSurface)
    }

    private func macroRow(_ line: MacroLine) -> some View {
        let colour = colour(for: line.kind)
        let projectedProtein = line.kind == .protein ? idea?.proteinGrams : nil
        let baseFraction = trackFraction(line.averageGrams, goal: line.goalGrams)
        let projectedFraction = projectedProtein.map { trackFraction($0, goal: line.goalGrams) } ?? baseFraction

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Circle()
                    .fill(colour)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(line.kind.title)
                    .font(.rafeSans(14, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                Spacer(minLength: 8)
                Text(valueText(line))
                    .font(.rafeSans(12, .medium).monospacedDigit())
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(InsightsDeckPalette.cream.opacity(0.08))
                    if line.hasGoal {
                        Capsule()
                            .fill(colour)
                            .frame(width: geometry.size.width * baseFraction)
                        if projectedFraction > baseFraction {
                            MacroProjectionSegment(colour: colour)
                                .frame(width: geometry.size.width * (projectedFraction - baseFraction))
                                .offset(x: geometry.size.width * baseFraction)
                        }
                        Rectangle()
                            .fill(InsightsDeckPalette.cream)
                            .frame(width: 2, height: 14)
                            .offset(x: geometry.size.width / 1.3 - 1)
                    }
                }
                .frame(height: 14)
                .clipShape(Capsule())
            }
            .frame(height: 14)
            .accessibilityHidden(true)

            Text(progressNote(for: line, projectedProtein: projectedProtein))
                .font(.rafeSans(12, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rowAccessibilityLabel(line, projectedProtein: projectedProtein))
    }

    private func valueText(_ line: MacroLine) -> String {
        let average = MacroAmountText.wholeNumber(line.averageGrams)
        guard line.hasGoal else { return "\(average) g · no goal" }
        return "\(average) of \(MacroAmountText.wholeNumber(line.goalGrams)) g"
    }

    private func progressNote(for line: MacroLine, projectedProtein: Double?) -> String {
        guard line.hasGoal else { return "No personal goal is set for this nutrient." }
        let percentage = MacroAmountText.wholeNumber(line.averageGrams / line.goalGrams * 100)
        guard let projectedProtein, projectedProtein > line.averageGrams else {
            return "\(percentage)% of your goal"
        }
        let projectedPercentage = MacroAmountText.wholeNumber(projectedProtein / line.goalGrams * 100)
        return "\(percentage)% of your goal · about \(projectedPercentage)% with this idea"
    }

    private func rowAccessibilityLabel(_ line: MacroLine, projectedProtein: Double?) -> Text {
        let average = MacroAmountText.wholeNumber(line.averageGrams)
        guard line.hasGoal else {
            return Text("\(line.kind.title), average \(average) grams, no personal goal set")
        }
        let goal = MacroAmountText.wholeNumber(line.goalGrams)
        let projection = projectedProtein.map { ", about \(MacroAmountText.wholeNumber($0)) grams with the protein idea" } ?? ""
        return Text("\(line.kind.title), average \(average) grams of \(goal) gram goal\(projection)")
    }

    private func trackFraction(_ grams: Double, goal: Double) -> CGFloat {
        guard goal.isFinite, goal > 0, grams.isFinite, grams >= 0 else { return 0 }
        return CGFloat(min(max(grams / (goal * 1.3), 0), 1))
    }

    private func colour(for kind: MacroKind) -> Color {
        switch kind {
        case .protein: InsightsDeckPalette.mintGlow
        case .carbs: InsightsDeckPalette.summaryButter
        case .fat: InsightsDeckPalette.macrosPeriwinkle
        }
    }

    private var lowDataCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your \(range.title) macro picture is still forming.")
                .font(.rafeSerif(19, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
            Text("Averages appear once at least three days include macro details. Only your logged notes count.")
                .font(.rafeSans(13, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardSurface)
        .accessibilityElement(children: .combine)
    }

    private var whatIf: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What if you added a little protein?")
                .font(.rafeSerif(20, .semibold))
                .foregroundStyle(InsightsDeckPalette.cream)
                .fixedSize(horizontal: false, vertical: true)
            Text("Choose a step to preview the striped bar and the orbs above.")
                .font(.rafeSans(13, .medium))
                .foregroundStyle(InsightsDeckPalette.softSage)
                .fixedSize(horizontal: false, vertical: true)

            if let idea {
                if idea.stepsAvailable {
                    HStack(spacing: 8) {
                        ForEach(ProteinWhatIf.steps, id: \.self) { step in
                            stepPill(step)
                        }
                    }
                }

                Text(idea.line)
                    .font(.rafeSans(13, .medium))
                    .foregroundStyle(InsightsDeckPalette.cream)
                    .fixedSize(horizontal: false, vertical: true)

                if let note = idea.note {
                    Text(note)
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(ProteinWhatIf.disclaimer)
                .font(.rafeSerif(12, .medium).italic())
                .foregroundStyle(InsightsDeckPalette.softSage.opacity(0.8))
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(InsightsDeckPalette.macrosPeriwinkle.opacity(0.10))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(InsightsDeckPalette.macrosPeriwinkle.opacity(0.30), lineWidth: 1)
        }
    }

    private func stepPill(_ step: Int) -> some View {
        let isSelected = extraGrams == step
        return Button {
            guard extraGrams != step else { return }
            if reduceMotion {
                extraGrams = step
            } else {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                    extraGrams = step
                }
            }
            RafeFeedback.haptic(.selection)
        } label: {
            Text(step == 0 ? "None" : "+\(step) g")
                .font(.rafeSans(12, .semibold))
                .foregroundStyle(isSelected ? InsightsDeckPalette.nightPine : InsightsDeckPalette.cream)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    Capsule().fill(
                        isSelected
                            ? InsightsDeckPalette.macrosPeriwinkle
                            : InsightsDeckPalette.cream.opacity(0.10)
                    )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(step == 0 ? "No extra protein" : "Add \(step) grams of protein"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var waterCard: some View {
        HStack(alignment: .center, spacing: 18) {
            MacrosWaterGlass(ratio: period.waterRatio)
            VStack(alignment: .leading, spacing: 4) {
                Text("WATER")
                    .font(.rafeSans(11, .bold))
                    .tracking(1.5)
                    .foregroundStyle(InsightsDeckPalette.rhythmAqua)
                Text(waterText)
                    .font(.rafeSerif(30, .semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("a day, on average")
                    .font(.rafeSans(13, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                Text("Daily aim: \(litresText(period.waterGoalMilliliters)) L")
                    .font(.rafeSans(12, .medium))
                    .foregroundStyle(InsightsDeckPalette.cream.opacity(0.92))
                Text(HydrationGoal.note(for: period.currentStage))
                    .font(.rafeSans(11, .medium))
                    .foregroundStyle(InsightsDeckPalette.softSage)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(cardSurface)
        .accessibilityElement(children: .combine)
    }

    private var waterText: String {
        guard let average = period.averageWaterMilliliters, period.waterDayCount > 0 else {
            return "Not logged yet"
        }
        return "\(litresText(average)) L"
    }

    private func litresText(_ milliliters: Int) -> String {
        (Double(milliliters) / 1_000).formatted(.number.precision(.fractionLength(1)))
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(InsightsDeckPalette.cream.opacity(0.045))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(InsightsDeckPalette.cream.opacity(0.09), lineWidth: 1)
            }
    }

    private func selectRange(_ selection: MacrosCardRange) {
        guard range != selection else { return }
        if reduceMotion {
            range = selection
            extraGrams = 0
        } else {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                range = selection
                extraGrams = 0
            }
        }
        RafeFeedback.haptic(.selection)
    }
}

private struct CaloriesGauge: View {
    let averageCalories: Int?
    let goalCalories: Int

    private let maximumRatio = 1.4

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let radius = max(0, min(size.width / 2 - 12, size.height - 16))
            let center = CGPoint(x: size.width / 2, y: size.height - 8)
            let progress = progressFraction
            let angle = Double.pi + progress * Double.pi
            let marker = CGPoint(
                x: center.x + radius * CGFloat(cos(angle)),
                y: center.y + radius * CGFloat(sin(angle))
            )

            ZStack {
                CaloriesGaugeArc(start: 0, end: 1)
                    .stroke(InsightsDeckPalette.cream.opacity(0.10), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                if goalCalories > 0 {
                    CaloriesGaugeArc(start: 0.85 / maximumRatio, end: 1.15 / maximumRatio)
                        .stroke(InsightsDeckPalette.summaryButter.opacity(0.34), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                }
                if averageCalories != nil, goalCalories > 0, progress > 0 {
                    CaloriesGaugeArc(start: 0, end: progress)
                        .stroke(InsightsDeckPalette.macrosPeriwinkle, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    Circle()
                        .fill(InsightsDeckPalette.cream)
                        .overlay(Circle().strokeBorder(InsightsDeckPalette.nightPine, lineWidth: 3))
                        .frame(width: 18, height: 18)
                        .position(marker)
                }

                VStack(spacing: 4) {
                    Text(averageCalories.map { $0.formatted(.number.locale(Locale.current)) } ?? "—")
                        .font(.rafeSerif(38, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(InsightsDeckPalette.cream)
                    Text("kcal a day, on average")
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(InsightsDeckPalette.softSage)
                }
                .position(x: center.x, y: center.y - radius * 0.42)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
        }
    }

    private var progressFraction: Double {
        guard goalCalories > 0, let averageCalories else { return 0 }
        return min(max(Double(averageCalories) / Double(goalCalories) / maximumRatio, 0), 1)
    }

    private var accessibilityLabel: Text {
        guard let averageCalories else { return Text("No calorie average yet") }
        guard goalCalories > 0 else {
            return Text("Average \(averageCalories) kilocalories per logged day, no goal set")
        }
        return Text("Average \(averageCalories) kilocalories per logged day, goal \(goalCalories) kilocalories")
    }
}

private struct CaloriesGaugeArc: Shape {
    let start: Double
    let end: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = max(0, min(rect.width / 2 - 12, rect.height - 16))
        guard radius > 0, end > start else { return path }
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.maxY - 8),
            radius: radius,
            startAngle: .degrees(180 + start * 180),
            endAngle: .degrees(180 + end * 180),
            clockwise: false
        )
        return path
    }
}

private struct MacroProjectionSegment: View {
    let colour: Color

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            context.clip(to: Path(roundedRect: bounds, cornerRadius: size.height / 2))
            context.fill(Path(bounds), with: .color(colour.opacity(0.28)))
            var stripes = Path()
            var x = -size.height
            while x < size.width + size.height {
                stripes.move(to: CGPoint(x: x, y: size.height))
                stripes.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 6
            }
            context.stroke(stripes, with: .color(colour), lineWidth: 1.2)
        }
        .accessibilityHidden(true)
    }
}

private struct MacrosWaterGlass: View {
    let ratio: Double?

    var body: some View {
        GeometryReader { geometry in
            let glass = WaterGlassShape()
            ZStack(alignment: .bottom) {
                glass.fill(InsightsDeckPalette.cream.opacity(0.05))
                if let ratio {
                    Rectangle()
                        .fill(InsightsDeckPalette.rhythmAqua.opacity(0.82))
                        .frame(height: geometry.size.height * CGFloat(min(max(ratio, 0), 1)))
                        .frame(maxWidth: .infinity)
                }
                glass.stroke(InsightsDeckPalette.cream.opacity(0.55), lineWidth: 1.5)
            }
            .clipShape(glass)
        }
        .frame(width: 66, height: 104)
        .accessibilityHidden(true)
    }
}

private struct WaterGlassShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }
        let topInset = rect.width * 0.12
        let bottomInset = rect.width * 0.22
        let top = rect.minY + rect.height * 0.06
        let bottom = rect.maxY - rect.height * 0.06
        path.move(to: CGPoint(x: rect.minX + topInset, y: top))
        path.addLine(to: CGPoint(x: rect.maxX - topInset, y: top))
        path.addLine(to: CGPoint(x: rect.maxX - bottomInset, y: bottom - 5))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + bottomInset, y: bottom - 5),
            control: CGPoint(x: rect.midX, y: bottom + 4)
        )
        path.closeSubpath()
        return path
    }
}
