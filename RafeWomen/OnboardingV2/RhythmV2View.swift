import SwiftUI
struct RhythmV2View: View {
    var onNext: () -> Void
    var onBack: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.rafeStage) private var room
    private let symbols = ["figure.mind.and.body", "figure.walk",
                           "figure.run", "figure.stair.stepper"]
    private let names = ["Mostly resting", "Lightly active",
                         "Moderately active", "Very active"]

    var body: some View {
        OnboardingStepPage {
            Text(greeting)
                .font(.themeSerif(size: 29, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("This keeps your target honest without pushing you.")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(Color.rafeSub).padding(.top, 8)
            Text("HOW ACTIVE ARE MOST DAYS?")
                .font(.system(size: 11, weight: .semibold)).tracking(1.6)
                .foregroundStyle(Color.rafeSub.opacity(0.7)).padding(.top, room.isShort ? 12 : 20)
            dial.padding(.top, 8)
            Text("WHAT ARE YOU AIMING FOR?")
                .font(.system(size: 11, weight: .semibold)).tracking(1.6)
                .foregroundStyle(Color.rafeSub.opacity(0.7)).padding(.top, room.isShort ? 12 : 20)
            goals.padding(.top, 8)
            // Continue waits for this answer, so nothing may stand over it.
            if room.isShort { LivePill().padding(.top, 14) }
            Spacer(minLength: 10)
        } footer: {
            if !room.isShort { LivePill() }
            Button(action: onNext) {
                Text("Continue").font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(data.goal == nil ? Color.rafeSurf : Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Capsule().fill(data.goal == nil ? Color.rafeDisabled : Color.rafeBrand))
            }
            .disabled(data.goal == nil)
            .padding(.top, 12).padding(.bottom, 24)
        }
    }
    private var greeting: String {
        let n = data.name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Your days & your aim" : "\(n), your days & your aim"
    }
    private var dial: some View {
        VStack(spacing: 6) {
            ZStack {
                ForEach(0..<4) { i in
                    Image(systemName: symbols[i])
                        .font(.system(size: room.isShort ? 30 : 40, weight: .medium))
                        .foregroundStyle(Color.rafeBrand)
                        .opacity(data.activity == i ? 1 : 0)
                        .scaleEffect(data.activity == i ? 1 : 0.8)
                        .offset(y: data.activity == i && stepBounce ? -5 : 0)
                }
            }
            .frame(height: room.isShort ? 44 : 70)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.rafeTrack).frame(height: 4)
                    Capsule().fill(Color.rafeBrand).frame(height: 4)
                        .scaleEffect(x: CGFloat(data.activity) / 3.0, y: 1, anchor: .leading)
                        .animation(.rafeSpring, value: data.activity)
                    HStack {
                        ForEach(0..<4) { i in
                            Button { select(i) } label: {
                                Circle()
                                    .fill(data.activity == i ? Color.rafeBrand : Color.rafeSurf)
                                    .overlay(Circle().strokeBorder(
                                        data.activity == i ? Color.rafeBrand : Color.rafeTrack,
                                        lineWidth: 2))
                                    .frame(width: 20, height: 20)
                                    .scaleEffect(data.activity == i ? 1.25 : 1)
                            }
                            .buttonStyle(.rafePress)
                            if i < 3 { Spacer() }
                        }
                    }
                    .frame(width: g.size.width, height: g.size.height, alignment: .center)
                    .offset(y: g.size.height / 2 - 10)
                }
            }
            .frame(height: 24)
            Text(names[data.activity])
                .font(.themeSerif(size: 14, weight: .semibold).italic())
                .foregroundStyle(Color.rafeSub)
                .padding(.top, room.isShort ? 2 : 8)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, room.isShort ? 14 : 20)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.rafeOat))
    }
    @State private var stepBounce = false
    private func select(_ i: Int) {
        RafeFeedback.haptic(.soft())
        withAnimation(.rafeSpring) { data.activity = i }
        stepBounce = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.rafeFade) { stepBounce = false }
        }
    }
    private var goals: some View {
        let stage = RafeGoalPolicy.lifeStage(for: data.stage)
        let babyAgeWeeks = stage == .breastfeeding
            ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            : nil
        let canLose = RafeGoalPolicy.allows(.loseWeight, for: stage, babyAgeWeeks: babyAgeWeeks)
        return HStack(spacing: 10) {
            if canLose {
                goalCard("Lose", symbol: "arrow.down.right", value: -400)
            }
            goalCard("Maintain", symbol: "scalemass", value: 0)
            goalCard("Gain", symbol: "leaf", value: 200)
        }
    }
    private func goalCard(_ title: String, symbol: String, value: Int) -> some View {
        let sel = data.goal == value
        return Button {
            RafeFeedback.haptic(.soft())
            withAnimation(.rafeSpring) { data.goal = value }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                    .symbolEffect(.bounce, value: sel)
                Text(title).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
            }
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(sel ? Color.rafeSelCard : Color.rafeOat))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(sel ? Color.rafeBrand : .clear, lineWidth: 1.6))
        }
        .buttonStyle(.rafePress)
    }
}