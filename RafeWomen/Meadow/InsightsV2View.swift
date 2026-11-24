import SwiftUI
import SwiftData
import UserNotifications

private struct InsightMealFingerprint: Equatable {
    let id: UUID
    let createdAt: Date
    let title: String
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double

    init(_ meal: Meal) {
        id = meal.id
        createdAt = meal.createdAt
        title = meal.title
        calories = meal.calories
        protein = meal.proteinGrams
        carbs = meal.carbohydrateGrams
        fat = meal.fatGrams
    }
}

private struct InsightWaterFingerprint: Equatable {
    let id: UUID
    let loggedAt: Date
    let amountMilliliters: Double

    init(_ log: WaterLog) {
        id = log.id
        loggedAt = log.loggedAt
        amountMilliliters = log.amountMilliliters
    }
}

private struct InsightPeriodFingerprint: Equatable {
    let startDate: Date
    let endDate: Date?

    init(_ record: PeriodLogRecord) {
        startDate = record.startDate
        endDate = record.endDate
    }
}

private struct InsightsDaysKey: Equatable {
    let dayStart: Date
    let meals: [InsightMealFingerprint]
    let waterLogs: [InsightWaterFingerprint]
    let targetCalories: Int
    let lifeStage: LifeStage
    let periods: [InsightPeriodFingerprint]
    let cycleSettings: CycleSettingsRecord
}

private final class InsightsDaysCache {
    private var key: InsightsDaysKey?
    private var value: [MeadowDay] = []

    func days(for key: InsightsDaysKey, build: () -> [MeadowDay]) -> [MeadowDay] {
        guard self.key != key else { return value }
        let next = build()
        self.key = key
        value = next
        return next
    }
}

struct InsightsV2View: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @EnvironmentObject private var paywall: PaywallCoordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var gk = Gatekeeper.shared

    @Query private var profiles: [WomanProfile]
    @Query(sort: [SortDescriptor<Meal>(\Meal.createdAt, order: .reverse)])
    private var allMeals: [Meal]
    @Query(sort: [SortDescriptor<WaterLog>(\WaterLog.loggedAt, order: .reverse)])
    private var allWaterLogs: [WaterLog]
    @Query private var periodLogModels: [PeriodLog]
    @Query private var cycleSettingsModels: [CycleSettings]
    @State private var daysCache = InsightsDaysCache()
    @State private var selected: MeadowDay?
    @State private var summaryDay: MeadowDay?
    @State private var noteIndex = 0
    @State private var showDrawer = false
    @State private var showCeremony = false
    @State private var showFirstBloomStory = false
    @State private var showPictureBook = false
    @State private var currentWhisper: MeadowWhisper?
    @State private var donationCandidate: MealDonationCandidate?
    @State private var showPermCard = false
    @State private var kindWordAfterPermission = false
    @State private var showKind = false
    @State private var showHistory = false
    @State private var showSixtyDays = false
    @State private var historyGateWhisper: String?

    private var profile: WomanProfile? {
        profiles.max { $0.updatedAt < $1.updatedAt }
    }

    private var todayMeals: Int {
        let calendar = Calendar.current
        return allMeals.filter { calendar.isDate($0.createdAt, inSameDayAs: .now) }.count
    }

    private var bouquetCount: Int {
        let loggedDays = Set(allMeals.map { Calendar.current.startOfDay(for: $0.createdAt) }).count
        return loggedDays / 7
    }

    private var yesterdayDay: MeadowDay {
        let calendar = Calendar.current
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: .now),
           let day = days.first(where: { calendar.isDate($0.date, inSameDayAs: yesterday) }) {
            return day
        }
        return days.last ?? MeadowEngine.day(
            from: MeadowInputDay(date: .now, kcal: 0, meals: 0, protein: 0, carbs: 0, fat: 0,
                                 water: false, topMeal: nil),
            target: targetCalories,
            cycleDay: ringDay(for: .now)
        )
    }

    private var thisWeekStems: [Bool] {
        let calendar = Calendar(identifier: .iso8601)
        var stems = Array(repeating: false, count: 7)
        guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return stems }
        for day in days where week.contains(day.date) {
            let weekday = calendar.component(.weekday, from: day.date)
            let mondayFirstIndex = (weekday + 5) % 7
            stems[mondayFirstIndex] = !day.isFallow
        }
        return stems
    }

    private var cycleSettings: CycleSettingsRecord {
        let stored = cycleSettingsModels.first
        return CycleSettingsRecord(
            typicalCycleLength: stored?.typicalCycleLength ?? profile?.cycleLengthDays ?? 28,
            typicalPeriodLength: stored?.typicalPeriodLength ?? 5,
            remindersOn: stored?.remindersOn ?? true,
            healthSyncOn: stored?.healthSyncOn ?? false
        )
    }

    private var periodRecords: [PeriodLogRecord] {
        let stored = periodLogModels.map {
            PeriodLogRecord(id: $0.id, startDate: $0.startDate, endDate: $0.endDate)
        }
        if !stored.isEmpty { return stored }
        guard let start = data.cycleStart ?? profile?.lastPeriodStartDate else { return [] }
        return [PeriodLogRecord(id: UUID(), startDate: start, endDate: nil)]
    }

    private var targetCalories: Int {
        guard let profile else { return 0 }
        var snapshot = YouLogic.liveSnapshot(from: data, fallback: profile.makeSnapshot())
        if snapshot.activeLifeStage == .breastfeeding,
           let birthDate = PersistentLifeStageRepository(modelContext: modelContext)
            .nursingSettings().babyBirthDate {
            snapshot.babyAgeWeeks = NursingEngine.snapshot(now: .now, birthDate: birthDate).ageWeeks
        }
        let computed = DailyTargetService.target(for: snapshot, date: .now)
        return Int(computed.estimatedCalories.rounded())
    }

    private var inputDays: [MeadowInputDay] {
        let calendar = Calendar.current
        let mealsByDate = Dictionary(grouping: allMeals) {
            calendar.startOfDay(for: $0.createdAt)
        }
        let waterByDate = Dictionary(grouping: allWaterLogs) {
            calendar.startOfDay(for: $0.loggedAt)
        }

        return (0..<14).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset,
                                           to: calendar.startOfDay(for: .now)) else { return nil }
            let dayMeals = mealsByDate[date] ?? []
            let dayWater = waterByDate[date] ?? []
            return MeadowInputDay(
                date: date,
                kcal: Int(dayMeals.reduce(0) { $0 + $1.calories }.rounded()),
                meals: dayMeals.count,
                protein: dayMeals.reduce(0) { $0 + $1.proteinGrams },
                carbs: dayMeals.reduce(0) { $0 + $1.carbohydrateGrams },
                fat: dayMeals.reduce(0) { $0 + $1.fatGrams },
                water: dayWater.contains { $0.amountMilliliters > 0 },
                topMeal: dayMeals.max(by: { $0.calories < $1.calories })?.title
            )
        }
    }

    private var days: [MeadowDay] {
        let target = targetCalories
        let stage = YouLogic.lifeStage(data.stage, fallback: profile?.activeLifeStage ?? .normal)
        let periods = periodRecords
        let settings = cycleSettings
        let key = InsightsDaysKey(
            dayStart: Calendar.current.startOfDay(for: .now),
            meals: allMeals.map(InsightMealFingerprint.init),
            waterLogs: allWaterLogs.map(InsightWaterFingerprint.init),
            targetCalories: target,
            lifeStage: stage,
            periods: periods.map(InsightPeriodFingerprint.init),
            cycleSettings: settings
        )
        return daysCache.days(for: key) {
            inputDays.map { input in
                MeadowEngine.day(
                    from: input,
                    target: target,
                    cycleDay: ringDay(for: input.date)
                )
            }
        }
    }

    private var target: Int { targetCalories }

    private var whisperCtx: WhisperContext {
        let logged = days.filter { !$0.isFallow }
        let yesterday = days.dropLast().last
        let today = days.last
        return WhisperContext(
            loggedDays: logged.count,
            yesterdayFallow: yesterday?.isFallow ?? false,
            todayOverOrUnder: today.map { abs(Double($0.kcal - target)) > Double(target) * 0.08 } ?? false,
            waterToday: today?.water ?? false)
    }

    private var storyDay: MeadowDay {
        if !yesterdayDay.isFallow { return yesterdayDay }
        return days.first(where: { !$0.isFallow }) ?? yesterdayDay
    }

    private var bloomNotifyContext: BloomNotifyContext {
        let calendar = Calendar.current
        let yesterday = days.dropLast().last
        let todayDate = calendar.startOfDay(for: .now)
        let yesterdayDate = calendar.date(byAdding: .day, value: -1, to: todayDate)
        let shifted: Bool
        if let yesterdayDate,
           let previousPhase = cyclePhaseName(on: yesterdayDate),
           let currentPhase = cyclePhaseName(on: todayDate) {
            shifted = previousPhase != currentPhase
        } else {
            shifted = false
        }
        return BloomNotifyContext(
            weekStems: thisWeekStems.filter { $0 }.count,
            yesterdayFallow: yesterday?.isFallow ?? false,
            phaseShifted: shifted
        )
    }

    private func cyclePhaseName(on date: Date) -> String? {
        guard YouLogic.lifeStage(data.stage, fallback: profile?.activeLifeStage ?? .normal) == .cycle else { return nil }
        let records = periodRecords.filter { $0.startDate <= date }
        guard !records.isEmpty else { return nil }
        switch CycleEngine.snapshot(now: date, logs: records, settings: cycleSettings).phase {
        case .menstrual: return "menstrual"
        case .follicular: return "follicular"
        case .midCycle: return "midCycle"
        case .luteal: return "luteal"
        case nil: return nil
        }
    }

    private var notes: [String] {
        let grounded = MeadowEngine.notes(days: days, target: targetCalories)
        guard let day = days.last else { return grounded }
        return [note(for: day)] + Array(grounded.dropFirst())
    }

    private func note(for day: MeadowDay) -> String {
        switch data.stage {
        case .cycle:
            return "Your rhythm, honored week by week. Day \(day.cycleDay) is one small part of a wider pattern."
        case .pregnant:
            return "We’ll keep it gentle, always. Your garden grows at its own pace."
        case .breast:
            return "You feed them; we make sure you’re fed. Every logged day is care for you, too."
        case .normal, nil:
            return "Small choices, a bigger tomorrow. Your garden grows at your pace."
        }
    }

    var body: some View {
        NavigationStack {
            meadowContent
                .navigationDestination(isPresented: $showSixtyDays) {
                    SixtyDaysView()
                }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var meadowContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { proxy in
                    Color.clear
                        .preference(
                            key: ScrollOffsetKey.self,
                            value: proxy.frame(in: .named("pullspace")).minY - 12
                        )
                        .background(PullScrollBounceDisabler().frame(width: 0, height: 0))
                }
                .frame(height: 1)
                .opacity(0)
                .accessibilityHidden(true)

                HStack(alignment: .center) {
                    Text("Your meadow")
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Button { showPictureBook = true } label: {
                        Image(systemName: "leaf")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 40, height: 40)
                            .background(Theme.surface, in: Circle())
                            .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open the meadow picture book")
                }
                Text("Every logged day grows a flower on your cycle ring.")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 4)

                meadowPanel
                    .padding(.top, 8)
                gardenerNote
                    .padding(.top, 14)
                whisperCard
                    .padding(.top, 14)
                BouquetShelf(weekStems: thisWeekStems)
                    .padding(.top, 14)
                // Share rating moment intentionally skipped: no herbarium share-completion flow exists yet.
                peekButton
                    .padding(.top, 14)
                Spacer(minLength: 20)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, 120)
        }
        .modifier(PullToSearch(showHistory: $showHistory))
        .pullToSearchDepth(progress: showHistory ? 1 : 0, reduceMotion: reduceMotion)
        .background(Theme.background.ignoresSafeArea())
        .accessibilityHidden(summaryDay != nil)
        .sheet(isPresented: $showDrawer) {
            MeadowDrawerView(days: days, target: targetCalories)
                .rafeCenteredContent()
                .presentationDetents([.large])
                .presentationBackground(Theme.surface)
        }
        .overlay {
            ZStack {
                if showFirstBloomStory {
                    FirstBloomStory(
                        day: storyDay,
                        onSeeMeadow: {
                            BloomStory.markSeen()
                            showFirstBloomStory = false
                        },
                        onOpenBook: {
                            BloomStory.markSeen()
                            showFirstBloomStory = false
                            showPictureBook = true
                        }
                    )
                    .zIndex(20)
                } else if showCeremony {
                    BloomCeremony(day: yesterdayDay) {
                        BloomRitual.markShown()
                        showCeremony = false
                        // Both follow-ups are bottom sheets now, and only one
                        // sheet can be up at a time: the bloom permission goes
                        // first, the kind word waits for it to close.
                        let wantsKindWord = RatingMoments.shouldAskBouquet(bouquets: bouquetCount)
                        let canOfferBloomPermission = gk.premium
                        UNUserNotificationCenter.current().getNotificationSettings { settings in
                            let offerPermission = canOfferBloomPermission
                                && !BloomNotifications.hasAsked
                                && settings.authorizationStatus == .notDetermined
                            DispatchQueue.main.async {
                                if offerPermission {
                                    kindWordAfterPermission = wantsKindWord
                                    showPermCard = true
                                } else if wantsKindWord {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { showKind = true }
                                }
                            }
                        }
                    }
                    .zIndex(10)
                }

                if showPictureBook {
                    PictureBook(
                        onClose: { showPictureBook = false },
                        onReplayStory: {
                            showPictureBook = false
                            BloomStory.reset()
                            showFirstBloomStory = true
                        }
                    )
                    .zIndex(30)
                }
            }
        }
        // The bloom permission explainer is a Rafe bottom sheet
        // (DesignSystem/RafeSheet.swift). It must be answered, like before,
        // so swipe-to-dismiss stays off.
        .rafeSheet(isPresented: $showPermCard, allowsSwipeDismiss: false, onDismiss: {
            guard kindWordAfterPermission else { return }
            kindWordAfterPermission = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showKind = true }
        }) {
            BloomPermissionCard {
                showPermCard = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealLogged)) { _ in
            BloomNotifications.rescheduleIfNeeded(context: bloomNotifyContext)
            if let lesson = Whispers.candidate(whisperCtx) { currentWhisper = lesson }
            presentCeremonyIfAllowed()
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeProfileChanged)) { _ in
            noteIndex = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in
            if let candidate = donationCandidate,
               !allMeals.contains(where: { $0.id == candidate.mealID }) {
                DonationService.discard(candidate)
                donationCandidate = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeDonationPreferenceChanged)) { _ in
            if DonationService.isOptedOut {
                withAnimation(MeadowMotion.spring) { donationCandidate = nil }
            } else {
                refreshDonationWhisper()
            }
        }
        .onAppear {
            BloomNotifications.rescheduleIfNeeded(context: bloomNotifyContext)
            if BloomStory.shouldShow() { showFirstBloomStory = true }
            if todayMeals > 0 { presentCeremonyIfAllowed() }
            if let lesson = Whispers.candidate(whisperCtx) { currentWhisper = lesson }
            refreshDonationWhisper()
        }
        .kindWordHost(show: $showKind)
        .overlay(alignment: .top) {
            if showHistory {
                HistoryPanel(show: $showHistory)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(reduceMotion ? .opacity : .move(edge: .top))
                    .zIndex(50)
            }
        }
        .overlay {
            if let summaryDay {
                DaySummaryView(
                    day: summaryDay,
                    meals: meals(for: summaryDay),
                    targetCalories: targetCalories,
                    onBack: closeSummary
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.meadowLinen.ignoresSafeArea())
                .transition(reduceMotion ? .identity : .move(edge: .trailing))
                .zIndex(100)
            }
        }
        .overlay(alignment: .bottom) {
            if let historyGateWhisper {
                Text(historyGateWhisper)
                    .font(.themeSerif(size: 12, weight: .semibold).italic())
                    .foregroundStyle(Theme.meadowLinen)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Theme.meadowInk, in: Capsule())
                    .padding(.bottom, 34)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
    }

    private var meadowPanel: some View {
        VStack(spacing: 0) {
            GardenEntryButton(
                isPro: PatronStore.shared.isPro,
                lastSevenKcal: SwiftDataSixtyDaysProvider.lastSevenKcal(from: allMeals),
                onTap: {
                    switch GardenHistoryRoute.destination(isPro: gk.premium) {
                    case .history:
                        showSixtyDays = true
                    case .paywall:
                        paywall.evaluate(.gardenHistory, isPro: false)
                    }
                }
            )
            Rectangle()
                .fill(Color.rafeHairline)
                .frame(height: 1)
                .padding(.vertical, 12)
                .padding(.horizontal, 2)

            VStack(spacing: 12) {
                meadow
                if selected != nil {
                    Rectangle()
                        .fill(Theme.meadowTrack.opacity(0.4))
                        .frame(height: 1)
                        .padding(.horizontal, 12)
                }
                dayInfoSlot
            }
        }
        .padding(14)
        .background(Theme.meadowOat, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var meadow: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let center = CGPoint(x: width / 2, y: 330 * 0.4)
            let orbitX = min(150, max(0, width / 2 - 18))
            ZStack {
                Circle()
                    .fill(AngularGradient(
                        colors: [Theme.meadowMint, Theme.meadowButter, Theme.meadowBerry,
                                 Theme.meadowLilac, Theme.meadowMint],
                        center: .center
                    ))
                    .frame(width: 150, height: 150)
                    .mask(Circle().stroke(lineWidth: 10))
                    .position(center)

                VStack(spacing: 3) {
                    Image(systemName: "leaf")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.meadowMint)
                    Text("YOUR MEADOW")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(Theme.meadowSub)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Your nutrition meadow")
                .position(center)

                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    let angle = (20 + Double(index) * 140 / Double(max(days.count - 1, 1))) * .pi / 180
                    let x = center.x + CGFloat(cos(angle)) * orbitX
                    let y = center.y + CGFloat(sin(angle)) * 150 * 0.78
                    let isSelected = selected?.id == day.id

                    Group {
                        if day.isFallow {
                            Circle()
                                .fill(Theme.meadowMint.opacity(0.22))
                                .frame(width: 5, height: 5)
                                .opacity(selected == nil ? 1 : 0.4)
                                .accessibilityHidden(true)
                        } else {
                            Button {
                                select(day)
                            } label: {
                                MeadowFivePetalFlower(
                                    centerColor: day.isOver ? Theme.overGoal : Theme.meadowBerry
                                )
                                .frame(width: 24, height: 24)
                                .scaleEffect(isSelected ? 1.12 : 1)
                                .opacity(selected == nil || isSelected ? 1 : 0.4)
                                .shadow(
                                    color: isSelected && !reduceMotion ? Theme.meadowButter.opacity(0.85) : .clear,
                                    radius: isSelected && !reduceMotion ? 10 : 0
                                )
                            }
                            .buttonStyle(.plain)
                            .frame(width: 36, height: 36)
                            .contentShape(Circle())
                            .accessibilityLabel(flowerAccessibility(day))
                            .accessibilityHint("Selects or clears this day's meadow detail")
                        }
                    }
                    .position(x: x, y: y)
                }
            }
            .frame(width: width, height: 330)
            .clipShape(Rectangle())
        }
        .frame(height: 330)
    }

    private var dayInfoSlot: some View {
        ZStack {
            if let day = selected {
                HStack(spacing: 10) {
                    MeadowFivePetalFlower(
                        centerColor: day.isOver ? Theme.overGoal : Theme.meadowBerry
                    )
                    .frame(width: 26, height: 26)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(day.date.formatted(.dateTime.month(.abbreviated).day())) · \(day.kcal.formatted(.number.locale(Locale(identifier: "en_US")))) kcal")
                            .font(.themeSerif(size: 15, weight: .bold))
                            .foregroundStyle(Theme.meadowInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                        Text("Top: \(day.topMeal ?? "—") · \(day.petals) petals")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.meadowSub)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 2)
                    if day.isOver {
                        bloomPill("wide bloom", opensSummary: false, day: day)
                    } else {
                        bloomPill("full bloom", opensSummary: true, day: day)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("tap a bloom to remember its day")
                    .font(.themeSerif(size: 13, weight: .regular).italic())
                    .foregroundStyle(Theme.meadowSub)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .frame(height: 92)
        .animation(reduceMotion ? nil : .timingCurve(0.34, 1.25, 0.64, 1, duration: 0.55), value: selected?.id)
    }

    @ViewBuilder
    private func bloomPill(_ title: String, opensSummary: Bool, day: MeadowDay) -> some View {
        if opensSummary {
            Button { openSummary(for: day) } label: {
                bloomPillLabel(title)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens this day's summary")
        } else {
            bloomPillLabel(title)
        }
    }

    private func bloomPillLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.meadowMint)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.meadowMintSoft, in: Capsule())
    }

    @ViewBuilder
    private var whisperCard: some View {
        if DonationService.isEnabled, let donationCandidate {
            donationWhisperCard(donationCandidate)
        } else if let whisper = currentWhisper {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: "sparkle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 30, height: 30)
                    .background(Theme.petal.opacity(0.35), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("A little meadow whisper")
                        .font(.themeSerif(size: 13, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(whisper.message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 2)
                Button {
                    withAnimation(MeadowMotion.spring) { currentWhisper = nil }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss lesson")
            }
            .padding(13)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1))
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func refreshDonationWhisper() {
        guard DonationService.isEnabled, donationCandidate == nil else { return }
        let survivingMealIDs = Set(allMeals.filter { !$0.isPantryTemplate }.map(\.id))
        guard let candidate = DonationService.candidateForNextSession(survivingMealIDs: survivingMealIDs) else { return }
        withAnimation(MeadowMotion.spring) { donationCandidate = candidate }
    }

    private func donationWhisperCard(_ candidate: MealDonationCandidate) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "sparkle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.petal.opacity(0.35), in: Circle())
            VStack(alignment: .leading, spacing: 7) {
                Text("Help Rafe’s pantry grow")
                    .font(.themeSerif(size: 13, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Share these nutrition values and a one-way food-name hash? Your notes, photos, and account details stay private.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Button("Share estimate") {
                        guard allMeals.contains(where: { $0.id == candidate.mealID && !$0.isPantryTemplate }) else {
                            DonationService.discard(candidate)
                            donationCandidate = nil
                            return
                        }
                        withAnimation(MeadowMotion.spring) { donationCandidate = nil }
                        Task { await DonationService.consent(to: candidate) }
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)

                    Button("Not now") {
                        DonationService.decline(candidate)
                        withAnimation(MeadowMotion.spring) { donationCandidate = nil }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 2)
        }
        .padding(13)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.hairline, lineWidth: 1))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func presentCeremonyIfAllowed() {
        guard BloomRitual.shouldShow() else { return }
        switch gk.state(.ceremony) {
        case .open, .openGift:
            _ = gk.consume(.ceremony)
            showCeremony = true
        case .tasteLeft, .limitedLeft, .locked:
            break
        }
    }

    @ViewBuilder
    private var gardenerNote: some View {
        if gk.premium {
            let currentNote = notes[min(noteIndex, max(notes.count - 1, 0))]
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.petal)
                VStack(alignment: .leading, spacing: 4) {
                    Text(currentNote)
                        .font(.themeSerif(size: 15.5, weight: .semibold).italic())
                        .foregroundStyle(Theme.textPrimary)
                        .id(noteIndex)
                        .transition(.opacity)
                    Button {
                        withAnimation(MeadowMotion.slow) {
                            noteIndex = notes.isEmpty ? 0 : (noteIndex + 1) % notes.count
                        }
                    } label: {
                        Text("the gardener’s note · tap for another")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Theme.textSecondary.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            Button {
                gk.requestGate(.gardenerNotes)
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Text("The gardener has a note for you — unlock to read.")
                        .font(.themeSerif(size: 14, weight: .semibold).italic())
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var peekButton: some View {
        Button {
            showDrawer = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 13, weight: .semibold))
                Text("Peek deeper")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func ringDay(for date: Date) -> Int {
        if YouLogic.lifeStage(data.stage, fallback: profile?.activeLifeStage ?? .normal) == .cycle {
            let applicableRecords = periodRecords.filter { $0.startDate <= date }
            if !applicableRecords.isEmpty {
                return CycleEngine.snapshot(now: date, logs: applicableRecords,
                                            settings: cycleSettings).dayOfCycle
            }
        }
        let ordinal = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 1
        return ((ordinal - 1) % 28) + 1
    }

    private func select(_ day: MeadowDay) {
        let next = selected?.id == day.id ? nil : day
        if reduceMotion {
            selected = next
        } else {
            withAnimation(.timingCurve(0.34, 1.25, 0.64, 1, duration: 0.55)) {
                selected = next
            }
        }
    }

    private func openSummary(for day: MeadowDay) {
        guard !day.isOver else { return }
        let isPro = PatronStore.shared.isPro
        let calendar = Calendar.current
        let daysOld = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: day.date),
            to: calendar.startOfDay(for: .now)
        ).day ?? 0
        // Lock free users after day 10; Pro always allowed
        if daysOld > PlanConfig.freeMeadowHistoryDays && !isPro {
            let message = "older blooms sleep behind Pro's gate."
            withAnimation(.rafeSpring) { historyGateWhisper = message }
            paywall.evaluate(.historyCap, isPro: isPro)
            Task {
                try? await Task.sleep(for: .seconds(2.4))
                if historyGateWhisper == message {
                    withAnimation(.rafeFade) { historyGateWhisper = nil }
                }
            }
            return
        }
        if reduceMotion {
            summaryDay = day
        } else {
            withAnimation(.timingCurve(0.32, 1.2, 0.64, 1, duration: 0.55)) {
                summaryDay = day
            }
        }
    }

    private func closeSummary() {
        if reduceMotion {
            summaryDay = nil
        } else {
            withAnimation(.timingCurve(0.32, 1.2, 0.64, 1, duration: 0.55)) {
                summaryDay = nil
            }
        }
    }

    private func meals(for day: MeadowDay) -> [Meal] {
        allMeals
            .filter { Calendar.current.isDate($0.createdAt, inSameDayAs: day.date) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private func flowerAccessibility(_ day: MeadowDay) -> String {
        let date = day.date.formatted(date: .complete, time: .omitted)
        if day.isFallow { return "Resting soil, \(date)" }
        return "\(day.kcal) calories, \(date), \(day.petals) petals"
    }
}

private struct MeadowFivePetalFlower: View {
    let centerColor: Color

    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { petal in
                Ellipse()
                    .fill(Theme.meadowButter)
                    .frame(width: 7, height: 11)
                    .offset(y: -4.5)
                    .rotationEffect(.degrees(Double(petal) * 72))
            }
            Circle()
                .fill(centerColor)
                .frame(width: 5, height: 5)
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}
