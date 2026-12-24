import SwiftUI
import SwiftData
import UIKit
import Observation

extension Notification.Name {
    static let rafeOpenWaterExperience = Notification.Name("rafeOpenWaterExperience")
}

// MARK: - Geometry (design space 200 × 420, stretched to any rect)

private enum B {
    static let W: CGFloat = 200, H: CGFloat = 420
    static func x(_ v: CGFloat, _ r: CGRect) -> CGFloat { r.minX + v / W * r.width }
    static func y(_ v: CGFloat, _ r: CGRect) -> CGFloat { r.minY + v / H * r.height }
    static func outer(_ r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x(80, r), y: y(40, r)))
        p.addLine(to: CGPoint(x: x(80, r), y: y(86, r)))
        p.addCurve(to: CGPoint(x: x(36, r), y: y(152, r)),
                   control1: CGPoint(x: x(80, r), y: y(104, r)),
                   control2: CGPoint(x: x(36, r), y: y(118, r)))
        p.addLine(to: CGPoint(x: x(36, r), y: y(368, r)))
        p.addCurve(to: CGPoint(x: x(100, r), y: y(410, r)),
                   control1: CGPoint(x: x(36, r), y: y(396, r)),
                   control2: CGPoint(x: x(58, r), y: y(410, r)))
        p.addCurve(to: CGPoint(x: x(164, r), y: y(368, r)),
                   control1: CGPoint(x: x(142, r), y: y(410, r)),
                   control2: CGPoint(x: x(164, r), y: y(396, r)))
        p.addLine(to: CGPoint(x: x(164, r), y: y(152, r)))
        p.addCurve(to: CGPoint(x: x(120, r), y: y(86, r)),
                   control1: CGPoint(x: x(164, r), y: y(118, r)),
                   control2: CGPoint(x: x(120, r), y: y(104, r)))
        p.addLine(to: CGPoint(x: x(120, r), y: y(40, r)))
        p.closeSubpath()
        return p
    }
    static func inner(_ r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x(82, r), y: y(44, r)))
        p.addLine(to: CGPoint(x: x(82, r), y: y(86, r)))
        p.addCurve(to: CGPoint(x: x(40, r), y: y(150, r)),
                   control1: CGPoint(x: x(82, r), y: y(102, r)),
                   control2: CGPoint(x: x(40, r), y: y(116, r)))
        p.addLine(to: CGPoint(x: x(40, r), y: y(368, r)))
        p.addCurve(to: CGPoint(x: x(100, r), y: y(404, r)),
                   control1: CGPoint(x: x(40, r), y: y(392, r)),
                   control2: CGPoint(x: x(60, r), y: y(404, r)))
        p.addCurve(to: CGPoint(x: x(160, r), y: y(368, r)),
                   control1: CGPoint(x: x(140, r), y: y(404, r)),
                   control2: CGPoint(x: x(160, r), y: y(392, r)))
        p.addLine(to: CGPoint(x: x(160, r), y: y(150, r)))
        p.addCurve(to: CGPoint(x: x(118, r), y: y(86, r)),
                   control1: CGPoint(x: x(160, r), y: y(116, r)),
                   control2: CGPoint(x: x(118, r), y: y(102, r)))
        p.addLine(to: CGPoint(x: x(118, r), y: y(44, r)))
        p.closeSubpath()
        return p
    }
    static let top: CGFloat = 44, bottom: CGFloat = 404
}

// MARK: - Wave (animatable phase + surface offset)

struct WaveShape: Shape {
    var phase: Double
    var surfaceY: CGFloat
    var amplitude: CGFloat
    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(phase, surfaceY) }
        set { phase = newValue.first; surfaceY = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        guard r.width > 1, r.height > 1 else { return Path() }
        var p = Path()
        let y0 = B.y(surfaceY, r), amp = amplitude / B.H * r.height
        let lambda = max(8, r.width / 1.7)
        p.move(to: CGPoint(x: r.minX, y: y0))
        var x = r.minX
        while x <= r.maxX {
            let t = (x - r.minX) / lambda
            let y = y0 + sin(t * 2 * .pi + phase) * amp
            p.addLine(to: CGPoint(x: x, y: y))
            x += 2
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

private struct WaveSurfaceShape: Shape {
    var phase: Double
    var surfaceY: CGFloat
    var amplitude: CGFloat

    func path(in r: CGRect) -> Path {
        guard r.width > 1, r.height > 1 else { return Path() }
        let y0 = B.y(surfaceY, r)
        let amp = amplitude / B.H * r.height
        let lambda = max(8, r.width / 1.7)
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: y0 + sin(phase) * amp))
        var x = r.minX
        while x <= r.maxX {
            let t = (x - r.minX) / lambda
            path.addLine(to: CGPoint(x: x, y: y0 + sin(t * 2 * .pi + phase) * amp))
            x += 2
        }
        return path
    }
}

// MARK: - The shared bottle

struct WaterBottleView: View {
    var level: Double
    var celebrateToken: Int = 0
    var showsBrand: Bool = true
    var cardVisible: Bool
    var reduceMotionOverride: Bool? = nil
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.rafeIsScrolling) private var isScrolling
    @AppStorage(WaterDiagnostics.waveBubblesKey) private var waveBubblesEnabled = true
    @State private var sheen: CGFloat = -0.6
    @State private var clock = WaveClock()

    /// Wave time that stops while paused, so the wave picks up exactly where
    /// it stopped instead of jumping ahead.
    private final class WaveClock {
        private var pausedAt: Date?
        private var offset: TimeInterval = 0

        func time(_ date: Date) -> TimeInterval {
            date.timeIntervalSinceReferenceDate - offset
        }

        func setPaused(_ paused: Bool, now: Date = .now) {
            if paused {
                if pausedAt == nil { pausedAt = now }
            } else if let pausedAt {
                offset += now.timeIntervalSince(pausedAt)
                self.pausedAt = nil
            }
        }
    }

    private var shouldReduceMotion: Bool { reduceMotionOverride ?? reduce }
    /// The wave holds still (on its current frame) while Home scrolls and in
    /// Low Power Mode, so scrolling gets every frame.
    private var paused: Bool {
        shouldReduceMotion || scenePhase != .active || !cardVisible
            || isScrolling || ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private var safeLevel: Double { level.isFinite ? min(max(level, 0), 1) : 0 }
    private var liquidColors: [Color] {
        if colorScheme == .dark {
            return [Color(red: 143.0 / 255, green: 216.0 / 255, blue: 224.0 / 255),
                    Color(red: 44.0 / 255, green: 110.0 / 255, blue: 122.0 / 255)]
        }
        return [Color(red: 124.0 / 255, green: 199.0 / 255, blue: 210.0 / 255),
                Color(red: 44.0 / 255, green: 110.0 / 255, blue: 122.0 / 255)]
    }

    var body: some View {
        Group {
            if waveBubblesEnabled {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
                    let time = clock.time(timeline.date)
                    bottleGeometry(phase: shouldReduceMotion ? 0 : time * 1.1,
                                   time: time,
                                   includesBubbles: !shouldReduceMotion,
                                   isPaused: paused)
                }
            } else {
                bottleGeometry(phase: 0, time: 0, includesBubbles: false, isPaused: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water bottle")
        .accessibilityValue("\(Int(safeLevel * 100)) percent of today's goal")
    }

    private func bottleGeometry(phase: Double, time: Double, includesBubbles: Bool, isPaused: Bool) -> some View {
        GeometryReader { geo in
            if geo.size.width < 2 || geo.size.height < 2 {
                Color.clear
            } else {
                let r = CGRect(origin: .zero, size: geo.size)
                let inner = B.inner(r)
                let surface = B.top + (1 - safeLevel) * (B.bottom - B.top)
                let liquidShape = WaveShape(phase: phase, surfaceY: surface, amplitude: 6)
                ZStack {
                    B.outer(r).path(in: r)
                        .fill(LinearGradient(colors: [.white.opacity(0.22),
                                                      Color.rafeAqua.opacity(0.08),
                                                      .white.opacity(0.16)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    liquidShape
                        .fill(LinearGradient(colors: liquidColors, startPoint: .top, endPoint: .bottom))
                        .opacity(0.95)
                        .clipShape(inner)
                        .animation(isPaused ? nil : .spring(response: 0.9, dampingFraction: 0.86), value: safeLevel)
                        .onAppear { WaterDiagnostics.log("WATER:wave-path") }
                    WaveSurfaceShape(phase: phase, surfaceY: surface, amplitude: 6)
                        .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .clipShape(inner)
                    ZStack {
                        inner.path(in: r)
                            .stroke(Color.rafeAquaDeep.opacity(0.22), lineWidth: 3)
                        if includesBubbles {
                            BubblesView(surface: surface, time: time)
                        }
                    }
                    .clipShape(inner)
                    .clipShape(liquidShape)
                    Capsule().fill(.white.opacity(0.16))
                        .frame(width: 7 / B.W * r.width, height: 0.52 * r.height)
                        .position(x: 0.27 * r.width, y: 0.60 * r.height)
                    Capsule().fill(.white.opacity(0.20))
                        .frame(width: 4 / B.W * r.width, height: 0.50 * r.height)
                        .position(x: 0.73 * r.width, y: 0.60 * r.height)
                    Rectangle().fill(LinearGradient(colors: [.clear, .white.opacity(0.32), .clear],
                                                    startPoint: .leading, endPoint: .trailing))
                        .frame(width: 0.30 * r.width)
                        .offset(x: sheen * r.width)
                        .opacity(celebrateToken == 0 ? 0 : 1)
                        .clipShape(B.outer(r))
                        .allowsHitTesting(false)
                    B.outer(r).path(in: r).stroke(Color.rafeInk.opacity(0.20), lineWidth: 2)
                    RoundedRectangle(cornerRadius: 9 / B.W * r.width, style: .continuous)
                        .fill(Color.rafeMint)
                        .frame(width: 40 / B.W * r.width, height: 30 / B.H * r.height)
                        .position(x: 0.5 * r.width, y: 19 / B.H * r.height)
                    if showsBrand && r.height > 200 {
                        VStack(spacing: 2) {
                            LeafGlyph().stroke(Color.rafeInk.opacity(0.30), lineWidth: 1.6)
                                .frame(width: 18, height: 18)
                            Text("rafe").font(.rafeSerif(17, .semibold).italic())
                                .foregroundStyle(Color.rafeInk.opacity(0.30))
                        }
                        .position(x: 0.5 * r.width, y: 0.86 * r.height)
                    }
                }
                .onChange(of: celebrateToken) { _, newToken in
                    guard !paused, newToken > 0 else { return }
                    sheen = -0.6
                    withAnimation(.easeInOut(duration: 1.3)) { sheen = 1.2 }
                }
                .onChange(of: paused) { _, isPaused in
                    clock.setPaused(isPaused)
                    if isPaused && !isScrolling { resetSheen() }
                }
            }
        }
        .onAppear { WaterDiagnostics.log("WATER:bottle-geometry") }
    }

    private func resetSheen() {
        guard sheen != -0.6 else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { sheen = -0.6 }
    }
}

private struct BubblesView: View {
    var surface: CGFloat
    var time: Double

    var body: some View {
        Canvas { context, size in
            let bubbleTime = (time * 20).rounded(.down) / 20
            let topY = size.height * min(max(surface / B.H, 0), 1)
            let bottomY = size.height * 0.96
            for index in 0..<4 {
                let seed = Double(index) * 1.37
                let period = 5.0 + seed
                let progress = (bubbleTime / period + seed).truncatingRemainder(dividingBy: 1)
                let y = bottomY - (bottomY - topY) * progress
                let x = size.width * (0.32 + 0.12 * Double(index)) + sin(bubbleTime + seed) * 6
                let radius = 2.0 + seed
                context.opacity = 0.45 * (1 - progress)
                context.fill(Ellipse().path(in: CGRect(x: x, y: y, width: radius, height: radius)),
                             with: .color(.white))
            }
        }
    }
}

private struct LeafGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   control1: CGPoint(x: r.minX, y: r.maxY * 0.55),
                   control2: CGPoint(x: r.minX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY),
                   control1: CGPoint(x: r.maxX, y: r.minY),
                   control2: CGPoint(x: r.maxX, y: r.maxY * 0.55))
        return p
    }
}

// MARK: - Existing water log, single source of truth

struct WaterAddOutcome: Equatable {
    var accepted: Bool
    var crossedHalf: Bool
    var crossedGoal: Bool
    var amountMilliliters: Int

    static let ignored = WaterAddOutcome(accepted: false, crossedHalf: false,
                                         crossedGoal: false, amountMilliliters: 0)
}

@MainActor @Observable
final class WaterStore {
    static let goalPreferenceKey = "rafe.water.dailyGoalMilliliters"
    static let rapidTapInterval: TimeInterval = 0.35

    private var storedGoal: Int
    var goal: Int { max(250, storedGoal) }
    private(set) var crossedHalf = false
    private(set) var crossedGoal = false
    private(set) var lastAddedAmount = 0
    private(set) var revision = 0

    @ObservationIgnored private var repository: WaterRepository?
    @ObservationIgnored private var defaults: UserDefaults
    @ObservationIgnored private var lastAddAt: Date?
    @ObservationIgnored private var lastAddedEntryID: UUID?
    @ObservationIgnored private var dataRevision = 0
    @ObservationIgnored private var cachedDataRevision = -1
    @ObservationIgnored private var cachedDay: Date?
    @ObservationIgnored private var cachedEntries: [WaterLog] = []
    @ObservationIgnored private var cachedTotalMilliliters = 0.0

    init(modelContext: ModelContext? = nil, defaultGoal: Int = 2000,
         defaults: UserDefaults = .standard) {
        WaterDiagnostics.log("WATER:store-init")
        self.defaults = defaults
        let storedGoal = defaults.object(forKey: Self.goalPreferenceKey) as? Int
        self.storedGoal = max(250, storedGoal ?? defaultGoal)
        if let modelContext { repository = WaterRepository(modelContext: modelContext) }
        WaterDiagnostics.log("WATER:store-init-ok")
    }

    func connect(modelContext: ModelContext, defaultGoal: Int) {
        repository = WaterRepository(modelContext: modelContext)
        migrateLegacySharedWaterIfNeeded()
        let storedGoal = defaults.object(forKey: Self.goalPreferenceKey) as? Int
        self.storedGoal = max(250, storedGoal ?? defaultGoal)
        refresh()
    }

    var entries: [WaterLog] {
        _ = revision
        loadTodaySnapshotIfNeeded()
        return cachedEntries
    }

    var consumedToday: Int {
        _ = revision
        loadTodaySnapshotIfNeeded()
        return roundedMilliliters(cachedTotalMilliliters)
    }

    private func loadTodaySnapshotIfNeeded(for date: Date = .now) {
        let day = Calendar.current.startOfDay(for: date)
        guard cachedDay != day || cachedDataRevision != dataRevision else { return }
        cachedEntries = (try? repository?.logs(on: date)) ?? []
        cachedTotalMilliliters = cachedEntries.reduce(0) { total, entry in
            let amount = entry.amountMilliliters
            guard amount.isFinite, amount > 0 else { return total }
            let next = total + amount
            return next.isFinite ? next : total
        }
        cachedDay = day
        cachedDataRevision = dataRevision
    }

    private func roundedMilliliters(_ total: Double) -> Int {
        guard total.isFinite, total > 0 else { return 0 }
        let rounded = total.rounded()
        guard rounded < Double(Int.max) else { return Int.max }
        return Int(rounded)
    }

    private func markDataChanged() {
        dataRevision &+= 1
        revision &+= 1
        if cachedDay == Calendar.current.startOfDay(for: .now) {
            cachedDataRevision = dataRevision
        }
    }

    var progress: Double {
        guard goal > 0 else { return 0 }
        return Double(consumedToday) / Double(goal)
    }

    var visualLevel: Double {
        let p = progress
        return p.isFinite ? min(max(p, 0), 1) : 0
    }

    func addWater(_ milliliters: Int, at date: Date = .now) -> WaterAddOutcome {
        WaterDiagnostics.log("WATER:add")
        guard milliliters > 0, let repository else {
            crossedHalf = false
            crossedGoal = false
            return .ignored
        }
        if let lastAddAt, date.timeIntervalSince(lastAddAt) < Self.rapidTapInterval {
            crossedHalf = false
            crossedGoal = false
            return .ignored
        }

        let before = Double(consumedToday) / Double(max(goal, 1))
        let entry: WaterLog
        do {
            entry = try repository.add(Double(milliliters), on: date)
        } catch {
            crossedHalf = false
            crossedGoal = false
            return .ignored
        }
        if cachedDay == Calendar.current.startOfDay(for: date) {
            cachedEntries.append(entry)
            cachedEntries.sort { $0.loggedAt > $1.loggedAt }
            let updatedTotal = cachedTotalMilliliters + Double(milliliters)
            if updatedTotal.isFinite { cachedTotalMilliliters = updatedTotal }
        }
        markDataChanged()
        let after = Double(consumedToday) / Double(max(goal, 1))
        crossedHalf = before < 0.5 && after >= 0.5
        crossedGoal = before < 1 && after >= 1
        lastAddAt = date
        lastAddedAmount = milliliters
        lastAddedEntryID = entry.id
        return WaterAddOutcome(accepted: true, crossedHalf: crossedHalf,
                               crossedGoal: crossedGoal, amountMilliliters: milliliters)
    }

    @discardableResult
    func undoLastAdd(on date: Date = .now) -> Bool {
        WaterDiagnostics.log("WATER:undo")
        guard let repository, let lastAddedEntryID else { return false }
        do {
            guard try repository.delete(id: lastAddedEntryID, on: date) else { return false }
            if cachedDay == Calendar.current.startOfDay(for: date),
               let removedEntry = cachedEntries.first(where: { $0.id == lastAddedEntryID }) {
                cachedEntries.removeAll { $0.id == lastAddedEntryID }
                let updatedTotal = cachedTotalMilliliters - removedEntry.amountMilliliters
                cachedTotalMilliliters = max(updatedTotal.isFinite ? updatedTotal : 0, 0)
            }
            self.lastAddedEntryID = nil
            lastAddedAmount = 0
            crossedHalf = false
            crossedGoal = false
            markDataChanged()
            return true
        } catch {
            return false
        }
    }

    func setGoal(_ milliliters: Int) {
        let newGoal = min(max(milliliters, 250), 8000)
        guard goal != newGoal else { return }
        storedGoal = newGoal
        defaults.set(newGoal, forKey: Self.goalPreferenceKey)
        crossedHalf = false
        crossedGoal = false
        revision &+= 1
    }

    private func migrateLegacySharedWaterIfNeeded() {
        WaterDiagnostics.log("WATER:migration-start")
        defer { WaterDiagnostics.log("WATER:migration-end") }
        let migrationKey = "rafe.water.legacyCounterMigrated.v1"
        let sharedDefaults = UserDefaults(suiteName: RafeWidgetKit.group) ?? .standard
        guard !sharedDefaults.bool(forKey: migrationKey), let repository else { return }
        let legacyGlasses = max(sharedDefaults.integer(forKey: RafeWidgetKit.waterKey), 0)
        let legacyMilliliters = Double(legacyGlasses) * 250
        let loggedMilliliters = repository.totalMilliliters(on: .now)
        guard legacyMilliliters.isFinite, loggedMilliliters.isFinite else { return }
        if legacyMilliliters > loggedMilliliters {
            do {
                try repository.add(legacyMilliliters - loggedMilliliters, on: .now)
            } catch {
                return
            }
        }
        sharedDefaults.set(true, forKey: migrationKey)
    }

    func refresh() {
        dataRevision &+= 1
        revision &+= 1
    }
}

// MARK: - Home card

struct WaterHomeCard: View {
    let consumed: Int
    let goal: Int
    let visualLevel: Double
    let celebrateToken: Int
    let glowToken: Int
    let isSource: Bool
    let heroAtScreen: Bool
    let heroNamespace: Namespace.ID
    var reduceMotionOverride: Bool? = nil
    var onOpen: () -> Void
    var onAdd: (Int) -> Void
    var onSqueeze: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var isSqueezed = false
    @State private var cardVisible = false

    private var reduceMotion: Bool { reduceMotionOverride ?? systemReduceMotion }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onOpen) {
                ZStack {
                    WaterGlowPulse(token: glowToken, reduceMotion: reduceMotion, isVisible: cardVisible && isSource)
                        .frame(width: 82, height: 110)
                    if heroAtScreen {
                        WaterHeroHold()
                    } else {
                        WaterBottleView(level: visualLevel, celebrateToken: celebrateToken,
                                        showsBrand: false, cardVisible: cardVisible && isSource,
                                        reduceMotionOverride: reduceMotionOverride)
                            .frame(width: 72, height: 151)
                            .matchedGeometryEffect(
                                id: WaterHero.cardID(reduceMotion: reduceMotion),
                                in: heroNamespace,
                                isSource: !heroAtScreen
                            )
                            .waterHeroDebugFrame("card")
                            .transition(reduceMotion ? .opacity : .waterHeroHold)
                            .scaleEffect(isSqueezed ? 0.96 : 1)
                    }
                }
                .frame(width: 78, height: 158)
                .contentShape(Rectangle())
            }
            .buttonStyle(.rafePress)
            .onLongPressGesture(minimumDuration: 0.45, pressing: { pressing in
                withAnimation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.72)) {
                    isSqueezed = pressing
                }
            }, perform: onSqueeze)
            .accessibilityLabel("Open water experience")
            .accessibilityValue("\(consumed) milliliters of \(goal) milliliters")

            VStack(alignment: .leading, spacing: 8) {
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("WATER · TODAY")
                            .font(.themeSans(.caption2, weight: .semibold))
                            .tracking(1.7)
                            .foregroundStyle(Color.rafeSub)
                            .lineLimit(1)
                        Text(WaterFormat.liters(consumed))
                            .font(.themeSerif(.title2, weight: .semibold))
                            .foregroundStyle(Color.rafeInk)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .contentTransition(.numericText(value: Double(consumed)))
                        Text("of \(WaterFormat.liters(goal)) · \(WaterFormat.percent(consumed, goal))%")
                            .font(.themeSans(.footnote, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Text("at your pace").lineLimit(1).minimumScaleFactor(0.8)
                            .font(.themeSans(.caption, weight: .medium))
                            .foregroundStyle(Color.rafeInk.opacity(0.86))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 28)
                            .background(Color.rafeButter.opacity(0.62), in: Capsule())
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel("Water today, \(consumed) milliliters")
                .accessibilityValue("\(WaterFormat.percent(consumed, goal)) percent of a \(goal) milliliter goal")

                HStack(spacing: 8) {
                    WaterAddPill(title: "+250 ml", amount: 250, action: onAdd)
                    WaterAddPill(title: "+500 ml", amount: 500, action: onAdd)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.rafeLinen.opacity(0.44))
                .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.rafeAqua.opacity(0.24), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .shadow(color: Color.rafeStroke.opacity(0.08), radius: 18, y: 8)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            cardVisible = true
            WaterDiagnostics.log("WATER:card-body")
        }
        .onDisappear { cardVisible = false }
        .onScrollVisibilityChange(threshold: 0.01) { cardVisible = $0 }
    }
}

private struct WaterAddPill: View {
    let title: String
    let amount: Int
    var action: (Int) -> Void

    var body: some View {
        Button { action(amount) } label: {
            Text(title)
                .font(.themeSans(.footnote, weight: .semibold))
                .foregroundStyle(Color.rafeInk)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 5)
                .background(.regularMaterial, in: Capsule())
                .overlay { Capsule().stroke(Color.rafeAqua.opacity(0.32), lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel("Add \(amount) milliliters of water")
        .accessibilityValue("Adds \(amount) milliliters")
    }
}

// MARK: - Full-screen water experience

struct WaterExperienceView: View {
    @Bindable var store: WaterStore
    let celebrateToken: Int
    let glowToken: Int
    let heroAtScreen: Bool
    let heroNamespace: Namespace.ID
    var reduceMotionOverride: Bool? = nil
    var onClose: () -> Void
    var onAddWater: (Int) -> WaterAddOutcome
    var onUndoWater: () -> Bool
    var onGoalChanged: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(WaterDiagnostics.timelineChipsKey) private var timelineChipsEnabled = true
    @State private var presentedSheet: WaterSheet?
    @State private var experienceVisible = false
    @Binding var showUndo: Bool

    private var reduceMotion: Bool { reduceMotionOverride ?? systemReduceMotion }

    var body: some View {
        GeometryReader { geometry in
            let bottleHeight = min(max(geometry.size.height * 0.39, 238), 330)
            ScrollView {
                VStack(spacing: 16) {
                    navigationBar
                    ZStack {
                        WaterGlowPulse(token: glowToken, reduceMotion: reduceMotion, isVisible: experienceVisible)
                            .frame(width: bottleHeight * 0.82, height: bottleHeight * 0.82)
                        WaterBottleView(level: store.visualLevel, celebrateToken: celebrateToken,
                                        showsBrand: true, cardVisible: experienceVisible,
                                        reduceMotionOverride: reduceMotionOverride)
                            .frame(width: bottleHeight * 200 / 420, height: bottleHeight)
                            .matchedGeometryEffect(
                                id: WaterHero.screenID(reduceMotion: reduceMotion),
                                in: heroNamespace,
                                isSource: heroAtScreen
                            )
                            .waterHeroDebugFrame("screen")
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: bottleHeight)
                    .accessibilityElement(children: .contain)

                    informationBlock
                    Text(WaterWhisper.message(progress: store.progress))
                        .font(.themeSerif(.body, weight: .medium).italic())
                        .foregroundStyle(Color.rafeSub)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(Color.rafeButter.opacity(0.28),
                                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    HStack(spacing: 9) {
                        WaterActionButton(title: "+250", subtitle: "ml") { add(250) }
                        WaterActionButton(title: "+500", subtitle: "ml") { add(500) }
                        WaterActionButton(title: "Custom", subtitle: "amount") { presentedSheet = .customAmount }
                    }

                    if showUndo {
                        Button(action: undo) {
                            Text("Undo · \(store.lastAddedAmount) ml")
                                .font(.themeSans(.subheadline, weight: .semibold))
                                .foregroundStyle(Color.rafeInk)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(.regularMaterial, in: Capsule())
                                .overlay { Capsule().stroke(Color.rafeAqua.opacity(0.34), lineWidth: 1) }
                        }
                        .buttonStyle(.rafePress)
                        .accessibilityLabel("Undo last water addition")
                        .accessibilityValue("\(store.lastAddedAmount) milliliters")
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }

                    if timelineChipsEnabled {
                        timelineSection
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 28)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .onAppear {
            experienceVisible = true
            WaterDiagnostics.log("WATER:experience-overlay")
        }
        .onDisappear { experienceVisible = false }
        .rafePageSheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .customAmount:
                WaterCustomAmountSheet { amount in
                    add(amount)
                    presentedSheet = nil
                }
                .rafeCenteredContent()
                .presentationDetents([.height(310)])
                .presentationBackground(.ultraThinMaterial)
            case .goal:
                WaterGoalSheet(goal: store.goal) { amount in
                    store.setGoal(amount)
                    onGoalChanged()
                    presentedSheet = nil
                }
                .rafeCenteredContent()
                .presentationDetents([.medium])
                .presentationBackground(.ultraThinMaterial)
            }
        }
    }

    private var navigationBar: some View {
        HStack {
            Button(action: onClose) {
                WaterChevronGlyph()
                    .stroke(Color.rafeInk, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 20, height: 20)
                    .frame(width: 48, height: 48)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay { Circle().stroke(Color.rafeAqua.opacity(0.25), lineWidth: 1) }
                    .contentShape(Circle())
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel("Back to Home")
            Spacer()
            Text("Water")
                .font(.themeSerif(.title2, weight: .semibold))
                .foregroundStyle(Color.rafeInk)
            Spacer()
            Button { presentedSheet = .goal } label: {
                WaterGearGlyph()
                    .stroke(Color.rafeInk, style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round))
                    .frame(width: 21, height: 21)
                    .frame(width: 48, height: 48)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay { Circle().stroke(Color.rafeAqua.opacity(0.25), lineWidth: 1) }
                    .contentShape(Circle())
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel("Edit daily water goal")
            .accessibilityValue("\(store.goal) milliliters")
        }
        .frame(maxWidth: .infinity)
    }

    private var informationBlock: some View {
        VStack(spacing: 4) {
            Text(WaterFormat.liters(store.consumedToday))
                .font(.themeSerif(.largeTitle, weight: .bold))
                .foregroundStyle(Color.rafeInk)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText(value: Double(store.consumedToday)))
                .accessibilityLabel("\(store.consumedToday) milliliters consumed")
            Text("of \(WaterFormat.liters(store.goal)) goal · \(WaterFormat.percent(store.consumedToday, store.goal))% there")
                .font(.themeSans(.subheadline, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .monospacedDigit()
            Text(remainingLine)
                .font(.themeSans(.footnote, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var remainingLine: String {
        let remaining = store.goal - store.consumedToday
        if remaining > 0 { return "\(WaterFormat.liters(remaining)) remaining today" }
        if remaining == 0 { return "Today's gentle aim is met" }
        return "\(WaterFormat.liters(-remaining)) beyond today's aim"
    }

    private var timelineSection: some View {
        let entries = store.entries
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Today's sips")
                    .font(.themeSerif(.title3, weight: .semibold))
                    .foregroundStyle(Color.rafeInk)
                Spacer()
                Text("\(entries.count) entries")
                    .font(.themeSans(.caption, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            if entries.isEmpty {
                Text("Your sips will gather here.")
                    .font(.themeSans(.footnote))
                    .foregroundStyle(Color.rafeSub)
                    .padding(.vertical, 6)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(entries.sorted { $0.loggedAt < $1.loggedAt }.suffix(5))) { entry in
                            WaterTimelineChip(entry: entry)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func add(_ amount: Int) {
        let outcome = onAddWater(amount)
        guard outcome.accepted else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82)) {
            showUndo = true
        }
    }

    private func undo() {
        guard onUndoWater() else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
            showUndo = false
        }
    }
}

private struct WaterActionButton: View {
    let title: String
    let subtitle: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title).font(.themeSans(.subheadline, weight: .semibold)).monospacedDigit()
                Text(subtitle).font(.themeSans(.caption2, weight: .medium))
            }
            .foregroundStyle(Color.rafeInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay { Capsule().stroke(Color.rafeAqua.opacity(0.30), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(title == "Custom" ? "Add a custom amount of water" : "Add \(title.dropFirst()) milliliters of water")
        .accessibilityValue(title == "Custom" ? "Choose an amount in milliliters" : "Adds \(title.dropFirst()) milliliters")
    }
}

private struct WaterTimelineChip: View {
    let entry: WaterLog

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private var time: String {
        Self.timeFormatter.string(from: entry.loggedAt)
    }

    var body: some View {
        Text("+\(Int(entry.amountMilliliters.rounded())) ml · \(time)")
            .font(.themeSans(.caption, weight: .medium))
            .foregroundStyle(Color.rafeInk)
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(Color.rafeAqua.opacity(0.18), in: Capsule())
            .accessibilityLabel("Added \(Int(entry.amountMilliliters.rounded())) milliliters at \(time)")
    }
}

private enum WaterSheet: String, Identifiable {
    case customAmount
    case goal
    var id: String { rawValue }
}

private struct WaterCustomAmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = "250"
    var onAdd: (Int) -> Void

    private var amount: Int? { Int(amountText).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("A custom pour")
                .font(.themeSerif(.title, weight: .semibold))
                .foregroundStyle(Color.rafeInk)
            Text("Enter the amount that feels right for you.")
                .font(.themeSans(.subheadline))
                .foregroundStyle(Color.rafeSub)
            HStack(spacing: 10) {
                TextField("Milliliters", text: $amountText)
                    .font(.themeSerif(.title2, weight: .semibold))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel("Custom water amount in milliliters")
                Text("ml").font(.themeSans(.subheadline, weight: .medium)).foregroundStyle(Color.rafeSub)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(Color.rafeSurf, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack(spacing: 12) {
                Button("Not now") { dismiss() }
                    .buttonStyle(WaterSheetButtonStyle(secondary: true))
                Button("Add water") {
                    if let amount { onAdd(amount) }
                }
                .buttonStyle(WaterSheetButtonStyle(secondary: false))
                .disabled(amount == nil)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
    }
}

private struct WaterGoalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Int
    var onSave: (Int) -> Void

    init(goal: Int, onSave: @escaping (Int) -> Void) {
        _amount = State(initialValue: goal)
        self.onSave = onSave
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                WaterGearGlyph().stroke(Color.rafeAquaDeep, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 24, height: 24)
                Text("Daily water goal")
                    .font(.themeSerif(.title2, weight: .semibold))
                    .foregroundStyle(Color.rafeInk)
                Spacer()
            }
            Text("A flexible aim, shaped around your day.")
                .font(.themeSans(.subheadline))
                .foregroundStyle(Color.rafeSub)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 22) {
                goalStepButton("−", amount: -250)
                VStack(spacing: 1) {
                    Text(WaterFormat.liters(amount))
                        .font(.themeSerif(.largeTitle, weight: .semibold))
                        .foregroundStyle(Color.rafeInk)
                        .monospacedDigit()
                    Text("\(amount) ml each day")
                        .font(.themeSans(.footnote, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
                .frame(maxWidth: .infinity)
                goalStepButton("+", amount: 250)
            }
            .padding(.vertical, 8)
            HStack(spacing: 12) {
                Button("Keep current") { dismiss() }
                    .buttonStyle(WaterSheetButtonStyle(secondary: true))
                Button("Save goal") { onSave(amount) }
                    .buttonStyle(WaterSheetButtonStyle(secondary: false))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
    }

    private func goalStepButton(_ label: String, amount delta: Int) -> some View {
        Button {
            amount = min(max(amount + delta, 250), 8000)
        } label: {
            Text(label)
                .font(.themeSans(.title2, weight: .medium))
                .foregroundStyle(Color.rafeInk)
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
                .overlay { Circle().stroke(Color.rafeAqua.opacity(0.3), lineWidth: 1) }
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(delta < 0 ? "Decrease water goal by 250 milliliters" : "Increase water goal by 250 milliliters")
        .accessibilityValue("\(amount) milliliters")
    }
}

private struct WaterSheetButtonStyle: ButtonStyle {
    var secondary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeSans(.subheadline, weight: .semibold))
            .foregroundStyle(secondary ? Color.rafeInk : Color.rafeOnBrand)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(secondary ? Color.rafeSurf : Color.rafeBrand,
                        in: Capsule())
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}

// MARK: - Monoline controls, whisper copy and formatting

private struct WaterChevronGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX * 0.72, y: rect.minY + rect.height * 0.15))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX * 0.72, y: rect.maxY - rect.height * 0.15))
        return path
    }
}

private struct WaterGearGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.45
        let root = radius * 0.77
        var path = Path()
        for index in 0..<32 {
            let angle = Double(index) * .pi / 16 - .pi / 2
            let tooth = index % 4 < 2 ? radius : root
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * tooth,
                                y: center.y + CGFloat(sin(angle)) * tooth)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: center.x - radius * 0.28, y: center.y - radius * 0.28,
                                   width: radius * 0.56, height: radius * 0.56))
        return path
    }
}

private struct WaterGlowPulse: View {
    let token: Int
    let reduceMotion: Bool
    let isVisible: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var scale: CGFloat = 0.35
    @State private var opacity = 0.0
    @State private var isPulsing = false
    @State private var pulseTask: Task<Void, Never>?

    private var paused: Bool { reduceMotion || scenePhase != .active || !isVisible }

    var body: some View {
        Group {
            if isPulsing {
                Circle()
                    .fill(Color.rafeAqua.opacity(opacity))
                    .scaleEffect(scale)
                    .blur(radius: 18)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: token) { _, newToken in
            guard newToken > 0, !paused else { return }
            pulseTask?.cancel()
            scale = 0.35
            opacity = 0.34
            isPulsing = true
            withAnimation(.easeOut(duration: 1.15)) {
                scale = 1.45
                opacity = 0
            }
            pulseTask = Task { @MainActor in
                do {
                    try await Task.sleep(for: .seconds(1.2))
                } catch {
                    return
                }
                isPulsing = false
                pulseTask = nil
            }
        }
        .onChange(of: paused) { _, isPaused in
            guard isPaused else { return }
            pulseTask?.cancel()
            pulseTask = nil
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isPulsing = false
                scale = 0.35
                opacity = 0
            }
        }
        .onDisappear {
            pulseTask?.cancel()
            pulseTask = nil
            isPulsing = false
        }
    }
}

private enum WaterFormat {
    static func liters(_ milliliters: Int) -> String {
        let value = Double(max(milliliters, 0)) / 1000
        return String(format: "%.2f L", locale: Locale.current, value)
    }

    static func percent(_ consumed: Int, _ goal: Int) -> Int {
        guard goal > 0 else { return 0 }
        return Int((Double(consumed) / Double(goal) * 100).rounded(.down))
    }
}

private enum WaterWhisper {
    static func message(progress: Double) -> String {
        if progress <= 0 { return "There is no rush; your next sip can wait until you are ready." }
        if progress < 0.25 { return "A first sip is a lovely place to begin." }
        if progress < 0.50 { return "Your pace is yours; each sip counts." }
        if progress < 0.75 { return "A steady little rhythm is taking shape." }
        if progress < 1 { return "Nearly at your gentle daily aim." }
        if progress == 1 { return "Your daily aim is met, gently and in your own time." }
        return "You've gone beyond today's aim. Your body sets the pace."
    }
}

struct WaterToast: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.themeSerif(.subheadline, weight: .semibold).italic())
            .foregroundStyle(Color.rafeInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .overlay { Capsule().stroke(Color.rafeAqua.opacity(0.40), lineWidth: 1) }
            .shadow(color: Color.rafeStroke.opacity(0.12), radius: 14, y: 6)
            .padding(.horizontal, 28)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: - Previews

private struct WaterPreviewSample: View {
    let consumed: Int
    let goal: Int
    let showExperience: Bool
    let reduceMotion: Bool
    @Namespace private var heroNamespace
    @State private var store: WaterStore

    init(consumed: Int, goal: Int = 2000, showExperience: Bool = false,
         reduceMotion: Bool = false) {
        self.consumed = consumed
        self.goal = goal
        self.showExperience = showExperience
        self.reduceMotion = reduceMotion
        let previewDefaults = UserDefaults(suiteName: "rafe.water.preview.\(UUID().uuidString)") ?? .standard
        previewDefaults.set(goal, forKey: WaterStore.goalPreferenceKey)
        do {
            let container = try ModelContainerFactory.makeInMemory()
            let store = WaterStore(modelContext: container.mainContext,
                                   defaultGoal: goal, defaults: previewDefaults)
            if consumed > 0 {
                do {
                    try WaterRepository(modelContext: container.mainContext).add(Double(consumed))
                } catch {
                    WaterDiagnostics.log("WATER:preview-seed-failed")
                }
            }
            _store = State(initialValue: store)
        } catch {
            WaterDiagnostics.log("WATER:preview-container-failed")
            _store = State(initialValue: WaterStore(defaultGoal: goal, defaults: previewDefaults))
        }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                WaterHomeCard(consumed: store.consumedToday, goal: store.goal,
                              visualLevel: store.visualLevel, celebrateToken: 0,
                              glowToken: 0,
                              isSource: !showExperience,
                              heroAtScreen: showExperience,
                              heroNamespace: heroNamespace,
                              reduceMotionOverride: reduceMotion,
                              onOpen: {}, onAdd: { _ in }, onSqueeze: {})
                if showExperience {
                    WaterExperienceView(store: store, celebrateToken: 0, glowToken: 0,
                                        heroAtScreen: true, heroNamespace: heroNamespace,
                                        reduceMotionOverride: reduceMotion, onClose: {},
                                        onAddWater: { _ in .ignored }, onUndoWater: { false },
                                        onGoalChanged: {}, showUndo: .constant(false))
                        .frame(height: 720)
                }
            }
            .padding(16)
        }
    }
}

private struct WaterPreviewGallery: View {
    let showExperience: Bool
    let reduceMotion: Bool
    private let samples = [0, 760, 1000, 2000, 2600]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ForEach(samples, id: \.self) { amount in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(WaterFormat.percent(amount, 2000))% · \(showExperience ? "Water experience" : "Home card")")
                            .font(.themeSerif(.headline, weight: .semibold))
                            .foregroundStyle(Color.rafeInk)
                        WaterPreviewSample(consumed: amount, showExperience: showExperience,
                                           reduceMotion: reduceMotion)
                    }
                }
            }
            .padding(18)
        }
    }
}

#Preview("Water · home · light") {
    WaterPreviewGallery(showExperience: false, reduceMotion: false)
        .preferredColorScheme(.light)
}

#Preview("Water · home · dark") {
    WaterPreviewGallery(showExperience: false, reduceMotion: false)
        .preferredColorScheme(.dark)
}

#Preview("Water · experience · light") {
    WaterPreviewGallery(showExperience: true, reduceMotion: false)
        .preferredColorScheme(.light)
}

#Preview("Water · experience · dark") {
    WaterPreviewGallery(showExperience: true, reduceMotion: false)
        .preferredColorScheme(.dark)
}

#Preview("Water · Reduce Motion") {
    WaterPreviewSample(consumed: 760, showExperience: true, reduceMotion: true)
        .preferredColorScheme(.light)
}
