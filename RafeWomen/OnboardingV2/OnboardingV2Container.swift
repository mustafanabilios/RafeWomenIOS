import SwiftUI
enum OnboardingStep: Int, CaseIterable {
    case welcome, season, you, rhythm, birth, paywall
    var vineIndex: Int? {
        switch self { case .season: 0; case .you: 1; case .rhythm: 2; case .birth: 3; default: nil }
    }
    var stepLabel: String? { vineIndex.map { "\($0 + 1) / 4" } }
    var title: String {
        switch self {
        case .welcome: "Welcome"; case .season: "Season"
        case .you: "About you"; case .rhythm: "Rhythm & aim"
        case .birth: "Your target"; case .paywall: "Your plan"
        }
    }
}
struct OnboardingV2Container: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var step: OnboardingStep = .welcome
    @State private var forward = true
    @State private var showPlans = false
    /// The paywall test's model, decided once when she reaches the end.
    @State private var paywallModel: PaywallModel?
    @State private var showHardPaywall = false
    /// Same key RootView reads: someone who just finished onboarding is new
    /// to Rafe, so the current What's New counts as seen.
    @AppStorage("rafe.whatsNew.lastSeenCatalogID") private var lastSeenWhatsNewID = ""
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.rafeStage) private var room

    /// The welcome page is a book of its own; every page after it has her
    /// season's flower beside it.
    private var isWelcomeBook: Bool { room.isBook && step == .welcome }

    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            HStack(spacing: 0) {
                if room.isBook, step != .welcome {
                    OnboardingGardenPage(season: data.stage)
                        .frame(width: room.firstPageWidth(besideRail: false))
                        .transition(.opacity)
                }
                VStack(spacing: 14) {
                    if let v = step.vineIndex { header(v) }
                    content
                        .id(step)
                        .transition(reduce ? .opacity : .asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading)
                                .combined(with: .opacity).combined(with: .scale(scale: 0.98)),
                            removal: .move(edge: forward ? .leading : .trailing)
                                .combined(with: .opacity).combined(with: .scale(scale: 1.02))))
                }
                .padding(.horizontal, isWelcomeBook ? 0 : 24)
                .padding(.top, step == .welcome ? 0 : 8 + room.topClearance)
                .frame(maxWidth: isWelcomeBook ? .infinity : 600)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            data.restore()
            #if DEBUG
            switch RafeRehearsal.screen {
            case .season: step = .season
            case .aboutYou, .naming: step = .you
            case .yourDays: step = .rhythm
            case .yourTarget: step = .birth
            case .planSeed: paywallModel = .control; step = .paywall
            case .planReveal: paywallModel = .test; step = .paywall
            default: break
            }
            #endif
        }
        .rafePageSheet(isPresented: $showPlans) {
            PaywallV2View(
                onBack: { showPlans = false },
                onFinish: {
                    showPlans = false
                    data.persist()
                    markOnboarded()
                }
            )
            .environmentObject(data)
            .rafeCenteredContent()
            .presentationDetents([.large])
            .presentationBackground(Color.rafeSurf)
            .onAppear {
                RafeAnalytics.capture("paywall_viewed", ["screen": "onboarding_plans", "source": "onboarding"])
            }
        }
        // Paywall test, B: the plans page after her plan. No way into the
        // app from here without a plan; going back asks once, then returns
        // to her plan.
        .fullScreenCover(isPresented: $showHardPaywall) {
            HardPaywallView(
                source: "onboarding",
                name: YouLogic.displayName(data),
                onLeave: { showHardPaywall = false },
                onFinish: {
                    showHardPaywall = false
                    data.persist()
                    markOnboarded()
                }
            )
            .rafeBookContent()
        }
    }
    @ViewBuilder private func header(_ vine: Int) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button { go(back: true) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color.rafeOat))
                }
                Spacer()
                RafeLogoStatic(variant: .mono, size: 30)
                Spacer()
                Text(step.stepLabel ?? "")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.7))
                    .frame(width: 44, alignment: .trailing)
            }
            RafeVine(step: vine)
        }
        .padding(.top, 6)
    }
    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            WelcomeV2View(
                onNext: { go(back: false) },
                onRestore: {
                    await RafeRestoreFlow.run(container: modelContext.container, data: data)
                },
                onStartAgain: {
                    try await RafeCloudSyncEngine.shared.deleteAllCloudData()
                }
            )
                .environmentObject(data)
        case .season:
            SeasonV2View(onNext: { go(back: false) }, onBack: { go(back: true) })
                .environmentObject(data)
        case .you:
            YouV2View(onNext: { go(back: false) }, onBack: { go(back: true) })
                .environmentObject(data)
        case .rhythm:
            RhythmV2View(onNext: { go(back: false) }, onBack: { go(back: true) })
                .environmentObject(data)
        case .birth:
            BirthV2View(onNext: { go(back: false) }, onBack: { go(back: true) },
                        onJump: { go(to: $0) })
                .environmentObject(data)
        case .paywall:
            if paywallModel == .test {
                PlanRevealView(onOpen: openHardPaywall)
                    .environmentObject(data)
            } else {
                SeedCeremonyView(
                    onStart: {
                        data.persist()
                        markOnboarded()
                    },
                    onSeePlans: { showPlans = true }
                )
                .environmentObject(data)
            }
        }
    }
    /// B: someone who already has a plan (restored, or a gift) goes
    /// straight in.
    private func openHardPaywall() {
        if Gatekeeper.shared.premium {
            data.persist()
            markOnboarded()
        } else {
            showHardPaywall = true
        }
    }

    /// The paywall model is read the moment she reaches the end of
    /// onboarding, never earlier, so only people who get there are counted.
    private func prepare(for next: OnboardingStep) {
        guard next == .paywall, paywallModel == nil else { return }
        paywallModel = PaywallModel.resolveAtOnboardingEnd()
    }
    private func go(to step: OnboardingStep) {
        prepare(for: step)
        forward = step.rawValue > self.step.rawValue
        withAnimation(.rafeSpring) { self.step = step }
        data.persist()
    }
    private func go(back: Bool) {
        guard let next = back ? OnboardingStep(rawValue: step.rawValue - 1)
                              : OnboardingStep(rawValue: step.rawValue + 1) else { return }
        prepare(for: next)
        forward = !back
        withAnimation(.rafeSpring) { step = next }
        data.persist()
    }
    /// Marks onboarding complete exactly the way the old flow did: a
    /// full WomanProfile saved through the repository.
    private func markOnboarded() {
        RafeAnalytics.capture("onboarding_finished", [
            "model": (paywallModel ?? PaywallModel.assigned ?? .control).rawValue,
        ])
        lastSeenWhatsNewID = WhatsNewContent.presentationID
        var draft = WomanProfileDraft()
        draft.lifeStage = data.stage.map { stage in
            switch stage {
            case .normal: return LifeStage.normal
            case .cycle: return .cycle
            case .pregnant: return .pregnant
            case .breast: return .breastfeeding
            }
        } ?? .normal
        draft.ageText = "\(Int(data.age))"
        draft.heightText = "\(Int(data.height))"
        draft.weightText = "\(Int(data.weight))"
        draft.activityLevel = ActivityLevel.allCases[min(max(data.activity, 0), 3)]
        let lifeStage = RafeGoalPolicy.lifeStage(for: data.stage, fallback: .normal)
        let babyAgeWeeks = lifeStage == .breastfeeding
            ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            : nil
        draft.nutritionGoal = RafeGoalPolicy.normalized(
            RafeGoalPolicy.goal(for: data.goal) ?? .maintainHealth,
            for: lifeStage,
            babyAgeWeeks: babyAgeWeeks
        )
        if let clinicianTarget = data.clinicianTarget {
            draft.usesClinicianTarget = true
            draft.clinicianTargetText = String(clinicianTarget)
        }
        draft.cycleLengthText = "28"
        draft.tracksLastPeriod = data.stage == .cycle
        draft.lastPeriodStartDate = data.cycleStart ?? .now
        draft.pregnancyWeek = Int(data.week)
        switch data.babyAge {
        case "0–6 m": draft.babyAgeMonths = 3
        case "6–12 m": draft.babyAgeMonths = 9
        default: draft.babyAgeMonths = 15
        }
        switch data.feed {
        case "Breast": draft.breastfeedingMode = .exclusive
        case "Formula": draft.breastfeedingMode = .supplementing
        default: draft.breastfeedingMode = .combination
        }
        try? ProfileRepository(modelContext: modelContext).saveProfile(from: draft)
    }
}