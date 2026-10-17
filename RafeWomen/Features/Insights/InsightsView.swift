//
//  InsightsView.swift
//  RafeWomen
//
//  The Insights tab: weekly calorie and macro trends, intake versus the
//  daily target, a meal-type breakdown, a balance summary and stage-aware
//  notes. Everything is generated locally by InsightsGenerator; nothing
//  leaves the device.
//

import SwiftUI
import SwiftData

struct InsightsLegacyView: View {

    @Environment(\.modelContext) private var modelContext

    @Query private var profiles: [WomanProfile]
    @Query(sort: [SortDescriptor(\Meal.createdAt, order: .reverse)])
    private var allMeals: [Meal]

    @State private var target: DailyTarget?

    private var profile: WomanProfile? {
        profiles.max { $0.updatedAt < $1.updatedAt }
    }

    private var summary: InsightsSummary {
        InsightsGenerator.summary(
            meals: allMeals,
            target: target,
            profile: profile?.makeSnapshot()
        )
    }

    var body: some View {
        let summary = summary
        ScrollView {
            VStack(spacing: RafeSpacing.l) {
                RafeSectionHeader(
                    title: "Insights",
                    subtitle: "Patterns from your own meals, computed entirely on your device."
                )

                if summary.daysLogged == 0 {
                    RafeEmptyState(
                        iconName: "chart.bar",
                        title: "No meals this week",
                        message: "Log a few meals and weekly energy and macro patterns will gather here."
                    )
                } else {
                    weeklyCard(summary)
                    if target != nil {
                        targetCard(summary)
                    }
                    mealTypeCard(summary)
                    if let balance = summary.balance {
                        balanceCard(balance)
                    }
                    insightsSection(summary)
                }

                privacyNote
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.top, RafeSpacing.m)
            .padding(.bottom, 130)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
        .task(id: profile?.updatedAt) {
            refreshTarget()
        }
    }

    // MARK: - Weekly bars

    private func weeklyCard(_ summary: InsightsSummary) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Spacer()
                Text("\(summary.daysLogged) of 7 days logged")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
            }

            WeeklyCaloriesChart(days: summary.days, targetCalories: target?.estimatedCalories)

            HStack(alignment: .firstTextBaseline) {
                Text("Average \(calories(summary.weeklyAverageCalories)) kcal/day")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(RafeColor.textPrimary)
                Spacer()
                if let target {
                    Text("Target \(calories(target.estimatedCalories)) kcal")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }
            }
        }
        .rafeCard()
    }

    // MARK: - Against the daily target

    private func targetCard(_ summary: InsightsSummary) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            Text("Against your target")
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)

            if let target, target.estimatedCalories > 0 {
                let delta = summary.weeklyAverageCalories - target.estimatedCalories
                Text(deltaLabel(delta: delta))
                    .font(.rafeSubheadline)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: RafeSpacing.m) {
                ForEach(summary.macroComparisons) { comparison in
                    MacroComparisonRow(comparison: comparison)
                }
            }
        }
        .rafeCard()
    }

    private func deltaLabel(delta: Double) -> String {
        let value = Int(abs(delta).rounded()).formatted()
        if delta <= 0 {
            return "\(value) kcal/day below your target on average — gentle room, no pressure."
        }
        return "\(value) kcal/day above your target on average — a nudge, not a judgment."
    }

    // MARK: - Meal-type breakdown

    private func mealTypeCard(_ summary: InsightsSummary) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            Text("Where your energy came from")
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)

            VStack(spacing: RafeSpacing.m) {
                ForEach(summary.mealTypeShares) { share in
                    MealTypeShareRow(share: share)
                }
            }
        }
        .rafeCard()
    }

    // MARK: - Balance summary

    private func balanceCard(_ balance: InsightsSummary.BalanceSummary) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            Text("Balance summary")
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)

            ShareBar(label: "Protein", fraction: balance.proteinShare, color: Theme.protein)
            ShareBar(label: "Carbs", fraction: balance.carbohydrateShare, color: Theme.butter)
            ShareBar(label: "Fat", fraction: balance.fatShare, color: Theme.periwinkle)

            Text(balance.message)
                .font(.rafeSubheadline)
                .foregroundStyle(RafeColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .rafeCard()
    }

    // MARK: - Insights

    private func insightsSection(_ summary: InsightsSummary) -> some View {
        VStack(spacing: RafeSpacing.m) {
            RafeSectionHeader(
                title: "This week's notes",
                subtitle: "Generated on your device from your own log."
            )

            ForEach(summary.insights, id: \.title) { insight in
                InsightCard(
                    insight: insight,
                    accent: accent(for: insight),
                    accentSoft: accentSoft(for: insight)
                )
            }
        }
    }

    private func accent(for insight: Insight) -> Color {
        if insight.category == .stage {
            return Theme.accent
        }
        switch insight.category {
        case .stage, .pattern, .safety: return RafeColor.sage
        case .encouragement: return RafeColor.coral
        }
    }

    private func accentSoft(for insight: Insight) -> Color {
        if insight.category == .stage {
            return Theme.surfaceInset
        }
        switch insight.category {
        case .stage, .pattern, .safety: return RafeColor.sageSoft
        case .encouragement: return RafeColor.coralSoft
        }
    }

    private var privacyNote: some View {
        RafeInfoNote(
            iconName: "lock",
            text: "Everything in Insights is computed locally from your own log. Nothing about you, your meals or your health leaves this device."
        )
    }

    // MARK: - Target

    /// Uses the most recent stored target; if none exists yet, computes
    /// one locally without persisting (the Home dashboard persists).
    private func refreshTarget() {
        let repository = DailyTargetRepository(modelContext: modelContext)
        if let stored = try? repository.latestTarget() {
            target = stored
        } else if let profile {
            target = VersionedNutritionCalculator()
                .calculateTarget(for: profile.makeSnapshot(), date: .now)
        }
    }

    private func calories(_ value: Double) -> String {
        Int(value.rounded()).formatted()
    }
}

// MARK: - Weekly bar chart

/// A simple, calm bar visualization: seven day-buckets, an optional
/// dashed reference line at the daily target, coral for today.
private struct WeeklyCaloriesChart: View {

    let days: [InsightsSummary.DayIntake]
    var targetCalories: Double?

    var body: some View {
        VStack(spacing: RafeSpacing.xs) {
            GeometryReader { geometry in
                let spacing: CGFloat = 10
                let count = max(days.count, 1)
                let barWidth = max((geometry.size.width - spacing * CGFloat(count - 1)) / CGFloat(count), 8)
                let maxValue = max(targetCalories ?? 0, days.map(\.calories).max() ?? 0, 1)

                ZStack(alignment: .bottom) {
                    if let targetCalories, targetCalories > 0 {
                        Rectangle()
                            .fill(RafeColor.textSecondary.opacity(0.45))
                            .frame(height: 1)
                            .offset(y: -(geometry.size.height * targetCalories / maxValue - 1))
                            .overlay(alignment: .trailing) {
                                Text("target")
                                    .font(.caption2)
                                    .foregroundStyle(RafeColor.textSecondary.opacity(0.7))
                                    .fixedSize()
                                    .offset(x: 0, y: -(geometry.size.height * targetCalories / maxValue - 1))
                            }
                    }

                    HStack(alignment: .bottom, spacing: spacing) {
                        ForEach(days) { day in
                            bar(for: day, maxHeight: geometry.size.height, maxValue: maxValue)
                                .frame(width: barWidth)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .frame(height: 132)

            HStack(spacing: 10) {
                ForEach(days) { day in
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption2)
                        .foregroundStyle(day.isToday ? RafeColor.coral : RafeColor.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Weekly calorie bars"))
        .accessibilityValue(Text(accessibilitySummary))
    }

    private var accessibilitySummary: String {
        let logged = days.filter { $0.mealCount > 0 }
        guard !logged.isEmpty else { return "No meals logged this week" }
        let descriptions = logged.map { day in
            "\(day.date.formatted(.dateTime.weekday(.wide))): \(Int(day.calories.rounded())) kilocalories"
        }
        return descriptions.joined(separator: ", ")
    }

    private func bar(for day: InsightsSummary.DayIntake, maxHeight: CGFloat, maxValue: Double) -> some View {
        let fraction = day.calories / maxValue
        let height = day.mealCount > 0 ? max(maxHeight * fraction, 5) : 2
        return UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6)
            .fill(day.isToday ? RafeColor.coral : Theme.track)
            .overlay(
                // The pale past-day track fill gets a 1pt edge so it
                // still reads on the Oat card.
                UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6)
                    .stroke(Theme.trackEdge, lineWidth: 1)
            )
            .frame(height: height)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(.easeInOut(duration: 0.3), value: height)
            .accessibilityLabel(Text(day.date.formatted(.dateTime.weekday(.wide))))
            .accessibilityValue(Text("\(Int(day.calories.rounded())) kilocalories"))
    }
}

// MARK: - Macro comparison row

private struct MacroComparisonRow: View {

    let comparison: InsightsSummary.MacroComparison

    private var fraction: Double {
        guard let targetGrams = comparison.targetGrams, targetGrams > 0 else { return 0 }
        return min(comparison.weeklyAverageGrams / targetGrams, 1)
    }

    var body: some View {
        HStack(spacing: RafeSpacing.m) {
            Image(systemName: comparison.iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(RafeColor.sage)
                .frame(width: 34, height: 34)
                .background(RafeColor.sageSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(comparison.name)
                        .font(.rafeFootnote.weight(.semibold))
                        .foregroundStyle(RafeColor.textPrimary)
                    Spacer()
                    Text(valueText)
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .monospacedDigit()
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.track)
                        Capsule()
                            .fill(Self.macroColor(for: comparison.name))
                            .frame(width: max(geometry.size.width * fraction, fraction > 0 ? 6 : 0))
                            .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                            .animation(.easeInOut(duration: 0.3), value: fraction)
                    }
                }
                .frame(height: 6)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var valueText: String {
        let average = Int(comparison.weeklyAverageGrams.rounded())
        if let targetGrams = comparison.targetGrams {
            return "avg \(average) / \(Int(targetGrams.rounded())) g"
        }
        return "avg \(average) g"
    }

    /// Macro bars use the macro tokens themselves; the row's name
    /// labels the color, so color is never the only carrier.
    private static func macroColor(for name: String) -> Color {
        switch name {
        case "Protein": return Theme.protein
        case "Carbs": return Theme.butter
        default: return Theme.periwinkle
        }
    }
}

// MARK: - Meal-type share row

private struct MealTypeShareRow: View {

    let share: InsightsSummary.MealTypeShare

    var body: some View {
        HStack(spacing: RafeSpacing.m) {
            Image(systemName: share.type.iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onPetal)
                .frame(width: 34, height: 34)
                .background(RafeColor.coralSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(share.type.title)
                        .font(.rafeFootnote.weight(.semibold))
                        .foregroundStyle(RafeColor.textPrimary)
                    Spacer()
                    Text("\(Int(share.calories.rounded())) kcal · \(Int((share.share * 100).rounded()))%")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .monospacedDigit()
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.track)
                        Capsule()
                            .fill(RafeColor.coral.opacity(0.85))
                            .frame(width: max(geometry.size.width * share.share, 6))
                            .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                            .animation(.easeInOut(duration: 0.3), value: share.share)
                    }
                }
                .frame(height: 6)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Balance share bar

private struct ShareBar: View {

    let label: String
    let fraction: Double
    let color: Color

    var body: some View {
        HStack(spacing: RafeSpacing.s) {
            Text(label)
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(RafeColor.textPrimary)
                .frame(width: 64, alignment: .leading)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule()
                        .fill(color)
                        .frame(width: max(geometry.size.width * fraction, 4))
                        .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                        .animation(.easeInOut(duration: 0.3), value: fraction)
                }
            }
            .frame(height: 8)

            Text("\(Int((fraction * 100).rounded()))%")
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Insight card

private struct InsightCard: View {

    let insight: Insight
    var accent: Color = RafeColor.sage
    var accentSoft: Color = RafeColor.sageSoft

    var body: some View {
        HStack(alignment: .top, spacing: RafeSpacing.m) {
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 36, height: 36)
                .background(accentSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(insight.title)
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Text(insight.message)
                    .font(.rafeSubheadline)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .rafeCard()
        .accessibilityElement(children: .combine)
    }

    private var iconName: String {
        switch insight.category {
        case .stage: return "sparkles"
        case .pattern: return "chart.line.uptrend.xyaxis"
        case .encouragement: return "heart"
        case .safety: return "shield"
        }
    }
}

#Preview {
    InsightsLegacyView()
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Insights, dark") {
    InsightsLegacyView()
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(\.colorScheme, .dark)
}
