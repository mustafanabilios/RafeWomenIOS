import SwiftUI
import SwiftData
import UIKit

private enum PullMotion {
    static let follow = Animation.interactiveSpring(response: 0.22, dampingFraction: 0.86)
    static let settle = Animation.spring(response: 0.45, dampingFraction: 0.82, blendDuration: 0.25)
    static let bloom = Animation.spring(response: 0.50, dampingFraction: 0.72, blendDuration: 0.15)
    static let fold = Animation.spring(response: 0.42, dampingFraction: 0.90, blendDuration: 0.20)
    static let stagger = 0.045
    static let depthScale: CGFloat = 0.05
    static let depthBlur: CGFloat = 3
    static let veil = 0.35
    static let span: CGFloat = 140
    static let open: CGFloat = 78
    static let dampK: CGFloat = 260
    static let grow = AnyTransition.scale(scale: 0.55, anchor: .bottom).combined(with: .opacity)

    @MainActor static func anim(_ a: Animation) -> Animation { reduce ? .easeInOut(duration: 0.18) : a }

    @MainActor static var reduce = false
    static func damped(_ raw: CGFloat) -> CGFloat { raw / (1 + raw / dampK) }
}

struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

private struct PullSproutStem: Shape {
    var progress: CGFloat
    var velocity: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(progress, velocity) }
        set {
            progress = newValue.first
            velocity = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let p = min(max(progress, 0), 1)
        let bend = min(max(velocity * 0.035, -6), 6)
        let bottom = CGPoint(x: rect.midX, y: rect.maxY)
        let tip = CGPoint(x: rect.midX, y: rect.maxY - rect.height * p)
        let control = CGPoint(x: rect.midX + bend, y: (bottom.y + tip.y) * 0.5)
        var path = Path()
        path.move(to: bottom)
        path.addQuadCurve(to: tip, control: control)
        return path
    }
}

struct SproutMark: View {
    var progress: CGFloat
    var velocity: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let p = min(max(progress, 0), 1)
        ZStack(alignment: .bottom) {
            PullSproutStem(progress: p, velocity: velocity)
                .stroke(Color.rafeBrand, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .frame(width: 20, height: 14 * p)
                .animation(reduce ? nil : PullMotion.anim(PullMotion.follow), value: p)
            ZStack {
                ForEach(0..<5, id: \.self) { j in
                    Ellipse()
                        .fill(Color.rafeAccent)
                        .frame(width: 8, height: 12)
                        .offset(y: -8)
                        .rotationEffect(.degrees(Double(j) * 72))
                }
                Circle().fill(Color.rafeButter).frame(width: 5, height: 5)
            }
            .opacity(p > 0.55 ? 1 : 0)
            .offset(y: -14 * p)
        }
        .frame(width: 26, height: 34, alignment: .bottom)
    }
}

struct PullScrollBounceDisabler: UIViewRepresentable {
    final class Coordinator {
        var applied = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView { UIView(frame: .zero) }

    func updateUIView(_ uiView: UIView, context: Context) {
        let coordinator = context.coordinator
        guard !coordinator.applied else { return }
        DispatchQueue.main.async {
            guard !coordinator.applied else { return }
            var ancestor = uiView.superview
            while let view = ancestor {
                if let scrollView = view as? UIScrollView {
                    scrollView.bounces = false
                    scrollView.alwaysBounceVertical = false
                    scrollView.alwaysBounceHorizontal = false
                    coordinator.applied = true
                    return
                }
                ancestor = view.superview
            }
        }
    }
}

struct PullToSearch: ViewModifier {
    @Binding var showHistory: Bool
    @State private var raw: CGFloat = 0
    @State private var stemVelocity: CGFloat = 0
    @State private var atTop = true
    @State private var crossed = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var damped: CGFloat { PullMotion.damped(max(raw, 0)) }
    private var progress: CGFloat { min(damped / PullMotion.span, 1) }
    private var sproutProgress: CGFloat {
        reduce && progress > 0.55 ? 1 : progress
    }

    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: "pullspace")
            .background(GeometryReader { geometry in
                Color.clear.preference(
                    key: ScrollOffsetKey.self,
                    value: geometry.frame(in: .named("pullspace")).minY
                )
            })
            .onPreferenceChange(ScrollOffsetKey.self) { value in
                let isAtTop = value >= -2
                guard isAtTop != atTop else { return }
                atTop = isAtTop
            }
            .offset(y: showHistory ? 0 : damped)
            .overlay(alignment: .top) {
                if !showHistory {
                    VStack(spacing: 2) {
                        SproutMark(progress: sproutProgress, velocity: stemVelocity)
                        Text("release to open your history")
                            .font(.themeSerif(size: 11, weight: .medium).italic())
                            .foregroundStyle(Color.rafeSub)
                            .opacity(progress > 0.55 ? 1 : 0)
                    }
                    .scaleEffect(crossed && !reduce ? 1.06 : 1)
                    .animation(PullMotion.anim(PullMotion.bloom), value: crossed)
                    .padding(.top, 6)
                    .allowsHitTesting(false)
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        guard !showHistory, atTop, value.translation.height > 0 else { return }
                        raw = value.translation.height
                        stemVelocity = value.predictedEndTranslation.height - value.translation.height
                        if !crossed, progress > 0.55 {
                            crossed = true
                            if !reduce {
                                RafeFeedback.haptic(.selection)
                            }
                        }
                    }
                    .onEnded { _ in
                        let shouldOpen = !showHistory && atTop && damped > PullMotion.open
                        crossed = false
                        stemVelocity = 0
                        if shouldOpen {
                            if reduce {
                                raw = 0
                                showHistory = true
                            } else {
                                raw = 0
                                withAnimation(PullMotion.anim(PullMotion.settle)) { showHistory = true }
                            }
                        } else if reduce {
                            raw = 0
                        } else {
                            withAnimation(PullMotion.anim(PullMotion.fold)) { raw = 0 }
                        }
                    },
                including: atTop && !showHistory ? .all : .none
            )
    }
}

private struct DepthBackdrop: ViewModifier {
    let progress: CGFloat
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let depth = reduceMotion ? 0 : min(max(progress, 0), 1)
        return content
            .scaleEffect(1 - PullMotion.depthScale * depth)
            .blur(radius: PullMotion.depthBlur * depth)
            .overlay {
                Color.rafeLinen.opacity(PullMotion.veil * depth)
                    .allowsHitTesting(false)
            }
            .animation(PullMotion.anim(depth > 0 ? PullMotion.settle : PullMotion.fold), value: depth)
            .onAppear { PullMotion.reduce = reduceMotion }
            .onChange(of: reduceMotion) { _, value in PullMotion.reduce = value }
    }
}

extension View {
    func pullToSearchDepth(progress: CGFloat, reduceMotion: Bool) -> some View {
        modifier(DepthBackdrop(progress: progress, reduceMotion: reduceMotion))
    }
}

struct HistoryEntry: Identifiable {
    let id: UUID
    let name: String
    let when: String
    let kcal: Double
    let p: Double
    let c: Double
    let f: Double
    let fiber: Double?
    let grams: Double?
    let multiplier: Double
    let notes: String?

    /// The entry's calories for one reference serving, recovered from the
    /// amount it was logged with.
    var baseKcal: Int {
        Int((kcal / Swift.max(multiplier, 0.25)).rounded())
    }
}

private struct PetalBurst: View {
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var bloomed = false

    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                Ellipse()
                    .fill(index.isMultiple(of: 2) ? Color.rafeAccent : Color.rafeButter)
                    .frame(width: 6, height: 10)
                    .offset(y: bloomed ? -15 : 0)
                    .rotationEffect(.degrees(Double(index) * 60))
                    .scaleEffect(bloomed ? 1 : 0.4)
                    .opacity(bloomed ? 0 : 1)
            }
        }
        .frame(width: 34, height: 34)
        .onAppear {
            guard !reduce else { onComplete(); return }
            withAnimation(PullMotion.anim(PullMotion.bloom)) { bloomed = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                onComplete()
            }
        }
    }
}

struct HistoryPanel: View {
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    @Binding var show: Bool
    @Environment(\.modelContext) private var ctx
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Query(sort: [SortDescriptor(\Meal.createdAt, order: .reverse)]) private var meals: [Meal]
    @State private var q = ""
    @State private var period: MealType = Self.byHour()
    @State private var planted: String? = nil
    @State private var plantedKeys: Set<String> = []
    @State private var burstingKeys: Set<String> = []
    @State private var rowsAppeared = false
    @State private var choosing: HistoryEntry? = nil
    @State private var holdingKey: String? = nil
    @State private var didTriggerHold = false
    @State private var hintKey: String? = nil
    @AppStorage("rafe.relog.holdHintShown") private var holdHintShown = false

    static func byHour() -> MealType {
        switch Calendar.current.component(.hour, from: .now) {
        case ..<11: .breakfast
        case ..<17: .lunch
        case ..<22: .dinner
        default: .snack
        }
    }

    private var entries: [HistoryEntry] {
        var seen = Set<String>()
        var output: [HistoryEntry] = []

        let latestFirst = meals.sorted { effectiveDate($0) > effectiveDate($1) }
        for meal in latestFirst {
            let key = RootNorm.key(meal.title)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            let notes = meal.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
            let grams = meal.portionGramsPerServing
            output.append(HistoryEntry(
                id: meal.id,
                name: meal.title,
                when: "\(Self.dateFormatter.string(from: effectiveDate(meal))) · \(meal.mealType.title)",
                kcal: meal.calories,
                p: meal.proteinGrams,
                c: meal.carbohydrateGrams,
                f: meal.fatGrams,
                fiber: meal.fiberGrams,
                grams: grams,
                multiplier: meal.portionMultiplier,
                notes: notes
            ))
            if output.count >= 100 { break }
        }

        let normalizedQuery = RootNorm.key(q)
        guard !normalizedQuery.isEmpty else { return output }
        let queryTokens = tokens(in: normalizedQuery)
        return output.filter { entry in
            let normalizedName = RootNorm.key(entry.name)
            if normalizedName.contains(normalizedQuery) { return true }
            let nameTokens = tokens(in: normalizedName)
            return !queryTokens.isEmpty && queryTokens.allSatisfy { queryToken in
                nameTokens.contains { levenshtein(queryToken, $0) <= 2 }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            periodChips
            searchField
            ScrollView {
                VStack(spacing: 0) {
                    if rowsAppeared || reduce {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            row(entry)
                                .transition(PullMotion.grow)
                                .animation(
                                    reduce ? nil : PullMotion.anim(PullMotion.bloom)
                                        .delay(Double(index) * PullMotion.stagger),
                                    value: rowsAppeared
                                )
                        }
                    }
                    if entries.isEmpty {
                        Text("the meadow remembers nothing yet — log your first plate.")
                            .font(.themeSerif(size: 12, weight: .medium).italic())
                            .foregroundStyle(Color.rafeSub)
                            .padding(.top, 30)
                    }
                }
                .padding(.horizontal, 18)
            }
            .scrollBounceBehavior(.basedOnSize)

            if let planted {
                Text(planted)
                    .font(.themeSerif(size: 11.5, weight: .medium).italic())
                    .foregroundStyle(Color.rafeBrand)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Color.rafeLinen)
                .ignoresSafeArea(edges: .top)
        )
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .onAppear {
            PullMotion.reduce = reduce
            if reduce {
                rowsAppeared = true
            } else {
                withAnimation(PullMotion.anim(PullMotion.bloom)) { rowsAppeared = true }
            }
        }
        .sheet(item: $choosing) { entry in
            PortionPickerSheet(
                title: "How much did you eat?",
                subtitle: "One serving is \(entry.baseKcal) kcal — slide to match your plate.",
                baseKcal: entry.baseKcal,
                initialMultiplier: entry.multiplier,
                confirmTitle: "Add to \(period.title)",
                confirmDisabledWhenUnchanged: false
            ) { multiplier in
                plant(entry, amount: multiplier)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.rafeBrand.opacity(0.1)))
            Text("Your Log History")
                .font(.themeSerif(size: 18, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Spacer()
            Button { close() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.rafeSub)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.rafeOat))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 56)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    if value.translation.height < -80 { close() }
                }
        )
    }

    private var periodChips: some View {
        HStack(spacing: 6) {
            ForEach(MealType.allCases) { mealType in
                Button { period = mealType } label: {
                    Text(mealType.title).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(period == mealType ? Color.rafeOnBrand : Color.rafeSub)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(period == mealType ? Color.rafeBrand : Color.rafeOat))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.rafeSub)
            TextField("search your plates…", text: $q)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.rafeStroke)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(Capsule().fill(Color.rafeOat))
        .padding(.horizontal, 18)
        .padding(.top, 12)
    }

    private func row(_ entry: HistoryEntry) -> some View {
        let key = RootNorm.key(entry.name)
        let isPlanted = plantedKeys.contains(key)
        return HStack(spacing: 10) {
            SproutStem()
                .stroke(Color.rafeBrand, style: .init(lineWidth: 1.6, lineCap: .round))
                .frame(width: 13, height: 17)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(entry.when)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .lineLimit(1)
                    PortionBadge(multiplier: entry.multiplier, gramsPerServing: entry.grams)
                    Text("\(Int(entry.kcal.rounded())) kcal")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .fixedSize()
                }
                if hintKey == key {
                    Text("Hold + to choose the amount")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Color.rafeBrand)
                        .transition(.opacity)
                }
            }
            Spacer(minLength: 0)
            plusButton(entry, key: key, isPlanted: isPlanted)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.rafeTrack.opacity(0.5)).frame(height: 1)
        }
    }

    /// A tap re-logs the food with its original amount; holding it opens the
    /// slider so another amount can be chosen.
    private func plusButton(_ entry: HistoryEntry, key: String, isPlanted: Bool) -> some View {
        let held = holdingKey == key
        return Image(systemName: isPlanted ? "checkmark" : "plus")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(isPlanted ? Color.rafeOnBrand : Color.rafeStroke)
            .frame(width: 32, height: 32)
            .background(Circle().fill(isPlanted ? Color.rafeBrand : Color.rafeAccentSoft))
            .scaleEffect(held ? 0.88 : 1)
            .animation(.easeOut(duration: 0.18), value: held)
            .contentShape(Circle())
            .onLongPressGesture(
                minimumDuration: 0.4,
                maximumDistance: 24,
                perform: { chooseAmount(for: entry) },
                onPressingChanged: { isPressing in
                    if isPressing {
                        didTriggerHold = false
                        holdingKey = key
                    } else if holdingKey == key {
                        holdingKey = nil
                    }
                }
            )
            .onTapGesture {
                guard !didTriggerHold else { return }
                plant(entry)
            }
            .overlay {
                if burstingKeys.contains(key), !reduce {
                    PetalBurst {
                        withAnimation(PullMotion.anim(PullMotion.bloom)) {
                            _ = burstingKeys.remove(key)
                            _ = plantedKeys.insert(key)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(isPlanted ? "Already replanted" : "Replant \(entry.name) into \(period.title)")
            .accessibilityAction {
                guard !isPlanted else { return }
                plant(entry)
            }
            .accessibilityAction(named: Text("Choose amount")) {
                chooseAmount(for: entry)
            }
    }

    /// Opens the slider for a past entry. That entry itself never changes.
    private func chooseAmount(for entry: HistoryEntry) {
        let key = RootNorm.key(entry.name)
        guard !plantedKeys.contains(key), !burstingKeys.contains(key) else { return }
        didTriggerHold = true
        holdingKey = nil
        holdHintShown = true
        RafeFeedback.haptic(.light(0.6))
        choosing = entry
    }

    /// One quiet nudge, on the first plain + tap, that a hold picks an amount.
    private func showHoldHint(for key: String) {
        guard !holdHintShown else { return }
        holdHintShown = true
        withAnimation(PullMotion.anim(PullMotion.bloom)) { hintKey = key }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            withAnimation(.easeOut(duration: 0.35)) { hintKey = nil }
        }
    }

    private func plant(_ entry: HistoryEntry, amount: Double? = nil) {
        let key = RootNorm.key(entry.name)
        guard !plantedKeys.contains(key), !burstingKeys.contains(key) else { return }
        let base = Swift.max(entry.multiplier, 0.25)
        let multiplier = amount.map { ServingMath.steps[ServingMath.index($0)] } ?? base
        let scale = multiplier / base
        let meal = Meal(
            createdAt: .now,
            mealType: period,
            title: entry.name,
            calories: scale == 1 ? entry.kcal : (entry.kcal * scale).rounded(),
            proteinGrams: scale == 1 ? entry.p : (entry.p * scale).rounded(),
            carbohydrateGrams: scale == 1 ? entry.c : (entry.c * scale).rounded(),
            fatGrams: scale == 1 ? entry.f : (entry.f * scale).rounded(),
            fiberGrams: entry.fiber.map { scale == 1 ? $0 : ($0 * scale).rounded() },
            notes: entry.notes,
            servingMultiplier: multiplier
        )
        do {
            try MealRepository(modelContext: ctx).add(meal)
            RafeFeedback.moment(.light(0.8), .save)
            if amount == nil { showHoldHint(for: key) }
            let line = "planted “\(entry.name)” into \(period.title.lowercased()) 🌿"
            if reduce {
                plantedKeys.insert(key)
                planted = line
            } else {
                withAnimation(PullMotion.anim(PullMotion.bloom)) {
                    burstingKeys.insert(key)
                    planted = line
                }
            }
        } catch {
            let line = "Rafe couldn't replant that plate just now."
            if reduce {
                planted = line
            } else {
                withAnimation(PullMotion.anim(PullMotion.fold)) { planted = line }
            }
        }
    }

    private func effectiveDate(_ meal: Meal) -> Date {
        meal.isPantryTemplate ? (meal.pantrySavedAt ?? meal.createdAt) : meal.createdAt
    }

    private func tokens(in value: String) -> [String] {
        value.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    private func levenshtein(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        var previous = Array(0...b.count)
        for (i, left) in a.enumerated() {
            var current = [i + 1] + Array(repeating: 0, count: b.count)
            for (j, right) in b.enumerated() {
                current[j + 1] = min(
                    previous[j + 1] + 1,
                    current[j] + 1,
                    previous[j] + (left == right ? 0 : 1)
                )
            }
            previous = current
        }
        return previous[b.count]
    }

    private func close() {
        if reduce {
            show = false
        } else {
            withAnimation(PullMotion.anim(PullMotion.fold)) { show = false }
        }
    }
}
