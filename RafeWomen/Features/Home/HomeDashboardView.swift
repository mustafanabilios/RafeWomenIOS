//
//  HomeDashboardView.swift
//  RafeWomen
//
//  The real Home dashboard, redesigned to the v2 spec: greeting header,
//  life-stage pill, three-day switcher, a combined progress card, and
//  a per-meal-type row list. The daily target is still computed through
//  the versioned nutrition calculator and persisted for today; meals
//  come from the repository; past days read their stored target. All
//  numbers remain educational estimates. Logic lives in
//  HomePresentationModel — this file only presents it.
//

import SwiftUI
import SwiftData

struct HomeDashboardView: View {

    var onOpenProfile: () -> Void
    var onAddMeal: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AuthService.self) private var authService

    @Query private var profiles: [WomanProfile]
    @Query(sort: [SortDescriptor(\Meal.createdAt, order: .reverse)])
    private var allMeals: [Meal]

    @Query(sort: [SortDescriptor(\WaterLog.loggedAt, order: .reverse)])
    private var allWaterLogs: [WaterLog]

    /// Days back from today: 0 = Today, 1 = Yesterday, 2 = 2 days ago.
    @State private var selectedDayOffset = 0
    @State private var todaysTarget: DailyTarget?
    @State private var pastTarget: DailyTarget?
    @State private var isExplanationPresented = false
    @State private var editingMeal: Meal?
    @State private var mealPendingDeletion: Meal?

    private var profile: WomanProfile? {
        profiles.max { $0.updatedAt < $1.updatedAt }
    }

    private var selectedDate: Date {
        HomePresenter.date(forDayOffset: selectedDayOffset)
    }

    private var isToday: Bool {
        selectedDayOffset == 0
    }

    /// Today uses the freshly calculated target; past days read the
    /// version that produced them, falling back to today's estimate.
    private var displayTarget: DailyTarget? {
        isToday ? todaysTarget : (pastTarget ?? todaysTarget)
    }

    private var selectedMeals: [Meal] {
        HomePresenter.meals(on: selectedDate, from: allMeals)
    }

    private var dayTotals: HomeDayTotals {
        HomePresenter.totals(for: selectedMeals)
    }

    private var mealRows: [HomeMealRowModel] {
        HomePresenter.rows(
            for: selectedMeals,
            isToday: isToday,
            currentMealType: HomePresenter.currentMealType()
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HomeHeader(
                    name: greetingName,
                    action: onOpenProfile
                )

                LifeStagePill(
                    model: HomePresenter.stagePill(for: profile, on: selectedDate),
                    action: onOpenProfile
                )
                .padding(.top, 14)

                DaySwitcher(selection: $selectedDayOffset)
                    .padding(.top, 22)

                DailySummaryCard(
                    totals: dayTotals,
                    target: displayTarget,
                    onInfo: { isExplanationPresented = true },
                    isInfoEnabled: displayTarget != nil
                )
                .padding(.top, 18)

                mealsList
                    .padding(.top, 24)

                hydrationCard
                    .padding(.top, 24)
            }
            .padding(.horizontal, HomeTheme.screenPadding)
            .padding(.bottom, 160)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .background(HomeTheme.background.ignoresSafeArea())
        .sheet(isPresented: $isExplanationPresented) {
            TargetExplanationSheet(explanation: displayTarget?.explanation ?? "")
        }
        .sheet(item: $editingMeal) { meal in
            MealQuickEditSheet(meal: meal) {
                try? MealRepository(modelContext: modelContext).update(meal)
            }
        }
        .confirmationDialog(
            "Delete this meal?",
            isPresented: Binding(
                get: { mealPendingDeletion != nil },
                set: { if !$0 { mealPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete meal", role: .destructive) {
                if let meal = mealPendingDeletion {
                    delete(meal)
                }
                mealPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                mealPendingDeletion = nil
            }
        } message: {
            Text("This removes the meal from the log.")
        }
        .task(id: profile?.updatedAt) {
            refreshTarget(for: profile)
        }
        .task(id: selectedDayOffset) {
            loadTargetForSelectedDay()
        }
    }

    /// Display name from the Apple ID session, when there is one.
    private var greetingName: String? {
        let name = authService.session?.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name, !name.isEmpty, name != "Your Apple ID" else { return nil }
        return name
    }

    // MARK: - Meals list

    private var mealsList: some View {
        VStack(spacing: 10) {
            ForEach(mealRows) { row in
                MealRow(
                    row: row,
                    onOpen: {
                        if let meal = row.meals.first {
                            editingMeal = meal
                        } else {
                            onAddMeal()
                        }
                    },
                    onEdit: { editingMeal = $0 },
                    onDelete: { mealPendingDeletion = $0 }
                )
            }
        }
    }

    // MARK: - Stage context (kept for reuse outside Home)

    /// Stage-aware contextual messaging. Cycle phasing is a coarse
    /// educational approximation; pregnancy and breastfeeding copy never
    /// frames the target as a weight-loss prescription. The card itself
    /// moved out of the Home layout — the copy stays available here so it
    /// can be placed in Insights later without being rewritten.
    private func stageContext(for profile: WomanProfile) -> (title: String, message: String) {
        switch profile.activeLifeStage {
        case .normal:
            return (
                "Everyday balance",
                "Your target reflects your body data, \(profile.activityLevel.title.lowercased()) days and your goal to \(profile.nutritionGoal.title.lowercased())."
            )
        case .cycle:
            if let start = profile.lastPeriodStartDate, let length = profile.cycleLengthDays, length > 0 {
                let day = cycleDay(from: start, length: length)
                return (
                    "Cycle day \(day) · \(cyclePhase(day: day)) phase",
                    "Appetite and energy often shift across your cycle. Your target stays steady; patterns will surface in Insights."
                )
            }
            return (
                "Cycle context",
                "Add your last period start in Profile to see day-by-day cycle context."
            )
        case .pregnant:
            let week = profile.pregnancyWeek ?? 1
            let trimester = week < 14 ? "first" : week < 28 ? "second" : "third"
            return (
                "Pregnancy · week \(week)",
                "Your \(trimester)-trimester target includes a conservative pregnancy addition — never a weight-loss goal."
            )
        case .breastfeeding:
            let mode = profile.breastfeedingMode ?? .combination
            let baby = profile.babyAgeMonths.map { ", baby \($0) months" } ?? ""
            return (
                "Breastfeeding\(baby)",
                "\(mode.title) adds gentle, conservative nourishment on top of your base target."
            )
        }
    }

    private func cycleDay(from start: Date, length: Int) -> Int {
        HomePresenter.cycleDay(from: start, on: .now, length: length)
    }

    private func cyclePhase(day: Int) -> String {
        switch day {
        case ...5: return "menstrual"
        case 6...13: return "follicular"
        case 14...16: return "ovulatory"
        default: return "luteal"
        }
    }

    // MARK: - Hydration

    private var todaysWaterLogs: [WaterLog] {
        allWaterLogs.filter { Calendar.current.isDate($0.loggedAt, inSameDayAs: .now) }
    }

    private var waterTotalMilliliters: Double {
        todaysWaterLogs.reduce(0) { $0 + $1.amountMilliliters }
    }

    private var waterGoalMilliliters: Double {
        HydrationGoal.milliliters(for: profile?.activeLifeStage ?? .normal)
    }

    private var hydrationCard: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: RafeSpacing.s) {
                    Image(systemName: "drop.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HomeTheme.fat)
                        .frame(width: 34, height: 34)
                        .background(HomeTheme.chip)
                        .clipShape(Circle())

                    Text("Water")
                        .font(.rafeCardTitle)
                        .foregroundStyle(HomeTheme.ink)
                }

                Spacer()

                Text("\(liters(waterTotalMilliliters)) of \(liters(waterGoalMilliliters)) L")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(HomeTheme.muted)
                    .monospacedDigit()
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(HomeTheme.barTrack)
                    Capsule()
                        .fill(HomeTheme.fat)
                        .frame(width: max(8, geometry.size.width * waterFraction))
                        .animation(.easeInOut(duration: 0.3), value: waterFraction)
                }
            }
            .frame(height: 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Water intake"))
            .accessibilityValue(Text("\(Int(waterTotalMilliliters.rounded())) of \(Int(waterGoalMilliliters.rounded())) milliliters"))

            Text(HydrationGoal.note(for: profile?.activeLifeStage ?? .normal))
                .font(.rafeFootnote)
                .foregroundStyle(HomeTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: RafeSpacing.s) {
                waterQuickButton(title: "Glass", amount: 250)
                waterQuickButton(title: "Bottle", amount: 500)

                Spacer()

                if !todaysWaterLogs.isEmpty {
                    Button {
                        undoLastWater()
                    } label: {
                        Label("Undo last", systemImage: "arrow.uturn.backward")
                            .font(.rafeFootnote.weight(.semibold))
                            .foregroundStyle(HomeTheme.muted)
                    }
                    .accessibilityLabel(Text("Undo last water entry"))
                }
            }
        }
        .padding(16)
        .background(HomeTheme.card, in: RoundedRectangle(cornerRadius: 22))
        .shadow(color: Color.black.opacity(0.05), radius: 12, y: 5)
    }

    private var waterFraction: Double {
        guard waterGoalMilliliters > 0 else { return 0 }
        return min(max(waterTotalMilliliters / waterGoalMilliliters, 0), 1)
    }

    private func waterQuickButton(title: String, amount: Double) -> some View {
        Button {
            addWater(amount)
        } label: {
            HStack(spacing: RafeSpacing.xs) {
                Image(systemName: "plus")
                    .font(.caption2.weight(.bold))
                Text("\(title) · \(Int(amount)) ml")
                    .font(.rafeFootnote.weight(.semibold))
            }
            .foregroundStyle(HomeTheme.ink)
            .padding(.horizontal, RafeSpacing.m)
            .padding(.vertical, RafeSpacing.s)
            .background(HomeTheme.chip)
            .clipShape(Capsule())
        }
        .accessibilityLabel(Text("Add \(Int(amount)) milliliters of water"))
    }

    private func liters(_ milliliters: Double) -> String {
        (milliliters / 1000).formatted(.number.precision(.fractionLength(1)))
    }

    // MARK: - Actions

    private func delete(_ meal: Meal) {
        try? MealRepository(modelContext: modelContext).delete(meal)
    }

    private func addWater(_ milliliters: Double) {
        try? WaterRepository(modelContext: modelContext).add(milliliters)
    }

    private func undoLastWater() {
        try? WaterRepository(modelContext: modelContext).deleteLatest()
    }

    // MARK: - Target computation

    /// Computes today's target through the versioned calculator and
    /// persists it. A changed profile (new onboarding run) recalculates
    /// today's record; past days keep the version that produced them.
    private func refreshTarget(for profile: WomanProfile?) {
        guard let profile else { return }
        let calculated = VersionedNutritionCalculator()
            .calculateTarget(for: profile.makeSnapshot(), date: .now)
        do {
            try DailyTargetRepository(modelContext: modelContext).save(calculated)
        } catch {
            // The estimate still displays even if persistence failed.
        }
        todaysTarget = calculated
    }

    /// Past days read the stored target for that day; if none was ever
    /// recorded, today's estimate is shown as the graceful fallback.
    private func loadTargetForSelectedDay() {
        guard !isToday else {
            pastTarget = nil
            return
        }
        pastTarget = (try? DailyTargetRepository(modelContext: modelContext)
            .target(on: selectedDate)) ?? nil
    }
}

// MARK: - Header

/// Greeting on the leading edge, profile picture on the trailing edge.
struct HomeHeader: View {
    let name: String?
    let action: () -> Void

    private var initial: String? {
        name.flatMap { $0.first.map(String.init)?.uppercased() }
    }

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Hello")
                    .font(.subheadline)
                    .foregroundStyle(HomeTheme.muted)
                if let name {
                    Text(name)
                        .font(.homeSerif(.largeTitle, .bold))
                        .foregroundStyle(HomeTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }

            Spacer()

            Button(action: action) {
                ZStack {
                    Circle()
                        .fill(HomeTheme.blush)
                    if let initial {
                        Text(initial)
                            .font(.homeSerif(.title2, .semibold))
                            .foregroundStyle(HomeTheme.accentDeep)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(HomeTheme.accentDeep)
                    }
                }
                .frame(width: 52, height: 52)
                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                .shadow(color: Color.black.opacity(0.08), radius: 8, y: 3)
            }
            .accessibilityLabel(Text("Profile"))
        }
        .frame(minHeight: 44)
    }
}

// MARK: - Life-stage pill

/// Capsule showing "<life stage> · <goal>"; tappable because stage and
/// cycle context are managed in the existing profile flow.
struct LifeStagePill: View {
    let model: HomeStagePillModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: model.iconName)
                    .font(.subheadline.weight(.semibold))
                Text(model.text)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(HomeTheme.accentDeep)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(HomeTheme.blush, in: Capsule())
        }
        .accessibilityLabel(Text("Life stage and goal"))
        .accessibilityValue(Text(model.text))
    }
}

// MARK: - Day switcher

/// Today / Yesterday / 2 days ago, with a light haptic and an accent
/// capsule under the selected day.
struct DaySwitcher: View {
    @Binding var selection: Int

    private let options: [(offset: Int, title: String)] = [
        (0, "Today"),
        (1, "Yesterday"),
        (2, "2 days ago")
    ]

    var body: some View {
        HStack(spacing: 26) {
            ForEach(options, id: \.offset) { option in
                dayButton(option)
            }
            Spacer()
        }
        .sensoryFeedback(.impact(weight: .light), trigger: selection)
    }

    private func dayButton(_ option: (offset: Int, title: String)) -> some View {
        let isSelected = selection == option.offset
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selection = option.offset
            }
        } label: {
            VStack(spacing: 5) {
                Text(option.title)
                    .font(isSelected ? .body.weight(.bold) : .body.weight(.medium))
                    .foregroundStyle(isSelected ? HomeTheme.ink : HomeTheme.muted)
                Capsule()
                    .fill(isSelected ? HomeTheme.accent : Color.clear)
                    .frame(width: 22, height: 3)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

// MARK: - Summary card

/// The main card: target row, ring with logged calories, remaining chip
/// and the three macro columns. Reads as one combined element for
/// VoiceOver.
struct DailySummaryCard: View {
    let totals: HomeDayTotals
    let target: DailyTarget?
    let onInfo: () -> Void
    var isInfoEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var percent: Int {
        HomePresenter.percentLogged(totals, target: target)
    }

    private var remaining: Double {
        HomePresenter.remainingCalories(totals, target: target)
    }

    private var isOverTarget: Bool {
        remaining < 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HomeTheme.accent)
                    Text("Daily target · \(Int((target?.estimatedCalories ?? 0).rounded()).formatted()) kcal")
                        .font(.subheadline)
                        .foregroundStyle(HomeTheme.muted)
                }
                .monospacedDigit()

                Spacer()

                Button(action: onInfo) {
                    Image(systemName: "info.circle")
                        .font(.body)
                        .foregroundStyle(HomeTheme.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(!isInfoEnabled)
                .accessibilityLabel(Text("How was this calculated?"))
            }

            HStack(spacing: 20) {
                HomeRing(fraction: ringFraction, percent: percent, reduceMotion: reduceMotion)
                    .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: 8) {
                    Text(Int(totals.calories.rounded()), format: .number)
                        .font(.homeSerif(.largeTitle, .bold))
                        .foregroundStyle(HomeTheme.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9), value: Int(totals.calories.rounded()))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)

                    Text("of \(Int((target?.estimatedCalories ?? 0).rounded()).formatted()) kcal logged")
                        .font(.footnote)
                        .foregroundStyle(HomeTheme.muted)
                        .monospacedDigit()

                    remainingChip
                }
            }

            Divider()
                .overlay(HomeTheme.barTrack)

            HStack(spacing: 14) {
                if let target {
                    ForEach(Array(HomePresenter.macroReadouts(totals, target: target).enumerated()), id: \.element.id) { index, macro in
                        MacroColumn(
                            title: macro.title,
                            iconName: macro.iconName,
                            tint: macroTint(for: macro.id),
                            consumedGrams: macro.consumedGrams,
                            targetGrams: macro.targetGrams,
                            reduceMotion: reduceMotion
                        )
                        if index < 2 {
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HomeTheme.card, in: RoundedRectangle(cornerRadius: HomeTheme.summaryCardCornerRadius))
        .shadow(color: Color.black.opacity(0.06), radius: 14, y: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilitySummary))
    }

    private var ringFraction: Double {
        guard let target, target.estimatedCalories > 0 else { return 0 }
        return min(max(totals.calories / target.estimatedCalories, 0), 1)
    }

    @ViewBuilder
    private var remainingChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "target")
                .font(.caption.weight(.bold))
            Text(remainingText)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(HomeTheme.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(HomeTheme.chip, in: Capsule())
        .contentTransition(.numericText())
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9), value: Int(remaining.rounded()))
    }

    /// Calm wording in both directions — never alarming for someone
    /// pregnant or breastfeeding.
    private var remainingText: String {
        let value = Int(abs(remaining).rounded()).formatted()
        return isOverTarget ? "\(value) kcal over" : "\(value) kcal left"
    }

    private var accessibilitySummary: String {
        guard let target else {
            return "Daily summary is loading."
        }
        let targetCalories = Int(target.estimatedCalories.rounded())
        let remainingWord = isOverTarget ? "over" : "remaining"
        var text = "\(percent) percent of daily target logged. "
        text += "\(Int(totals.calories.rounded()).formatted()) of \(targetCalories.formatted()) calories. "
        text += "\(Int(abs(remaining).rounded()).formatted()) \(remainingWord). "
        for macro in HomePresenter.macroReadouts(totals, target: target) {
            text += "\(macro.title) \(macro.consumedGrams) of \(macro.targetGrams) grams. "
        }
        return text
    }

    private func macroTint(for id: String) -> Color {
        switch id {
        case "protein": return HomeTheme.protein
        case "carbs": return HomeTheme.carbs
        default: return HomeTheme.fat
        }
    }
}

// MARK: - Ring

/// 112pt ring, 10pt stroke, round caps, starting at 12 o'clock, capped
/// at full. The center shows the true percentage even when over target.
private struct HomeRing: View {
    let fraction: Double
    let percent: Int
    let reduceMotion: Bool

    @State private var animatedFraction: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(HomeTheme.ringTrack, lineWidth: 10)
            Circle()
                .trim(from: 0, to: animatedFraction)
                .stroke(
                    HomeTheme.accent,
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text("\(percent)%")
                    .font(.homeSerif(.title2, .bold))
                    .foregroundStyle(HomeTheme.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("logged")
                    .font(.caption2)
                    .foregroundStyle(HomeTheme.muted)
            }
        }
        .onAppear {
            animateToCurrent()
        }
        .onChange(of: fraction) {
            animateToCurrent()
        }
        .animation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.85), value: animatedFraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Progress"))
        .accessibilityValue(Text("\(percent) percent"))
    }

    private func animateToCurrent() {
        let target = min(max(fraction, 0), 1)
        if reduceMotion {
            animatedFraction = target
        } else {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) {
                animatedFraction = target
            }
        }
    }
}

// MARK: - Macro column

/// Icon + label, consumed/target grams and a 6pt progress bar in the
/// macro color. Bars cap at full when over target.
struct MacroColumn: View {
    let title: String
    let iconName: String
    let tint: Color
    let consumedGrams: Int
    let targetGrams: Int
    let reduceMotion: Bool

    private var fraction: Double {
        guard targetGrams > 0 else { return 0 }
        return min(Double(consumedGrams) / Double(targetGrams), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.15), in: Circle())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(HomeTheme.muted)
                    .lineLimit(1)
            }

            Text("\(consumedGrams.formatted()) / \(targetGrams.formatted()) g")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeTheme.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(HomeTheme.barTrack)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(6, geometry.size.width * fraction))
                }
            }
            .frame(height: 6)
            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85), value: fraction)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title) \(consumedGrams) of \(targetGrams) grams"))
    }
}

// MARK: - Meal row

/// One card per meal type. The slot matching the current time of day
/// (Today only) is bold with an accent border; empty slots stay
/// translucent with a quiet invite to log.
struct MealRow: View {
    let row: HomeMealRowModel
    let onOpen: () -> Void
    let onEdit: (Meal) -> Void
    let onDelete: (Meal) -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: row.iconName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(row.isCurrentMeal ? HomeTheme.accentDeep : HomeTheme.muted)
                    .frame(width: 44, height: 44)
                    .background(row.isCurrentMeal ? HomeTheme.blush : HomeTheme.chip, in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(row.title)
                            .font(.homeSerif(.title3, row.isCurrentMeal ? .bold : .medium))
                            .foregroundStyle(HomeTheme.ink)
                        if row.isCurrentMeal && row.isEmpty {
                            Image(systemName: "sparkles")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(HomeTheme.accentDeep)
                        }
                    }
                    Text(row.summary)
                        .font(.footnote)
                        .foregroundStyle(row.isEmpty && row.isCurrentMeal ? HomeTheme.accentDeep : HomeTheme.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(row.kcal.formatted())
                        .font(.homeSerif(.title3, .semibold))
                        .foregroundStyle(row.isEmpty ? HomeTheme.muted : HomeTheme.ink)
                        .monospacedDigit()
                    Text("kcal")
                        .font(.caption2)
                        .foregroundStyle(HomeTheme.muted)
                }

                if !row.meals.isEmpty {
                    mealMenu
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                row.isEmpty && !row.isCurrentMeal
                    ? HomeTheme.card.opacity(0.65)
                    : HomeTheme.card,
                in: RoundedRectangle(cornerRadius: HomeTheme.mealRowCornerRadius)
            )
            .overlay {
                if row.isCurrentMeal {
                    RoundedRectangle(cornerRadius: HomeTheme.mealRowCornerRadius)
                        .stroke(HomeTheme.accent, lineWidth: 1.5)
                }
            }
            .shadow(color: Color.black.opacity(row.isEmpty && !row.isCurrentMeal ? 0.02 : 0.05), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(row.isEmpty ? "Adds a meal" : "Opens this meal for editing"))
    }

    /// Per-meal edit and delete, kept reachable when a slot holds
    /// several meals.
    private var mealMenu: some View {
        Menu {
            ForEach(row.meals) { meal in
                Button {
                    onEdit(meal)
                } label: {
                    Label("Edit \(meal.title)", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    onDelete(meal)
                } label: {
                    Label("Delete \(meal.title)", systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body)
                .foregroundStyle(HomeTheme.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Meal options"))
    }

    private var accessibilityLabel: String {
        if row.isEmpty {
            return "\(row.title), nothing logged yet"
        }
        return "\(row.title), \(row.summary), \(row.kcal.formatted()) calories"
    }
}

// MARK: - Explanation sheet

/// Shows the transparent calculation explanation stored with the target.
private struct TargetExplanationSheet: View {
    let explanation: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "How your target is calculated",
                subtitle: "An educational estimate, not medical advice.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.m) {
                    Text(explanation)
                        .font(.rafeBody)
                        .foregroundStyle(RafeColor.textPrimary)
                        .lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    RafeInfoNote(
                        iconName: "leaf",
                        text: "Rafe never replaces medical advice. A clinician-provided target, if you added one, always takes precedence over this estimate."
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }
}

// MARK: - Previews

#Preview("Home dashboard") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {})
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
}

#Preview("Empty day") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {})
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
}

#Preview("Dynamic Type XXL") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {})
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Right to left") {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {})
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
        .environment(\.layoutDirection, .rightToLeft)
}

#Preview("Header") {
    HomeHeader(name: "Rana", action: {})
        .padding(HomeTheme.screenPadding)
        .background(HomeTheme.background)
}

#Preview("Stage pill, unknown cycle day") {
    LifeStagePill(
        model: HomeStagePillModel(
            text: "Cycle · Maintain health",
            iconName: "moon",
            isCycleDayUnknown: true
        ),
        action: {}
    )
    .padding(HomeTheme.screenPadding)
    .background(HomeTheme.background)
}

#Preview("Summary card, partially logged") {
    DailySummaryCard(
        totals: HomeDayTotals(calories: 672, proteinGrams: 50, carbohydrateGrams: 75, fatGrams: 19),
        target: DailyTarget(
            date: .now,
            estimatedCalories: 2224,
            minimumCalories: nil,
            proteinTargetGrams: 167,
            carbohydrateTargetGrams: 222,
            fatTargetGrams: 74,
            activeLifeStage: .cycle,
            explanation: "",
            isEducationalEstimate: true,
            calculationVersion: "1"
        ),
        onInfo: {}
    )
    .padding(HomeTheme.screenPadding)
    .background(HomeTheme.background)
}

#Preview("Summary card, over target") {
    DailySummaryCard(
        totals: HomeDayTotals(calories: 2540, proteinGrams: 180, carbohydrateGrams: 240, fatGrams: 90),
        target: DailyTarget(
            date: .now,
            estimatedCalories: 2224,
            minimumCalories: nil,
            proteinTargetGrams: 167,
            carbohydrateTargetGrams: 222,
            fatTargetGrams: 74,
            activeLifeStage: .cycle,
            explanation: "",
            isEducationalEstimate: true,
            calculationVersion: "1"
        ),
        onInfo: {}
    )
    .padding(HomeTheme.screenPadding)
    .background(HomeTheme.background)
}

#Preview("Summary card, empty day") {
    DailySummaryCard(
        totals: HomeDayTotals(),
        target: nil,
        onInfo: {}
    )
    .padding(HomeTheme.screenPadding)
    .background(HomeTheme.background)
}

#Preview("Meal rows") {
    VStack(spacing: 10) {
        MealRow(
            row: HomeMealRowModel(
                id: "breakfast",
                type: .breakfast,
                title: "Breakfast",
                iconName: "sunrise",
                kcal: 672,
                isEmpty: false,
                isCurrentMeal: false,
                summary: "Eggs, labneh, za'atar pita and a very long tea description to ellipsize",
                meals: []
            ),
            onOpen: {},
            onEdit: { _ in },
            onDelete: { _ in }
        )
        MealRow(
            row: HomeMealRowModel(
                id: "lunch",
                type: .lunch,
                title: "Lunch",
                iconName: "sun.max",
                kcal: 0,
                isEmpty: true,
                isCurrentMeal: true,
                summary: "Describe your lunch with the + button",
                meals: []
            ),
            onOpen: {},
            onEdit: { _ in },
            onDelete: { _ in }
        )
        MealRow(
            row: HomeMealRowModel(
                id: "dinner",
                type: .dinner,
                title: "Dinner",
                iconName: "moon.stars",
                kcal: 0,
                isEmpty: true,
                isCurrentMeal: false,
                summary: "Nothing logged yet",
                meals: []
            ),
            onOpen: {},
            onEdit: { _ in },
            onDelete: { _ in }
        )
    }
    .padding(HomeTheme.screenPadding)
    .background(HomeTheme.background)
}
