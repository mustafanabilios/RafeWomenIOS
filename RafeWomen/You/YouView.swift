import SwiftUI
import SwiftData

enum YouRoute: String, Identifiable {
    case card, numbers, logWeight, clinician, activity, goal, reminders, premium, stage, account, window
    var id: String { rawValue }
    var title: String {
        switch self {
        case .card: "Your card"
        case .numbers: "Your numbers"
        case .logWeight: "Log weight"
        case .clinician: "Clinician target"
        case .activity: "Activity"
        case .goal: "Goal"
        case .reminders: "Meal reminders"
        case .premium: "Rafe Premium"
        case .stage: "Switch life stage"
        case .account: "Account"
        case .window: "Home screen window"
        }
    }
}

struct YouView: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var gatekeeper = Gatekeeper.shared
    @Query(sort: [SortDescriptor<Meal>(\.createdAt, order: .reverse)])
    private var mealStore: [Meal]
    @State private var route: YouRoute? = nil
    @State private var calcOpen = false
    @State private var asking: String? = nil
    @State private var shareURL: ExportShareItem? = nil
    @State private var sheetEcho: String? = nil
    @State private var showKind = false
    @State private var widgetUsed = false
    @AppStorage("rafe.you.appleIDMigration.v1") private var appleIDMigrationDone = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            mirror
            numbersCard
            targetCard
            prefsCard
            dataCard
            Text("Everything lives on this device. Nothing leaves Rafe.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub.opacity(0.7))
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
                .padding(.bottom, 8)
        }
        .background(Color.rafeLinen.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: .rafeSheetEcho)) { notification in
            guard let line = notification.object as? String else { return }
            withAnimation(.rafeFade) { sheetEcho = line }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.rafeFade) { sheetEcho = nil }
            }
        }
        .overlay(alignment: .top) {
            if let echo = sheetEcho {
                Text(echo)
                    .font(.system(size: 13, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Color.rafeOnBrand)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.rafeBrand))
                    .shadow(color: Color.rafeStroke.opacity(0.14), radius: 12, y: 6)
                    .padding(.top, 60)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            refreshWidgetUsed()
            if data.showWindowRequested {
                data.showWindowRequested = false
                openWidgetCard()
            }
            guard !appleIDMigrationDone else { return }
            if data.appleID == nil, let legacyID = AuthService.shared.session?.appleUserID {
                data.appleID = legacyID
                data.persist()
            }
            appleIDMigrationDone = true
        }
        .onChange(of: data.showWindowRequested) { _, requested in
            guard requested else { return }
            data.showWindowRequested = false
            openWidgetCard()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshWidgetUsed() }
        }
        .sheet(item: $route) { selectedRoute in
            Group {
                switch selectedRoute {
                case .card: CardEditor()
                case .numbers: NumbersEditor()
                case .logWeight: LogWeightSheet()
                case .clinician: ClinicianSheet()
                case .activity: ActivitySheet()
                case .goal: GoalSheet()
                case .reminders: RemindersSheet()
                case .stage: StageSheet()
                case .premium: PremiumGate(onClose: { route = nil })
                case .account: AccountSheet()
                case .window: WidgetCard(onGate: { route = .premium }, onDismiss: { route = nil })
                }
            }
            .environmentObject(data)
            .presentationDetents(selectedRoute == .premium ? [.large] : [.medium, .large])
            .presentationBackground(Color.rafeSurf)
        }
        .sheet(item: $shareURL) { item in
            ActivityView(url: item.url)
                .presentationDetents([.medium, .large])
        }
        .kindWordHost(show: $showKind, register: false)
    }

    private var mirror: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                avatar.frame(width: 104, height: 104)
                Button { route = .card } label: {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.rafeBrand))
                        .overlay(Circle().strokeBorder(Color.rafeLinen, lineWidth: 3))
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                Text(YouLogic.displayName(data))
                    .font(.system(size: 31, weight: .bold, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                Button { route = .card } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                }
                .buttonStyle(.plain)
            }
            Button { route = .stage } label: {
                Text(stageLabel)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.rafeAccent))
            }
            .buttonStyle(.plain)
            Text(voiceLine)
                .font(.system(size: 14, weight: .medium, design: .serif).italic())
                .foregroundStyle(Color.rafeSub)
            IdentityStatsView(stats: identityStats)
                .padding(.top, 6)
        }
        .padding(.top, 12)
    }

    private var avatar: some View {
        Group {
            if let imageData = data.avatarData, let image = UIImage(data: imageData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(String(YouLogic.displayName(data).prefix(1)))
                    .font(.system(size: 44, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.rafeAccentSoft)
            }
        }
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.rafeAccent, style: .init(lineWidth: 2, dash: [6, 8])))
    }

    private var stageLabel: String {
        YouLogic.stageTitle(data.stage, week: data.week)
    }

    private var voiceLine: String {
        switch data.stage {
        case .pregnant: "We’ll keep it gentle, always."
        case .breast: "You feed them; we make sure you’re fed."
        case .cycle: "Your rhythm, honored week by week."
        default: "Small choices, a bigger tomorrow."
        }
    }

    private var totalMealsCount: Int { mealStore.count }

    private var loggedDayDates: [Date] { mealStore.map(\.createdAt) }

    private var firstMealDate: Date? { mealStore.map(\.createdAt).min() }

    private var identityStats: IdentityStats {
        IdentityStatsBuilder.build(
            firstMealDate: firstMealDate,
            loggedDayDates: loggedDayDates,
            mealsCount: totalMealsCount
        )
    }

    private var numbersCard: some View {
        card {
            head("Your numbers") { route = .numbers }
            HStack(spacing: 8) {
                vital("\(Int(data.age))", "years")
                vital("\(Int(data.height))", "cm")
                ZStack(alignment: .topTrailing) {
                    vital("\(Int(YouLogic.currentWeight(data)))", "kg")
                    Button { route = .logWeight } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.rafeStroke)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.rafeAccent))
                            .overlay(Circle().strokeBorder(Color.rafeLinen, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 8, y: -8)
                }
            }
            .padding(.top, 12)
            YouWeightSparkline(entries: data.weights)
                .frame(height: 44)
                .padding(.top, 10)
        }
    }

    private var targetCard: some View {
        card {
            HStack {
                Text("Daily target")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Button {
                    updateWithMotion { calcOpen.toggle() }
                } label: {
                    Text("How it’s calculated ▾")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.rafeBrand)
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(YouLogic.youTarget(data))")
                    .font(.system(size: 34, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.rafeBrand)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(YouLogic.youTarget(data))))
                Text("kcal/day · P \(Int(Double(YouLogic.youTarget(data)) * 0.25 / 4))g · C \(Int(Double(YouLogic.youTarget(data)) * 0.45 / 4))g · F \(Int(Double(YouLogic.youTarget(data)) * 0.30 / 9))g")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            .padding(.top, 6)
            if calcOpen {
                VStack(alignment: .leading, spacing: 4) {
                    Text("· Resting energy × activity \(data.multiplier.formatted(.number.precision(.fractionLength(2))))")
                    Text("· Stage care adjusts gently, never aggressively")
                    Text("· A clinician target always overrides Rafe’s")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .padding(.top, 8)
                .transition(reduceMotion ? .identity : .opacity)
            }
            HStack {
                Text("🩺 Clinician target: \(clinicianTargetLabel)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                Spacer()
                Button("Add") { route = .clinician }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.rafeAccentSoft))
            }
            .padding(.top, 10)
        }
        .animation(reduceMotion ? nil : .rafeSpring, value: calcOpen)
    }

    private var prefsCard: some View {
        card {
            prow("🚶", "Activity", value: actName) { route = .activity }
            prow("🎯", "Goal", value: goalName) { route = .goal }
            prow("🔔", "Meal reminders", value: data.remindersEnabled ? "On" : nil) { route = .reminders }
            prow("✦", "Rafe Premium", value: nil) { route = .premium }
            prow("", "Account", value: data.appleID == nil ? nil : "Synced") { route = .account }
            prow("square.on.square.squared", "Rafe on your Home Screen",
                 value: gatekeeper.premium ? (widgetUsed ? "On" : "3 taps") : "Premium") {
                openWidgetCard()
            }
            if RatingMoments.chosen == nil && Gatekeeper.shared.seedDay >= 5 {
                prow("quote.bubble", "Leave a kind word", value: nil) { showKind = true }
            }
        }
    }

    private var dataCard: some View {
        card {
            Text("Your data")
                .font(.system(size: 18, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .frame(maxWidth: .infinity, alignment: .leading)
            drow("⬇ Export my data (JSON)", danger: false, key: nil) {
                if let url = ExportKit.fileURL(data) {
                    shareURL = ExportShareItem(url: url)
                }
            }
            drow("🚫 Delete life-stage data", danger: true, key: "stage") {
                YouLogic.resetStageData(data)
            }
            drow("🗑 Delete all local data", danger: true, key: "all") {
                YouLogic.resetAll(data)
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeOat))
            .padding(.horizontal, 20)
            .padding(.top, 14)
    }

    private func head(_ title: String, _ edit: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
            Spacer()
            Button("Edit", action: edit)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
        }
        .buttonStyle(.plain)
    }

    private func vital(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
            Text(unit)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.rafeSub.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeSurf))
    }

    private func prow(_ icon: String, _ name: String, value: String?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(icon)
                    .font(.system(size: 15))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.rafeSurf))
                Text(name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                if let value {
                    Text(value)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.rafeAccentSoft))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.6))
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func drow(_ title: String, danger: Bool, key: String?, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button {
                if let key {
                    updateWithMotion { asking = (asking == key ? nil : key) }
                } else {
                    action()
                }
            } label: {
                HStack {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(danger ? Color.rafeBerry : Color.rafeSub)
                    Spacer()
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let key, asking == key {
                HStack(spacing: 8) {
                    Button("Keep it") { updateWithMotion { asking = nil } }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.rafeSurf))
                        .foregroundStyle(Color.rafeSub)
                    Button("Delete") {
                        updateWithMotion { asking = nil }
                        action()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.rafeBerry))
                    .foregroundStyle(Color.white)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.bottom, 10)
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
    }

    private func openWidgetCard() {
        if !gatekeeper.premium { _ = gatekeeper.knock(.window) }
        route = .window
    }

    private func refreshWidgetUsed() {
        widgetUsed = RafeWidgetKit.defaults.bool(forKey: "rafe.widget.used")
    }

    private var clinicianTargetLabel: String {
        data.clinicianTarget.map { String($0) } ?? "not set"
    }

    private var actName: String {
        ["Mostly resting", "Lightly active", "Moderately active", "Very active"][min(max(data.activity, 0), 3)]
    }

    private var goalName: String {
        YouLogic.goalName(data.goal)
    }

    private func updateWithMotion(_ updates: () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(.rafeSpring, updates)
        }
    }
}

struct YouWeightSparkline: View {
    let entries: [YouLogic.WeightEntry]

    var body: some View {
        GeometryReader { geometry in
            if entries.count >= 2 {
                let values = entries.suffix(12).map(\.kg)
                let minimum = (values.min() ?? 0) - 1
                let maximum = (values.max() ?? 1) + 1
                Path { path in
                    for (index, value) in values.enumerated() {
                        let x = CGFloat(index) / CGFloat(values.count - 1) * (geometry.size.width - 8) + 4
                        let y = geometry.size.height - ((value - minimum) / max(maximum - minimum, 0.001)) * (geometry.size.height - 8) - 4
                        if index == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(Color.rafeBrand, style: .init(lineWidth: 2, lineCap: .round))
            } else {
                Path { path in
                    path.move(to: CGPoint(x: 4, y: geometry.size.height / 2))
                    path.addLine(to: CGPoint(x: geometry.size.width - 4, y: geometry.size.height / 2))
                }
                .stroke(Color.rafeSub.opacity(0.4), style: .init(lineWidth: 1.3, dash: [3, 5]))
            }
        }
    }
}

