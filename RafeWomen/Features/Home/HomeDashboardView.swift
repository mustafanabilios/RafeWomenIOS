//
//  HomeDashboardView.swift
//  RafeWomen
//
//  The real Home dashboard. The daily target is computed through the
//  versioned nutrition calculator and persisted for today; meals come
//  from the repository. All numbers are framed as educational estimates.
//

import SwiftUI
import SwiftData

struct HomeDashboardView: View {

    var onOpenProfile: () -> Void
    var onAddMeal: () -> Void

    @Environment(\.modelContext) private var modelContext

    @Query private var profiles: [WomanProfile]
    @Query(sort: [SortDescriptor(\Meal.createdAt, order: .reverse)])
    private var allMeals: [Meal]

    @Query(sort: [SortDescriptor(\WaterLog.loggedAt, order: .reverse)])
    private var allWaterLogs: [WaterLog]

    @State private var target: DailyTarget?
    @State private var isExplanationPresented = false
    @State private var editingMeal: Meal?
    @State private var mealPendingDeletion: Meal?

    private var profile: WomanProfile? {
        profiles.max { $0.updatedAt < $1.updatedAt }
    }

    private var todaysMeals: [Meal] {
        allMeals.filter { Calendar.current.isDate($0.createdAt, inSameDayAs: .now) }
    }

    private var consumed: (calories: Double, protein: Double, carbohydrate: Double, fat: Double) {
        todaysMeals.reduce((0, 0, 0, 0)) { totals, meal in
            (
                totals.calories + meal.calories,
                totals.protein + meal.proteinGrams,
                totals.carbohydrate + meal.carbohydrateGrams,
                totals.fat + meal.fatGrams
            )
        }
    }

    private var progressFraction: Double {
        guard let target, target.estimatedCalories > 0 else { return 0 }
        return consumed.calories / target.estimatedCalories
    }

    private var remainingCalories: Double {
        (target?.estimatedCalories ?? 0) - consumed.calories
    }

    private var groupedMeals: [(type: MealType, meals: [Meal])] {
        MealType.allCases.compactMap { type in
            let meals = todaysMeals
                .filter { $0.mealType == type }
                .sorted { $0.createdAt > $1.createdAt }
            return meals.isEmpty ? nil : (type, meals)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: RafeSpacing.l) {
                header
                ringCard
                macroCards
                stageContextCard
                hydrationCard
                mealsSection
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.top, RafeSpacing.m)
            .padding(.bottom, 130)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
        .sheet(isPresented: $isExplanationPresented) {
            TargetExplanationSheet(explanation: target?.explanation ?? "")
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
            Text("This removes the meal from today's log.")
        }
        .task(id: profile?.updatedAt) {
            refreshTarget(for: profile)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Rafe")
                    .font(.rafeWordmark)
                    .foregroundStyle(RafeColor.textPrimary)
                Text(Date.now, format: .dateTime.weekday(.wide).month().day())
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)
            }
            Spacer()
            Button(action: onOpenProfile) {
                Image(systemName: "person")
                    .font(.body.weight(.medium))
                    .foregroundStyle(RafeColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(RafeColor.surface)
                    .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
                    .clipShape(Circle())
            }
            .accessibilityLabel(Text("Profile"))
        }
    }

    // MARK: - Ring

    private var ringCard: some View {
        VStack(spacing: RafeSpacing.m) {
            if let target {
                RafeProgressIndicator(fraction: progressFraction, lineWidth: 14) {
                    VStack(spacing: 2) {
                        Text(Int(consumed.calories.rounded()), format: .number)
                            .font(.system(size: 40, weight: .semibold, design: .serif))
                            .foregroundStyle(consumed.calories > target.estimatedCalories ? RafeColor.coral : RafeColor.textPrimary)
                            .monospacedDigit()
                        Text("of \(Int(target.estimatedCalories.rounded()).formatted()) kcal")
                            .font(.rafeFootnote)
                            .foregroundStyle(RafeColor.textSecondary)
                    }
                }
                .frame(width: 210, height: 210)

                Text(remainingLabel)
                    .font(.rafeSubheadline)
                    .foregroundStyle(RafeColor.textSecondary)
            } else {
                ProgressView()
                    .tint(RafeColor.coral)
                    .frame(width: 210, height: 210)
            }

            Button {
                isExplanationPresented = true
            } label: {
                HStack(spacing: RafeSpacing.xs) {
                    Image(systemName: "question.circle")
                        .font(.subheadline.weight(.semibold))
                    Text("How was this calculated?")
                        .font(.rafeFootnote.weight(.medium))
                }
                .foregroundStyle(RafeColor.sage)
            }
            .disabled(target == nil)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RafeSpacing.xl)
        .rafeCard()
    }

    private var remainingLabel: String {
        if remainingCalories >= 0 {
            return "\(Int(remainingCalories.rounded()).formatted()) kcal left today"
        }
        return "\(Int((-remainingCalories).rounded()).formatted()) kcal over — gently, no judgment"
    }

    // MARK: - Macros

    private var macroCards: some View {
        HStack(spacing: RafeSpacing.s) {
            if let target {
                RafeMetricCard(
                    title: "Protein",
                    value: "\(Int(consumed.protein.rounded())) / \(Int(target.proteinTargetGrams.rounded())) g",
                    iconName: "fork.knife"
                )
                RafeMetricCard(
                    title: "Carbs",
                    value: "\(Int(consumed.carbohydrate.rounded())) / \(Int(target.carbohydrateTargetGrams.rounded())) g",
                    iconName: "leaf"
                )
                RafeMetricCard(
                    title: "Fat",
                    value: "\(Int(consumed.fat.rounded())) / \(Int(target.fatTargetGrams.rounded())) g",
                    iconName: "drop"
                )
            }
        }
    }

    // MARK: - Stage context

    private var stageContextCard: some View {
        Group {
            if let profile {
                let context = stageContext(for: profile)
                RafeStageCard(
                    title: context.title,
                    subtitle: context.message,
                    iconName: profile.activeLifeStage.iconName,
                    accent: profile.activeLifeStage.accentColor,
                    accentSoft: profile.activeLifeStage.accentSoftColor
                )
            }
        }
    }

    /// Stage-aware contextual messaging. Cycle phasing is a coarse
    /// educational approximation; pregnancy and breastfeeding copy never
    /// frames the target as a weight-loss prescription.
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
        let days = Calendar.current.dateComponents([.day], from: start, to: .now).day ?? 0
        return ((days % length) + length) % length + 1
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
                        .foregroundStyle(RafeColor.sage)
                        .frame(width: 34, height: 34)
                        .background(RafeColor.sageSoft)
                        .clipShape(Circle())

                    Text("Water")
                        .font(.rafeCardTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                }

                Spacer()

                Text("\(liters(waterTotalMilliliters)) of \(liters(waterGoalMilliliters)) L")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(RafeColor.textSecondary)
                    .monospacedDigit()
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(RafeColor.border.opacity(0.6))
                    Capsule()
                        .fill(RafeColor.sage)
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
                .foregroundStyle(RafeColor.textSecondary)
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
                            .foregroundStyle(RafeColor.textSecondary)
                    }
                    .accessibilityLabel(Text("Undo last water entry"))
                }
            }
        }
        .rafeCard()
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
            .foregroundStyle(RafeColor.textPrimary)
            .padding(.horizontal, RafeSpacing.m)
            .padding(.vertical, RafeSpacing.s)
            .background(RafeColor.sageSoft)
            .clipShape(Capsule())
        }
        .accessibilityLabel(Text("Add \(Int(amount)) milliliters of water"))
    }

    private func liters(_ milliliters: Double) -> String {
        (milliliters / 1000).formatted(.number.precision(.fractionLength(1)))
    }

    // MARK: - Meals

    private var mealsSection: some View {
        VStack(spacing: RafeSpacing.m) {
            RafeSectionHeader(
                title: "Today's meals",
                subtitle: "Grouped by meal type. Open the menu on a meal to edit or delete it."
            )

            if groupedMeals.isEmpty {
                RafeEmptyState(
                    iconName: "fork.knife",
                    title: "No meals yet",
                    message: "When you log your first meal, it appears here with its calories and macros."
                )
            } else {
                ForEach(groupedMeals, id: \.type) { group in
                    mealGroup(group)
                }
            }
        }
    }

    private func mealGroup(_ group: (type: MealType, meals: [Meal])) -> some View {
        VStack(spacing: RafeSpacing.s) {
            HStack(spacing: RafeSpacing.s) {
                Image(systemName: group.type.iconName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RafeColor.coral)
                    .frame(width: 34, height: 34)
                    .background(RafeColor.coralSoft)
                    .clipShape(Circle())

                Text(group.type.title)
                    .font(.rafeHeadline)
                    .foregroundStyle(RafeColor.textPrimary)

                Spacer()

                Text("\(Int(group.meals.reduce(0) { $0 + $1.calories }.rounded())) kcal")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(RafeColor.textSecondary)
                    .monospacedDigit()
            }

            VStack(spacing: 0) {
                ForEach(group.meals) { meal in
                    mealRow(meal)
                    if meal.id != group.meals.last?.id {
                        Divider()
                            .overlay(RafeColor.border)
                            .padding(.leading, RafeSpacing.m)
                    }
                }
            }
            .background(RafeColor.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(RafeColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func mealRow(_ meal: Meal) -> some View {
        HStack(spacing: RafeSpacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.title)
                    .font(.rafeHeadline)
                    .foregroundStyle(RafeColor.textPrimary)
                Text(mealRowDetail(meal))
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: RafeSpacing.s)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(meal.calories.rounded()))")
                    .font(.rafeHeadline)
                    .foregroundStyle(RafeColor.textPrimary)
                    .monospacedDigit()
                Text("kcal")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
            }

            Menu {
                Button {
                    editingMeal = meal
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    delete(meal)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(RafeColor.textSecondary)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel(Text("Meal options for \(meal.title)"))
        }
        .padding(.horizontal, RafeSpacing.m)
        .padding(.vertical, RafeSpacing.s)
        .contentShape(Rectangle())
    }

    private func mealRowDetail(_ meal: Meal) -> String {
        var parts = [
            meal.createdAt.formatted(date: .omitted, time: .shortened),
            "P \(Int(meal.proteinGrams.rounded())) g",
            "C \(Int(meal.carbohydrateGrams.rounded())) g",
            "F \(Int(meal.fatGrams.rounded())) g"
        ]
        if meal.analysisStatus == .failed {
            parts.append("Analysis failed — edited manually")
        } else if meal.userEditedAfterAnalysis {
            parts.append("Edited after analysis")
        }
        return parts.joined(separator: " · ")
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
        target = calculated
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

#Preview {
    HomeDashboardView(onOpenProfile: {}, onAddMeal: {})
        .modelContainer(try! SampleData.makePreviewContainer())
}
