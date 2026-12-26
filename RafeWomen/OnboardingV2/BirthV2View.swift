import SwiftUI

struct BirthV2View: View {
    var onNext: () -> Void
    var onBack: () -> Void
    var onJump: (OnboardingStep) -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.rafeStage) private var room
    @State private var shown = 0
    @State private var draw = false
    @State private var appeared = false
    @State private var calcOpen = false
    @State private var confetti = false
    @State private var flying = false

    private struct Petal: Identifiable {
        let id = UUID(); let x: CGFloat; let dur: Double; let delay: Double; let mint: Bool
    }
    @State private var petals: [Petal] = (0..<9).map { _ in
        Petal(x: .random(in: 8...92), dur: .random(in: 1.3...2.0),
              delay: .random(in: 0...0.5), mint: .random())
    }
    private let actNames = ["Mostly resting", "Lightly active",
                            "Moderately active", "Very active"]

    var body: some View {
        OnboardingStepPage {
            Text(greeting)
                .font(.themeSerif(size: 29, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("How Rafe arrived at your number — nothing hidden.")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(Color.rafeSub).padding(.top, 8)

            portrait.padding(.top, 12)
            stageBox.padding(.top, 10)
            accordion.padding(.top, 12)

            Text("This number will evolve with you —\na starting point, not a verdict.")
                .font(.themeSerif(size: 12.5, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
                .frame(maxWidth: .infinity).padding(.top, 12)

            Spacer(minLength: 8)
        } footer: {
            Button {
                data.persist()
                guard !reduce else { onNext(); return }
                withAnimation(.rafeSpring) { flying = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { onNext() }
            } label: {
                Text("See my plan ✓").font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .padding(.bottom, 24)
        }
        .overlay(confettiLayer.allowsHitTesting(false))
        .onAppear {
            let t = data.target
            if reduce { shown = t; draw = true; appeared = true } else {
                countUp(to: t)
                withAnimation(.rafeDraw.delay(0.3)) { draw = true }
                withAnimation(.rafeSpring.delay(0.15)) { appeared = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { confetti = true }
            }
        }
    }

    private var greeting: String {
        let n = data.name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Your daily target" : "\(n), here is your daily target"
    }
// MARK portrait chips (tap = jump back, data preserved)
    private var portrait: some View {
        // Each as wide as its words, one after the other: two rows on a phone,
        // and the last line of the page stays clear of the button.
        FlowLayout(spacing: 7) {
            chip(data.name.trimmingCharacters(in: .whitespaces).isEmpty
                 ? "Add name" : data.name, .you)
            chip(stageLabel, .season)
            chip("\(Int(data.age))y · \(Int(data.height))cm · \(Int(data.weight))kg", .you)
            chip(actNames[data.activity], .rhythm)
            chip(goalLabel, .rhythm)
        }
    }
    private func chip(_ title: String, _ step: OnboardingStep) -> some View {
        Button { onJump(step) } label: {
            (Text(title).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
             + Text(" ✎").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.rafeAccent))
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: 240)      // a very long name is cut, not the page
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Color.rafeSurf))
                .overlay(Capsule().strokeBorder(Color.rafeTrack, lineWidth: 1.2))
        }
        .buttonStyle(.rafePress)
    }
    private var stageLabel: String {
        switch data.stage {
        case .normal: return "Everyday balance"
        case .cycle: return "Cycle · day \(data.estimatedCycleDay ?? 22)"
        case .pregnant: return "Pregnant · wk \(Int(data.week))"
        case .breast: return "Breast · \(data.feed)"
        case nil: return "Season"
        }
    }
    private var goalLabel: String {
        let stage = RafeGoalPolicy.lifeStage(for: data.stage)
        let babyAgeWeeks = stage == .breastfeeding
            ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            : nil
        return switch RafeGoalPolicy.normalizedGoalValue(data.goal, for: stage, babyAgeWeeks: babyAgeWeeks) {
        case -400: "Lose"
        case 0: "Maintain"
        case 200: "Gain"
        default: "Aim"
        }
    }

    private var goalAdjustmentLine: String {
        if let clinicianTarget = data.clinicianTarget, clinicianTarget > 0 {
            return "· Your clinician's target of \(clinicianTarget) kcal takes precedence."
        }

        let stage = RafeGoalPolicy.lifeStage(for: data.stage)
        let babyAgeWeeks = stage == .breastfeeding
            ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            : nil
        let safeGoal = RafeGoalPolicy.normalizedGoalValue(
            data.goal,
            for: stage,
            babyAgeWeeks: babyAgeWeeks
        )

        switch stage {
        case .normal, .cycle:
            switch safeGoal {
            case -400: return "· Your weight-loss goal adjusts this by −400 kcal."
            case 200: return "· Your strength goal adds 300 kcal."
            case 0: return "· Your goal keeps this at maintenance."
            default: return "· Choose a goal to see its adjustment."
            }
        case .pregnant:
            return "· Goal adjustments pause during pregnancy; trimester needs are included."
        case .breastfeeding:
            guard let babyAgeWeeks else {
                return "· Weight loss is paused until baby's age is known; nursing needs are included."
            }
            guard babyAgeWeeks > LifeStageClinicalConfig.Guardrails.nursingNoDeficitWeeks else {
                return "· Weight loss is paused during the first 8 weeks after birth."
            }
            if safeGoal == -400 {
                return "· Weight loss is capped at 300 kcal; the target stays at or above 1,800 kcal."
            }
            return "· Nursing needs are included, with a supportive 1,800 kcal floor."
        }
    }
// MARK ceremony box
    /// The day's number, and what it is made of: below it, or beside it on a
    /// short screen, where the button would cover the last of them.
    private var stageBox: some View {
        Group {
            if room.isShort {
                HStack(spacing: 16) {
                    ring(size: 116, number: 28)
                    VStack(spacing: 8) { macros(asLines: true) }
                }
                .padding(16)
            } else {
                VStack(spacing: 12) {
                    ring(size: 140, number: 34)
                    HStack(spacing: 10) { macros(asLines: false) }
                }
                .padding(24)
            }
        }
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeOat))
    }
    private func ring(size: CGFloat, number: CGFloat) -> some View {
        ZStack {
            Circle().stroke(Color.rafeTrack, lineWidth: 11).frame(width: size, height: size)
            Circle()
                .trim(from: 0, to: draw ? 1 : 0)
                .stroke(
                    AngularGradient(colors: [Color.rafeRing1, Color.rafeRing2, Color.rafeRing1],
                                    center: .center),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .frame(width: size, height: size)
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text("\(shown)")
                    .font(.system(size: number, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                Text("KCAL / DAY").font(.system(size: 9, weight: .semibold))
                    .tracking(2).foregroundStyle(Color.rafeSub.opacity(0.7))
            }
        }
        .scaleEffect(flying ? 0.5 : 1).opacity(flying ? 0 : 1)
    }
    /// The same three numbers Home counts toward.
    @ViewBuilder
    private func macros(asLines: Bool) -> some View {
        let target = DailyTargetService.target(for: data)
        macro("\(Int(target.proteinTargetGrams.rounded())) g", "Protein", Color.rafeBrand, 0, asLine: asLines)
        macro("\(Int(target.carbohydrateTargetGrams.rounded())) g", "Carbs", Color.rafeButter, 1, asLine: asLines)
        macro("\(Int(target.fatTargetGrams.rounded())) g", "Fat", Color.rafePeri, 2, asLine: asLines)
    }
    private func macro(_ value: String, _ name: String, _ dot: Color, _ i: Int, asLine: Bool) -> some View {
        let amount = Text(value).font(.themeSerif(size: asLine ? 17 : 20, weight: .bold))
            .foregroundStyle(Color.rafeStroke)
        let label = HStack(spacing: 5) {
            Circle().fill(dot).frame(width: 8, height: 8)
            Text(name).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
        }
        return Group {
            if asLine {
                HStack(spacing: 6) {
                    label
                    Spacer(minLength: 0)
                    amount
                }
                .padding(.horizontal, 12)
            } else {
                VStack(spacing: 3) {
                    amount
                    label
                }
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity).padding(.vertical, asLine ? 6 : 14)
        .background(RoundedRectangle(cornerRadius: asLine ? 14 : 18, style: .continuous).fill(Color.rafeSurf))
        .opacity(appeared ? 1 : 0)
        .rotation3DEffect(.degrees(appeared ? 0 : 35), axis: (x: 0, y: 1, z: 0))
        .animation(.rafeSpring.delay(0.12 * Double(i)), value: appeared)
    }
// MARK collapsible calculation
    private var accordion: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.rafeSpring) { calcOpen.toggle() } } label: {
                HStack {
                    Text("HOW THIS WAS CALCULATED")
                        .font(.system(size: 11, weight: .semibold)).tracking(1.4)
                        .foregroundStyle(Color.rafeSub)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                        .rotationEffect(.degrees(calcOpen ? 180 : 0))
                }
                .padding(16)
            }
            .buttonStyle(.rafePress)
            if calcOpen {
                VStack(alignment: .leading, spacing: 6) {
                    calcRow("· Resting energy (Mifflin-St Jeor): \(Int(data.bmr)) kcal.", 0)
                    calcRow("· Activity multiplies this by \(String(format: "%.2f", data.multiplier)).", 1)
                    calcRow(goalAdjustmentLine, 2)
                    calcRow("· Macros follow a balanced 25/45/30 split.", 3)
                    calcRow("· An educational estimate, not medical advice.", 4)
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeOat))
    }
    private func calcRow(_ s: String, _ i: Int) -> some View {
        Text(s).font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Color.rafeSub)
            .opacity(calcOpen ? 1 : 0).offset(y: calcOpen ? 0 : 6)
            .animation(.rafeFade.delay(Double(i) * 0.08), value: calcOpen)
    }

    // MARK one-shot confetti
    private var confettiLayer: some View {
        GeometryReader { g in
            ZStack {
                ForEach(petals) { p in
                    VineLeaf()
                        .fill(p.mint ? Color.rafeBrand : Color.rafeAccent)
                        .frame(width: 16, height: 16)
                        .opacity(confetti ? 0.1 : 0.8)
                        .rotationEffect(.degrees(confetti ? 340 : 0))
                        .position(x: g.size.width * p.x / 100, y: confetti ? 820 : -30)
                        .animation(.linear(duration: p.dur).delay(p.delay), value: confetti)
                }
            }
        }
    }

    private func countUp(to t: Int) {
        let start = Date(); let dur = 1.4
        Timer.scheduledTimer(withTimeInterval: 1.0 / 40.0, repeats: true) { timer in
            let k = min(1, Date().timeIntervalSince(start) / dur)
            let e = 1 - pow(1 - k, 3)
            shown = Int(Double(t) * e)
            if k >= 1 { timer.invalidate() }
        }
    }
}