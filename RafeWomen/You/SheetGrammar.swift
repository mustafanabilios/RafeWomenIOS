import SwiftUI
import UIKit

// MARK: Reusable sheet grammar
enum SheetMark: Equatable {
    case pathWalk(path: Path, color: Color)
    case hillBreathe(path: Path, color: Color)
    case seasonLoop(icons: [String], accent: Color)
    case `static`(system: String, tint: Color)
}

struct SheetGrammar<Options: View>: View {
    let question: String
    let mark: SheetMark
    let options: (@escaping (String) -> Void) -> Options

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var echo: String?
    @State private var walkTrigger = 0

    init(
        question: String,
        mark: SheetMark,
        @ViewBuilder options: @escaping (@escaping (String) -> Void) -> Options
    ) {
        self.question = question
        self.mark = mark
        self.options = options
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                // Shared with every Rafe popup — see DesignSystem/RafeSheet.swift.
                RafeSheetGrabber()
                SheetMarkView(mark: mark, reduceMotion: reduceMotion, walkTrigger: walkTrigger)
                    .frame(height: 56)
                    .padding(.top, 10)
                RafeSheetTitle(verbatim: question)
                    .padding(.top, 4)
                options(confirm)
                    .padding(.top, 14)
                    .padding(.horizontal, 22)
                Group {
                    if let echo {
                        Text(echo)
                            .font(.themeSerif(size: 13.5, weight: .semibold).italic())
                            .foregroundStyle(Color.rafeBrand)
                            .multilineTextAlignment(.center)
                            .padding(.top, 12)
                            .transition(.opacity)
                    } else {
                        Color.clear.frame(height: 14)
                    }
                }
                .padding(.bottom, 26)
            }
            .frame(maxWidth: .infinity)
        }
        .rafeSheetSurface()
        // The handle above is Rafe's own; the system would add a second one.
        .presentationDragIndicator(.hidden)
    }

    private func confirm(_ line: String) {
        if case .pathWalk = mark { walkTrigger += 1 }
        withAnimation(.rafeFade) { echo = line }
        SheetEcho.fire(line, dismiss: dismiss)
    }
}

struct SheetMarkView: View {
    let mark: SheetMark
    let reduceMotion: Bool
    let walkTrigger: Int
    @State private var progress: CGFloat = 0
    @State private var breathing = false

    var body: some View {
        Group {
            switch mark {
            case .pathWalk(let path, let color):
                GeometryReader { _ in
                    ZStack(alignment: .topLeading) {
                        path.stroke(color.opacity(0.30), style: StrokeStyle(lineWidth: 2, dash: [3, 5]))
                        path.trimmedPath(from: 0, to: reduceMotion ? 1 : progress)
                            .stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                        if reduceMotion {
                            Circle().fill(Color.rafeAccent).frame(width: 10, height: 10)
                                .position(x: 60, y: 17)
                        } else if let point = path.trimmedPath(from: 0, to: max(progress, 0.001)).currentPoint {
                            Circle().fill(Color.rafeAccent).frame(width: 10, height: 10).position(point)
                        }
                    }
                    .frame(width: 120, height: 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .onChange(of: walkTrigger) { _, _ in
                    guard !reduceMotion else { return }
                    progress = 0
                    withAnimation(.rafeDraw) { progress = 1 }
                }
            case .hillBreathe(let path, let color):
                path.stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    .frame(width: 120, height: 34)
                    .scaleEffect(reduceMotion ? 1.04 : (breathing ? 1.04 : 1.0))
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                            breathing = true
                        }
                    }
            case .seasonLoop(let icons, let accent):
                TimelineView(.periodic(from: .now, by: 2.0)) { context in
                    let count = max(icons.count, 1)
                    let current = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate / 2) % count
                    ZStack {
                        ForEach(Array(icons.enumerated()), id: \.offset) { index, icon in
                            Image(systemName: icon)
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(accent)
                                .opacity(current == index ? 1 : 0)
                                .rotationEffect(.degrees(current == index ? 0 : 20))
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: current)
                        }
                    }
                }
            case .static(let system, let tint):
                Image(systemName: system)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(tint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SheetOption: View {
    let icon: String
    let title: String
    let caption: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.rafeAccentSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Color.rafeStroke)
                    Text(caption).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.rafeSub)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.rafeBrand)
                        .font(.system(size: 18, weight: .semibold))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(selected ? Color.rafeAccentSoft : Color.rafeOat))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Color.rafeAccent : .clear, lineWidth: 1.4))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.rafePress)
    }
}

// MARK: Activity costume
struct ActivitySheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var picked = 0

    private let options: [(icon: String, title: String, caption: String, echo: String)] = [
        ("figure.stand", "Mostly resting", "desk days, short strolls", "Mostly resting — we’ll keep everything gentle."),
        ("figure.walk", "Lightly active", "walks most days", "Lightly active — a little more room, gently."),
        ("figure.run", "Moderately active", "workouts 3–4× a week", "Moderately moving — your target rises with you."),
        ("figure.strengthtraining.traditional", "Very active", "training most days", "Very active — fuel to match your fire.")
    ]

    var body: some View {
        SheetGrammar(question: "How does your week usually move?",
                     mark: .pathWalk(path: Self.walkPath, color: Color.rafeBrand)) { confirm in
            VStack(spacing: 9) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    SheetOption(icon: option.icon, title: option.title, caption: option.caption,
                                selected: picked == index) {
                        picked = index
                        data.activity = index
                        data.persist()
                        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                        confirm(option.echo)
                    }
                }
            }
        }
        .onAppear { picked = min(max(data.activity, 0), options.count - 1) }
    }

    private static var walkPath: Path {
        Path { path in
            path.move(to: CGPoint(x: 8, y: 28))
            path.addCurve(to: CGPoint(x: 60, y: 14), control1: CGPoint(x: 25, y: 28), control2: CGPoint(x: 40, y: 8))
            path.addCurve(to: CGPoint(x: 112, y: 28), control1: CGPoint(x: 80, y: 20), control2: CGPoint(x: 95, y: 32))
        }
    }
}

// MARK: Goal costume
struct GoalSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var picked = 1

    private let choices: [(value: Int, icon: String, title: String, caption: String, echo: String)] = [
        (-400, "figure.roll", "Lose weight", "a gentle deficit — never a cliff", "Gentle loss — never a cliff."),
        (0, "scalemass", "Maintain", "your weight, respected", "Steady — your weight, respected."),
        (200, "figure.climbing", "Gain gently", "surplus with care", "Growing, softly — surplus with care.")
    ]

    private var availableChoiceIndices: [Int] {
        let stage = RafeGoalPolicy.lifeStage(for: data.stage)
        let babyAgeWeeks = stage == .breastfeeding
            ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            : nil
        return choices.indices.filter { index in
            choices[index].value != -400 || RafeGoalPolicy.allows(.loseWeight, for: stage, babyAgeWeeks: babyAgeWeeks)
        }
    }

    var body: some View {
        SheetGrammar(question: "What are we tending toward?",
                     mark: .hillBreathe(path: Self.hillPath, color: Color.rafeBrand)) { confirm in
            VStack(spacing: 9) {
                ForEach(availableChoiceIndices, id: \.self) { index in
                    let option = choices[index]
                    SheetOption(icon: option.icon, title: option.title, caption: option.caption,
                                selected: picked == index) {
                        picked = index
                        data.goal = option.value
                        data.persist()
                        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                        confirm(option.echo)
                    }
                }
            }
        }
        .onAppear {
            let stage = RafeGoalPolicy.lifeStage(for: data.stage)
            let babyAgeWeeks = stage == .breastfeeding
                ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
                : nil
            let safeValue = RafeGoalPolicy.normalizedGoalValue(data.goal, for: stage, babyAgeWeeks: babyAgeWeeks) ?? 0
            picked = choices.firstIndex(where: { $0.value == safeValue }) ?? 1
        }
    }

    private static var hillPath: Path {
        Path { path in
            path.move(to: CGPoint(x: 8, y: 26))
            path.addCurve(to: CGPoint(x: 60, y: 10), control1: CGPoint(x: 25, y: 26), control2: CGPoint(x: 40, y: 10))
            path.addCurve(to: CGPoint(x: 112, y: 26), control1: CGPoint(x: 80, y: 10), control2: CGPoint(x: 95, y: 26))
        }
    }
}

// MARK: Stage costume with an internal editor
struct StageSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var selected: RafeOnboardingData.Stage?
    @State private var cycleStart = Date()
    @State private var pregnancyWeek = 12.0
    @State private var feeding = "Breast"

    private let icons = ["sun.max.fill", "drop.fill", "heart.fill", "leaf.fill"]

    var body: some View {
        SheetGrammar(question: "Which season are you in?",
                     mark: .seasonLoop(icons: icons, accent: Color.rafeClay)) { confirm in
            VStack(spacing: 9) {
                ForEach(RafeOnboardingData.Stage.allCases) { stage in
                    SheetOption(icon: icon(for: stage), title: stage.title,
                                caption: caption(for: stage), selected: selected == stage) {
                        selected = stage
                        if stage == .normal {
                            saveStage(stage, confirm: confirm)
                        }
                    }
                }
                if let selected, selected != .normal {
                    subEditor(for: selected, confirm: confirm)
                }
            }
        }
        .onAppear {
            selected = data.stage
            cycleStart = data.cycleStart ?? Date()
            pregnancyWeek = min(max(data.week, 4), 40)
            feeding = data.feed
        }
    }

    private func icon(for stage: RafeOnboardingData.Stage) -> String {
        switch stage {
        case .normal: "leaf.fill"
        case .cycle: "drop.fill"
        case .pregnant: "heart.fill"
        case .breast: "figure.2.and.child.holdinghands"
        }
    }

    private func caption(for stage: RafeOnboardingData.Stage) -> String {
        switch stage {
        case .normal: "no cycle tracking — steady and kind"
        case .cycle: "your rhythm, honored week by week"
        case .pregnant: "every trimester, with care"
        case .breast: "you feed them; we make sure you’re fed"
        }
    }

    @ViewBuilder
    private func subEditor(for stage: RafeOnboardingData.Stage, confirm: @escaping (String) -> Void) -> some View {
        VStack(spacing: 8) {
            switch stage {
            case .cycle:
                DatePicker("Last period", selection: $cycleStart, displayedComponents: .date)
                    .labelsHidden()
                    .tint(Color.rafeBrand)
            case .pregnant:
                VStack(spacing: 4) {
                    Slider(value: $pregnancyWeek, in: 4...40, step: 1).tint(Color.rafeBrand)
                    Text("Week \(Int(pregnancyWeek))")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.rafeSub)
                }
            case .breast:
                HStack(spacing: 8) {
                    ForEach(["Breast", "Formula", "Mixed"], id: \.self) { option in
                        Button { feeding = option } label: {
                            Text(option).lineLimit(1).minimumScaleFactor(0.8)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(feeding == option ? Color.rafeOnBrand : Color.rafeSub)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(feeding == option ? Color.rafeBrand : Color.rafeOat))
                        }
                        .buttonStyle(.rafePress)
                    }
                }
            case .normal:
                EmptyView()
            }
            Button {
                saveStage(stage, confirm: confirm)
            } label: {
                Text("Save stage").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(Color.rafeBrand))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeOat))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func saveStage(_ stage: RafeOnboardingData.Stage, confirm: @escaping (String) -> Void) {
        data.stage = stage
        let lifeStage = RafeGoalPolicy.lifeStage(for: stage)
        let babyAgeWeeks = lifeStage == .breastfeeding
            ? RafeGoalPolicy.onboardingBabyAgeWeeks(data.babyAge)
            : nil
        data.goal = RafeGoalPolicy.normalizedGoalValue(
            data.goal,
            for: lifeStage,
            babyAgeWeeks: babyAgeWeeks
        )
        switch stage {
        case .normal:
            break
        case .cycle:
            data.cycleStart = cycleStart
        case .pregnant:
            data.week = pregnancyWeek
        case .breast:
            data.feed = feeding
        }
        data.persist()
        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
        let echo: String
        switch stage {
        case .normal: echo = "Everyday balance — steady and kind."
        case .cycle: echo = "Cycle-aware — your rhythm, honored."
        case .pregnant: echo = "Pregnancy — every trimester, with care."
        case .breast: echo = "Nursing — you feed them; we make sure you’re fed."
        }
        confirm(echo)
    }
}

extension Notification.Name {
    static let rafeSheetEcho = Notification.Name("rafeSheetEcho")
}


enum SheetEcho {
    static func fire(_ line: String, dismiss: DismissAction) {
        Task { @MainActor in RafeFeedback.haptic(.rigid(0.3)) }
        NotificationCenter.default.post(name: .rafeSheetEcho, object: line)
        let instant = UIAccessibility.isReduceMotionEnabled
        DispatchQueue.main.asyncAfter(deadline: .now() + (instant ? 0.1 : 0.85)) {
            dismiss()
        }
    }
}
