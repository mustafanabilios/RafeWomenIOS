import SwiftUI
import SwiftData

struct SixtyDaysView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var onboardingData: RafeOnboardingData

    @State private var viewModel: SixtyDaysViewModel
    @State private var editingMeal: Meal?
    @State private var portionMeal: Meal?
    private let isPreview: Bool

    init(previewSnapshot: SixtyDaysSnapshot? = nil) {
        _viewModel = State(initialValue: SixtyDaysViewModel(initialSnapshot: previewSnapshot))
        isPreview = previewSnapshot != nil
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Theme.background.ignoresSafeArea()
                RadialGradient(
                    stops: [
                        .init(color: Theme.petal.opacity(0.18), location: 0),
                        .init(color: Theme.accent.opacity(0.08), location: 0.48),
                        .init(color: .clear, location: 1)
                    ],
                    center: UnitPoint(x: 0.5, y: 0),
                    startRadius: 0,
                    endRadius: max(geometry.size.height * 0.36, 1)
                )
                .frame(height: geometry.size.height * 0.36)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityHidden(true)

                ScrollView(showsIndicators: false) {
                    pageContent
                        .padding(.horizontal, 24)
                        .padding(.top, 52)
                        .padding(.bottom, 56)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard !isPreview else { return }
            await reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in
            guard !isPreview else { return }
            Task { await reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lifeStageDataDidChange)) { _ in
            guard !isPreview else { return }
            Task { await reload() }
        }
        .sheet(item: $editingMeal) { meal in
            MealQuickEditSheet(meal: meal) {
                try? MealRepository(modelContext: modelContext).update(meal)
            }
        }
        .sheet(item: $portionMeal) { meal in
            PortionAdjustSheet(meal: meal)
        }
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            backButton
                .padding(.bottom, 20)

            titleBlock
                .padding(.bottom, 22)

            statistics
                .padding(.bottom, 20)

            RafeSegmentedControl(selection: $viewModel.mode)
                .frame(maxWidth: .infinity)
                .padding(.bottom, viewModel.snapshot.currentStage == .cycle ? 9 : 14)

            if viewModel.snapshot.currentStage == .cycle {
                cycleChip
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 12)
            }

            chartCard
                .padding(.bottom, 14)

            if !viewModel.isLoading, viewModel.loadError == nil {
                DayDetailCard(
                    day: viewModel.selectedDay,
                    snapshot: viewModel.snapshot,
                    cycleEnabled: viewModel.snapshot.currentStage == .cycle,
                    onEditMeal: editMeal,
                    onAdjustPortion: adjustPortion
                )
                .id(viewModel.selectedDay.id)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: -40)),
                            removal: .opacity
                        )
                )
                .animation(
                    reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.55),
                    value: viewModel.selectedIndex
                )
            }
        }
    }

    private var backButton: some View {
        Button(action: { dismiss() }) {
            Image(systemName: "chevron.left")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 40, height: 40)
                .background(Theme.surface.opacity(reduceTransparency ? 1 : 0.82), in: Circle())
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to garden")
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Sixty days")
                .font(.custom("Fraunces-9ptBlack", size: 36, relativeTo: .largeTitle).weight(.bold))
                .tracking(-0.7)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("A quiet look back at everything you tended.")
                .font(.custom("DMSans-9ptRegular", size: 14, relativeTo: .subheadline).weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statistics: some View {
        HStack(spacing: 0) {
            statistic(value: viewModel.snapshot.statistics.tendedDays, title: "days tended")
            statisticDivider
            statistic(value: viewModel.snapshot.statistics.longestStreak, title: "longest streak")
            statisticDivider
            statistic(value: viewModel.snapshot.statistics.averageCalories, title: "avg kcal", grouped: true)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 52)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sixty-day summary")
    }

    private func statistic(value: Int, title: String, grouped: Bool = false) -> some View {
        VStack(spacing: 4) {
            Text(value.formatted(.number.locale(Locale.current)))
                .font(.rafeSerif(20, .semibold))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText(value: Double(value)))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(title)
                .font(.rafeSans(9.5, .medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value.formatted(.number.locale(Locale.current)))\(grouped ? " kilocalories" : "")")
    }

    private var statisticDivider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: 1, height: 30)
            .padding(.horizontal, 7)
            .accessibilityHidden(true)
    }

    private var cycleChip: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.2.circlepath")
                .font(.system(size: 9, weight: .semibold))
            Text("Cycle")
                .font(.rafeSans(9, .semibold))
        }
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Theme.surfaceInset.opacity(0.85), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        .accessibilityLabel("Cycle tracking on")
    }

    private var chartCard: some View {
        Group {
            if let error = viewModel.loadError {
                VStack(spacing: 10) {
                    Text(error)
                        .font(.rafeSans(12, .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Try again") {
                        Task { await reload() }
                    }
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(Theme.accent)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.isLoading {
                GardenGridView(
                    days: viewModel.snapshot.days.map { DaySummary(date: $0.date) },
                    selectedIndex: viewModel.selectedIndex,
                    cycleEnabled: false,
                    isLoading: true,
                    reduceMotion: reduceMotion,
                    onSelect: { viewModel.select(index: $0) }
                )
            } else if viewModel.mode == .garden {
                GardenGridView(
                    days: viewModel.snapshot.days,
                    selectedIndex: viewModel.selectedIndex,
                    cycleEnabled: viewModel.snapshot.currentStage == .cycle,
                    isLoading: false,
                    reduceMotion: reduceMotion,
                    onSelect: selectDay
                )
                .transition(.opacity)
            } else {
                RhythmChartView(
                    days: viewModel.snapshot.days,
                    selectedIndex: viewModel.selectedIndex,
                    goalKcal: viewModel.snapshot.goalKcal,
                    averageKcal: viewModel.snapshot.statistics.averageCalories,
                    cycleEnabled: viewModel.snapshot.currentStage == .cycle,
                    isLoading: false,
                    onSelect: selectDay
                )
                .transition(.opacity)
            }
        }
        .frame(height: 392)
        .frame(maxWidth: .infinity)
        .background(Theme.surface.opacity(reduceTransparency ? 1 : 0.82))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .animation(.easeInOut(duration: 0.3), value: viewModel.mode)
        .animation(.easeInOut(duration: 0.3), value: viewModel.isLoading)
        .accessibilityIdentifier("sixtyDaysChartCard")
    }

    private func selectDay(_ index: Int) {
        guard index != viewModel.selectedIndex else { return }
        if reduceMotion {
            viewModel.select(index: index)
        } else {
            withAnimation(.easeOut(duration: 0.55)) {
                viewModel.select(index: index)
            }
        }
    }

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

    @MainActor
    private func reload() async {
        let provider = SwiftDataSixtyDaysProvider(modelContext: modelContext, onboardingData: onboardingData)
        await viewModel.load(using: provider)
    }
}

private enum SixtyDaysPreviewFactory {
    static func snapshot(
        stage: LifeStage = .normal,
        selectedMeals: [SixtyDaysMealEntry] = [],
        hasEverLoggedMeal: Bool = true
    ) -> SixtyDaysSnapshot {
        let window = SixtyDaysWindow.make()
        var days = window.days.map { DaySummary(date: $0) }
        if !selectedMeals.isEmpty {
            days[days.count - 1] = DaySummary(
                date: days[days.count - 1].date,
                meals: selectedMeals,
                waterMilliliters: 1_450,
                lifeStage: DayLifeStageInfo(
                    stage: stage,
                    cycleDay: stage == .cycle ? 8 : nil,
                    phase: stage == .cycle ? .follicular : nil,
                    pregnancyWeek: stage == .pregnant ? 22 : nil
                )
            )
        }
        for index in [0, 1, 2, 6, 9, 14, 18, 20, 21, 26, 31, 37, 42, 48, 53, 58] where days.indices.contains(index) {
            let date = days[index].date
            let meal = SixtyDaysMealEntry(
                id: UUID(),
                createdAt: Calendar.current.date(bySettingHour: 12, minute: 15, second: 0, of: date) ?? date,
                title: "A colorful grain bowl",
                calories: 460,
                slot: .lunch,
                macros: MealMacroValues(protein: 22, carbs: 58, fat: 14)
            )
            days[index] = DaySummary(date: date, meals: [meal])
        }
        let statistics = SixtyDaysStatistics.calculate(days)
        return SixtyDaysSnapshot(
            days: days,
            currentStage: stage,
            goalKcal: 2_000,
            goalProtein: 90,
            goalCarbs: 240,
            goalFat: 70,
            statistics: statistics,
            hasEverLoggedMeal: hasEverLoggedMeal
        )
    }

    static var empty: SixtyDaysSnapshot {
        let days = SixtyDaysWindow.make().days.map { DaySummary(date: $0) }
        return SixtyDaysSnapshot(
            days: days,
            currentStage: .normal,
            goalKcal: 2_000,
            goalProtein: 90,
            goalCarbs: 240,
            goalFat: 70,
            statistics: SixtyDaysStatistics.calculate(days),
            hasEverLoggedMeal: false
        )
    }

    static var sixMeals: SixtyDaysSnapshot {
        let now = Date.now
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        let titles = ["Warm oats with berries", "Avocado toast", "Lentil and herb bowl", "Pear and yogurt", "Roasted salmon plate", "Dark chocolate squares"]
        let calories = [320, 280, 540, 160, 620, 140]
        let slots: [MealSlot] = [.breakfast, .breakfast, .lunch, .snack, .dinner, .snack]
        let entries: [SixtyDaysMealEntry] = (0..<6).map { index in
            let createdAt = calendar.date(byAdding: .hour, value: index * 2, to: start) ?? now
            let macros: MealMacroValues? = index == 3
                ? nil
                : MealMacroValues(
                    protein: 20 + Double(index),
                    carbs: 34 + Double(index * 2),
                    fat: 11 + Double(index)
                )
            return SixtyDaysMealEntry(
                id: UUID(),
                createdAt: createdAt,
                title: titles[index],
                calories: calories[index],
                slot: slots[index],
                macros: macros
            )
        }
        return snapshot(selectedMeals: entries)
    }

    static var resting: SixtyDaysSnapshot {
        var snapshot = snapshot()
        let today = snapshot.days.count - 1
        snapshot.days[today] = DaySummary(date: snapshot.days[today].date)
        snapshot.statistics = SixtyDaysStatistics.calculate(snapshot.days)
        return snapshot
    }
}

#Preview("Sixty days · Light") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.snapshot(selectedMeals: [
        SixtyDaysMealEntry(id: UUID(), createdAt: .now, title: "Oat bowl with pear", calories: 420, slot: .breakfast,
                  macros: MealMacroValues(protein: 18, carbs: 56, fat: 12))
    ]))
    .environmentObject(RafeOnboardingData())
    .preferredColorScheme(.light)
}

#Preview("Sixty days · Dark") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.snapshot(selectedMeals: [
        SixtyDaysMealEntry(id: UUID(), createdAt: .now, title: "Oat bowl with pear", calories: 420, slot: .breakfast,
                  macros: MealMacroValues(protein: 18, carbs: 56, fat: 12))
    ]))
    .environmentObject(RafeOnboardingData())
    .preferredColorScheme(.dark)
}

#Preview("Sixty days · Empty") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.empty)
        .environmentObject(RafeOnboardingData())
}

#Preview("Sixty days · Pregnancy") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.snapshot(
        stage: .pregnant,
        selectedMeals: [SixtyDaysMealEntry(id: UUID(), createdAt: .now, title: "Lentil and herb bowl", calories: 510, slot: .lunch,
                                  macros: MealMacroValues(protein: 24, carbs: 62, fat: 16))]
    ))
    .environmentObject(RafeOnboardingData())
}

#Preview("Sixty days · Six meals") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.sixMeals)
        .environmentObject(RafeOnboardingData())
}

#Preview("Sixty days · Resting day") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.resting)
        .environmentObject(RafeOnboardingData())
}

#Preview("Sixty days · AX3") {
    SixtyDaysView(previewSnapshot: SixtyDaysPreviewFactory.snapshot())
        .environmentObject(RafeOnboardingData())
        .environment(\.dynamicTypeSize, .xxxLarge)
}
