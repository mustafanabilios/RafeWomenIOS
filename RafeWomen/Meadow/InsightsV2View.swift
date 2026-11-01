import SwiftUI
import SwiftData
import UserNotifications

struct InsightsV2View: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var life = MeadowLife()
    @ObservedObject private var gk = Gatekeeper.shared

    @Query private var profiles: [WomanProfile]
    @Query(sort: [SortDescriptor<Meal>(\Meal.createdAt, order: .reverse)])
    private var allMeals: [Meal]
    @Query(sort: [SortDescriptor<WaterLog>(\WaterLog.loggedAt, order: .reverse)])
    private var allWaterLogs: [WaterLog]
    @Query private var periodLogModels: [PeriodLog]
    @Query private var cycleSettingsModels: [CycleSettings]
    @Query(sort: [SortDescriptor<DailyTargetRecord>(\DailyTargetRecord.date, order: .reverse)])
    private var targetRecords: [DailyTargetRecord]

    @State private var appeared = false
    @State private var selected: MeadowDay?
    @State private var holding = false
    @State private var noteIndex = 0
    @State private var showDrawer = false
    @State private var showCeremony = false
    @State private var showVisitor = false
    @State private var meadowSize: CGSize = .zero
    @State private var showFirstBloomStory = false
    @State private var showPictureBook = false
    @State private var currentWhisper: MeadowWhisper?
    @State private var donationCandidate: MealDonationCandidate?
    @State private var showPermCard = false
    @State private var showKind = false
    @State private var showHistory = false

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

    private var currentCycleSnapshot: CycleSnapshot? {
        guard YouLogic.lifeStage(data.stage, fallback: profile?.activeLifeStage ?? .normal) == .cycle else { return nil }
        let records = periodRecords.filter { $0.startDate <= .now }
        guard !records.isEmpty else { return nil }
        return CycleEngine.snapshot(now: .now, logs: records, settings: cycleSettings)
    }

    private var targetCalories: Int {
        guard let profile else { return 0 }
        let snapshot = YouLogic.liveSnapshot(from: data, fallback: profile.makeSnapshot())
        let computed = VersionedNutritionCalculator()
            .calculateTarget(for: snapshot, date: .now)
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
        inputDays.map { input in
            MeadowEngine.day(
                from: input,
                target: targetCalories,
                cycleDay: ringDay(for: input.date)
            )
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
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { proxy in
                    Color.clear
                        .preference(
                            key: MeadowScrollOffsetPreferenceKey.self,
                            value: proxy.frame(in: .named("meadowScroll")).minY
                        )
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

                meadow
                    .padding(.top, 8)
                    .offset(y: life.parallax(life.scrollOffset))
                gardenerNote
                    .padding(.top, 14)
                whisperCard
                    .padding(.top, 12)
                BouquetShelf(weekStems: thisWeekStems)
                    .padding(.top, 18)
                // Share rating moment intentionally skipped: no herbarium share-completion flow exists yet.
                peekButton
                    .padding(.top, 18)
                Spacer(minLength: 20)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, 130)
        }
        .coordinateSpace(name: "meadowScroll")
        .modifier(PullToSearch(showHistory: $showHistory))
        .pullToSearchDepth(progress: showHistory ? 1 : 0, reduceMotion: reduceMotion)
        .onPreferenceChange(MeadowScrollOffsetPreferenceKey.self) { life.updateScrollOffset($0) }
        .onChange(of: reduceMotion) { _, newValue in life.setReduceMotion(newValue) }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showDrawer) {
            MeadowDrawerView(days: days, target: targetCalories)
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
                        if RatingMoments.shouldAskBouquet(bouquets: bouquetCount) {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { showKind = true }
                        }
                        showVisitor = ButterflyRitual.shouldShow()
                        let canOfferBloomPermission = gk.premium
                        UNUserNotificationCenter.current().getNotificationSettings { settings in
                            guard canOfferBloomPermission,
                                  !BloomNotifications.hasAsked,
                                  settings.authorizationStatus == .notDetermined else { return }
                            DispatchQueue.main.async {
                                withAnimation(.rafeSpring) { showPermCard = true }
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

                if showPermCard {
                    Theme.scrim.opacity(0.34)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { }
                    BloomPermissionCard {
                        withAnimation(.rafeSpring) { showPermCard = false }
                    }
                    .zIndex(40)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealLogged)) { _ in
            BloomNotifications.reschedule(context: bloomNotifyContext)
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
        .onAppear {
            life.start(reduceMotion: reduceMotion) { appeared = true }
            BloomNotifications.reschedule(context: bloomNotifyContext)
            if BloomStory.shouldShow() { showFirstBloomStory = true }
            if todayMeals > 0 { presentCeremonyIfAllowed() }
            if let lesson = Whispers.candidate(whisperCtx) { currentWhisper = lesson }
            refreshDonationWhisper()
        }
        .onDisappear { life.stop() }
        .kindWordHost(show: $showKind)
        .overlay(alignment: .top) {
            if showHistory {
                HistoryPanel(show: $showHistory)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(reduceMotion ? .opacity : .move(edge: .top))
                    .zIndex(50)
            }
        }
    }

    private var meadow: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, 340)
            ZStack {
                tideArcs(side: side)

                VStack(spacing: 2) {
                    if let cycleDay = currentCycleSnapshot?.dayOfCycle {
                        Text("\(cycleDay)")
                            .font(.system(size: 26, weight: .heavy, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                        Text(phaseTitle.uppercased())
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(1.5)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Image(systemName: "leaf")
                            .font(.system(size: 23, weight: .medium))
                            .foregroundStyle(Theme.accent)
                        Text("YOUR MEADOW")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(1.5)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(currentCycleSnapshot.map {
                    "Cycle day \($0.dayOfCycle), \(phaseTitle) phase"
                } ?? "Your nutrition meadow")

                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    let position = MeadowEngine.ringPosition(cycleDay: day.cycleDay, in: side)
                    Button {
                        withAnimation(MeadowMotion.spring) { selected = day }
                    } label: {
                        FlowerView(day: day, life: life, appeared: appeared || reduceMotion)
                            .animation(
                                reduceMotion ? nil : MeadowMotion.grow.delay(
                                    Double(index) * MeadowMotion.bloomPetalStagger
                                ),
                                value: appeared
                            )
                            .overlay(alignment: .top) {
                                if holding && !day.isFallow {
                                    Text("\(day.kcal.formatted())")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                        .offset(y: -day.size - 10)
                                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .frame(width: day.size * 2.4, height: day.size * 2.4)
                    .position(position)
                    .accessibilityLabel(flowerAccessibility(day))
                    .accessibilityHint("Shows this day's meadow detail")
                }

                if life.showFireflies {
                    MeadowFireflyField(life: life)
                        .frame(width: side, height: side)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if showVisitor {
                    ButterflyVisitor(
                        target: MeadowEngine.ringPosition(
                            cycleDay: yesterdayDay.cycleDay,
                            in: meadowSize.width > 0 ? meadowSize.width : side
                        ),
                        onFinish: { showVisitor = false }
                    )
                    .frame(width: side, height: side)
                    .zIndex(5)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity)
            .onAppear { meadowSize = CGSize(width: side, height: side) }
            .onChange(of: side) { _, updatedSide in meadowSize = CGSize(width: updatedSide, height: updatedSide) }
            .background(life.duskTint())
            .contentShape(Rectangle())
            .simultaneousGesture(
                LongPressGesture(minimumDuration: MeadowMotion.holdDelay)
                    .onEnded { _ in revealDew() }
            )
        }
        .frame(height: 340)
        .overlay(alignment: .bottom) { leafCard }
    }

    private func tideArcs(side: CGFloat) -> some View {
        let spans: [(Int, Int, Color)] = [
            (1, 5, Theme.periwinkle),
            (6, 13, Theme.aquaMist),
            (14, 16, Theme.petal),
            (17, 28, Theme.butter)
        ]
        return ZStack {
            ForEach(spans.indices, id: \.self) { index in
                Circle()
                    .trim(from: CGFloat(spans[index].0 - 1) / 28,
                          to: CGFloat(spans[index].1) / 28)
                    .stroke(
                        spans[index].2.opacity(index == 3 ? 0.30 : 0.22),
                        style: StrokeStyle(lineWidth: 11, lineCap: .butt)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: side * 0.31, height: side * 0.31)
                    .scaleEffect(life.tideScale())
                    .animation(
                        MeadowMotion.tideAnimation,
                        value: life.tideBreathing
                    )
            }
        }
    }

    @ViewBuilder
    private var whisperCard: some View {
        if let donationCandidate {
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
                        .font(.system(size: 13, weight: .bold, design: .serif))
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
        guard donationCandidate == nil else { return }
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
                Text("A little meadow whisper")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.textPrimary)
                Text("share this plate anonymously with the meadow?")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Button("share") {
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

                    Button("not now") {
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

    @ViewBuilder
    private var leafCard: some View {
        if let day = selected {
            HStack(spacing: 11) {
                FlowerView(day: day, life: life)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.isFallow ? "Resting soil" : "\(day.kcal.formatted()) kcal · \(day.date.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.system(size: 14.5, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                    Text(day.isFallow
                         ? "Gardens rest — then they bloom again."
                         : "Top: \(day.topMeal ?? "Meal") · \(day.petals) petals")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 4)
                if !day.isFallow {
                    Text(day.isOver ? "wide bloom" : "full bloom")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(day.isOver ? Theme.coralClay : Theme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(day.isOver
                            ? Theme.coralClay.opacity(0.15)
                            : Theme.accent.opacity(0.14)))
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.surface.opacity(0.75), lineWidth: 1))
            .padding(.horizontal, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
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
                        .font(.system(size: 15.5, weight: .semibold, design: .serif).italic())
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
                        .font(.system(size: 14, weight: .semibold, design: .serif).italic())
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

    private var phaseTitle: String {
        switch currentCycleSnapshot?.phase {
        case .menstrual: return "Menstrual"
        case .follicular: return "Follicular"
        case .midCycle: return "Mid-cycle"
        case .luteal: return "Luteal"
        case nil: return "Cycle"
        }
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

    private func revealDew() {
        withAnimation(MeadowMotion.slow) { holding = true }
        Task {
            try? await Task.sleep(for: .seconds(MeadowMotion.bloomTotal))
            withAnimation(MeadowMotion.slow) { holding = false }
        }
    }

    private func flowerAccessibility(_ day: MeadowDay) -> String {
        let date = day.date.formatted(date: .complete, time: .omitted)
        if day.isFallow { return "Resting soil, \(date)" }
        return "\(day.kcal) calories, \(date), \(day.petals) petals"
    }
}



private struct MeadowScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct MeadowFireflyField: View {
    @ObservedObject var life: MeadowLife

    private let locations: [(CGFloat, CGFloat)] = [
        (0.17, 0.29), (0.79, 0.20), (0.88, 0.49),
        (0.71, 0.79), (0.21, 0.77), (0.10, 0.52), (0.42, 0.12)
    ]

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                for (index, location) in locations.enumerated() {
                    let phase = life.fireflyPhase * 2 * .pi + Double(index) * 0.9
                    let driftX = CGFloat(sin(phase)) * 4
                    let driftY = CGFloat(cos(phase * 0.8)) * 4
                    let center = CGPoint(
                        x: geometry.size.width * location.0 + driftX,
                        y: geometry.size.height * location.1 + driftY
                    )
                    let glow = CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
                    let core = CGRect(x: center.x - 1.3, y: center.y - 1.3, width: 2.6, height: 2.6)
                    context.fill(Path(ellipseIn: glow), with: .color(Theme.butter.opacity(0.18)))
                    context.fill(Path(ellipseIn: core), with: .color(Theme.butter.opacity(0.85)))
                }
            }
        }
    }
}
