import SwiftUI
import UIKit
import StoreKit

private extension Font {
    static func levelsBody(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("DMSans-9ptRegular", size: size, relativeTo: .body).weight(weight)
    }
}

// MARK: - Monoline glyphs

enum LevelGlyph: Equatable {
    case door, bloom, leaf, sparkles, gift, lock, check, plus, info, chevronL, horizon
}

struct LevelGlyphView: View {
    let glyph: LevelGlyph
    var color: Color = Theme.textPrimary

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 24
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: (size.width - 24 * scale) / 2 + x * scale,
                        y: (size.height - 24 * scale) / 2 + y * scale)
            }
            func stroke(_ points: [CGPoint], closed: Bool = false) -> Path {
                var path = Path()
                guard let first = points.first else { return path }
                path.move(to: first)
                for next in points.dropFirst() { path.addLine(to: next) }
                if closed { path.closeSubpath() }
                return path
            }

            var paths: [Path] = []
            var fills: [Path] = []
            switch glyph {
            case .door:
                var path = Path()
                path.addRoundedRect(
                    in: CGRect(x: point(7, 4).x, y: point(7, 4).y, width: 10 * scale, height: 16 * scale),
                    cornerSize: CGSize(width: 1.5 * scale, height: 1.5 * scale)
                )
                paths.append(path)
                fills.append(Path(ellipseIn: CGRect(x: point(14.2, 12).x - 0.9 * scale,
                                                    y: point(14.2, 12).y - 0.9 * scale,
                                                    width: 1.8 * scale, height: 1.8 * scale)))
            case .bloom:
                let center = point(12, 12)
                for index in 0..<5 {
                    let angle = CGFloat(index) * .pi * 2 / 5 - .pi / 2
                    let ux = cos(angle), uy = sin(angle)
                    let tx = -uy, ty = ux
                    let base = CGPoint(x: center.x + ux * 2.2 * scale, y: center.y + uy * 2.2 * scale)
                    let tip = CGPoint(x: center.x + ux * 8.5 * scale, y: center.y + uy * 8.5 * scale)
                    var petal = Path()
                    petal.move(to: CGPoint(x: base.x + tx * 2.2 * scale, y: base.y + ty * 2.2 * scale))
                    petal.addQuadCurve(to: CGPoint(x: tip.x, y: tip.y),
                                       control: CGPoint(x: center.x + ux * 8.0 * scale + tx * 2.3 * scale,
                                                        y: center.y + uy * 8.0 * scale + ty * 2.3 * scale))
                    petal.addQuadCurve(to: CGPoint(x: base.x - tx * 2.2 * scale, y: base.y - ty * 2.2 * scale),
                                       control: CGPoint(x: center.x + ux * 8.0 * scale - tx * 2.3 * scale,
                                                        y: center.y + uy * 8.0 * scale - ty * 2.3 * scale))
                    petal.addQuadCurve(to: CGPoint(x: base.x + tx * 2.2 * scale, y: base.y + ty * 2.2 * scale),
                                       control: center)
                    paths.append(petal)
                }
                fills.append(Path(ellipseIn: CGRect(x: center.x - 1.8 * scale, y: center.y - 1.8 * scale,
                                                    width: 3.6 * scale, height: 3.6 * scale)))
            case .leaf:
                var path = Path()
                path.move(to: point(6, 18))
                path.addQuadCurve(to: point(18, 6), control: point(6, 6))
                path.addQuadCurve(to: point(6, 18), control: point(15, 15))
                path.move(to: point(8, 16))
                path.addLine(to: point(15, 9))
                paths.append(path)
            case .sparkles:
                paths.append(stroke([point(10, 4), point(11.4, 9.6), point(17, 11), point(11.4, 12.4),
                                     point(10, 18), point(8.6, 12.4), point(3, 11), point(8.6, 9.6)], closed: true))
                paths.append(stroke([point(18, 14), point(18.7, 16.3), point(21, 17), point(18.7, 17.7),
                                     point(18, 20), point(17.3, 17.7), point(15, 17), point(17.3, 16.3)], closed: true))
            case .gift:
                var path = Path()
                path.addRoundedRect(in: CGRect(x: point(5, 10).x, y: point(5, 10).y,
                                               width: 14 * scale, height: 10 * scale),
                                    cornerSize: CGSize(width: 2 * scale, height: 2 * scale))
                path.move(to: point(4, 10)); path.addLine(to: point(20, 10))
                path.move(to: point(12, 10)); path.addLine(to: point(12, 20))
                path.move(to: point(12, 10)); path.addQuadCurve(to: point(8, 6), control: point(7, 10))
                path.move(to: point(12, 10)); path.addQuadCurve(to: point(16, 6), control: point(17, 10))
                paths.append(path)
            case .lock:
                var path = Path()
                path.addRoundedRect(in: CGRect(x: point(7, 11).x, y: point(7, 11).y,
                                               width: 10 * scale, height: 9 * scale),
                                    cornerSize: CGSize(width: 2 * scale, height: 2 * scale))
                path.move(to: point(9, 11)); path.addLine(to: point(9, 8.5))
                path.addArc(center: point(12, 8.5), radius: 3 * scale,
                            startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                path.addLine(to: point(15, 11))
                paths.append(path)
            case .check:
                paths.append(stroke([point(7, 12.5), point(10.5, 16), point(17, 8.5)]))
            case .plus:
                paths.append(stroke([point(12, 6), point(12, 18)]))
                paths.append(stroke([point(6, 12), point(18, 12)]))
            case .info:
                paths.append(Path(ellipseIn: CGRect(x: point(4, 4).x, y: point(4, 4).y,
                                                    width: 16 * scale, height: 16 * scale)))
                paths.append(stroke([point(12, 11), point(12, 16.5)]))
                fills.append(Path(ellipseIn: CGRect(x: point(12, 8).x - 0.9 * scale,
                                                    y: point(12, 8).y - 0.9 * scale,
                                                    width: 1.8 * scale, height: 1.8 * scale)))
            case .chevronL:
                paths.append(stroke([point(14, 6), point(8, 12), point(14, 18)]))
            case .horizon:
                let ring = Path(ellipseIn: CGRect(x: point(4, 4).x, y: point(4, 4).y,
                                                  width: 16 * scale, height: 16 * scale))
                paths.append(ring)
                var horizon = Path()
                horizon.move(to: point(7, 15)); horizon.addQuadCurve(to: point(17, 15), control: point(12, 11))
                horizon.move(to: point(8, 17)); horizon.addLine(to: point(16, 17))
                paths.append(horizon)
            }

            let style = glyph == .horizon
                ? StrokeStyle(lineWidth: 1.7 * scale, lineCap: .round, lineJoin: .round, dash: [2 * scale, 3 * scale])
                : StrokeStyle(lineWidth: 1.7 * scale, lineCap: .round, lineJoin: .round)
            for path in paths { context.stroke(path, with: .color(color), style: style) }
            for path in fills { context.fill(path, with: .color(color)) }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Configuration and progress engine

struct LevelStage: Identifiable, Equatable {
    let id: Int
    let name: String
    let at: Int?
    let sell: String
}

enum RewardKind: Equatable {
    case door
    case gift
    case theme(String)
    case proGift
    case teaser
}

struct LevelReward: Identifiable, Equatable {
    let id: Int
    let level: Int
    let kind: RewardKind
    let title: String
    let sub: String
}

enum LevelConfig {
    static let stages: [LevelStage] = [
        .init(id: 0, name: "Seed", at: 0, sell: "Every garden begins with one honest plate."),
        .init(id: 1, name: "Sprout", at: 15, sell: "Fifteen plates in, your blooms turn butter-gold."),
        .init(id: 2, name: "Buds", at: 40, sell: "Forty whispers later, the seasons talk back."),
        .init(id: 3, name: "Bloom", at: 90, sell: "Ninety plates dress you in pearls & peony."),
        .init(id: 4, name: "Gardener", at: 180, sell: "One hundred eighty meals: the ivory night learns your name."),
        .init(id: 5, name: "Meadow Keeper", at: 500, sell: "Five hundred: the meadow pays you back in time."),
        .init(id: 6, name: "Season Walker", at: 800, sell: "Eight hundred: velvet & verdigris walk beside you."),
        .init(id: 7, name: "The Horizon", at: nil, sell: "The path doesn't end — it's waiting for more rain.")
    ]

    static let rewards: [LevelReward] = [
        .init(id: 0, level: 1, kind: .door, title: "The garden door", sub: "Your meadow & the day ring, open from day one"),
        .init(id: 1, level: 2, kind: .gift, title: "Butter Blooms petals", sub: "Every flower in your meadow turns butter-gold"),
        .init(id: 2, level: 3, kind: .gift, title: "Seasons whisper pack", sub: "Twelve new gardener's notes for every season"),
        .init(id: 3, level: 4, kind: .theme("pearlPeony"), title: "Pearl & Peony", sub: "Pearls & peony, dressed for your table"),
        .init(id: 4, level: 5, kind: .theme("ivoryOnyx"), title: "Ivory & Onyx", sub: "Ink daylight, onyx night — your quiet power"),
        .init(id: 5, level: 6, kind: .proGift, title: "One month of Rafe Pro", sub: "Your 30-day gift begins after any paid plan ends"),
        .init(id: 6, level: 7, kind: .theme("velvetVerdigris"), title: "Velvet & Verdigris", sub: "Velvet nights, verdigris mornings"),
        .init(id: 7, level: 8, kind: .teaser, title: "More stages are being planted", sub: "New levels & incentive gifts arrive with future rains — keep walking.")
    ]

    static func themeSKU(_ id: RafeThemeID) -> String {
        ThemeProductCatalog.productID(for: id) ?? ""
    }
}

struct CountedMeal: Codable, Equatable {
    let mealID: String
    let day: Date
}

struct LevelProgress: Codable, Equatable {
    var highest: Int = 1
    var celebrated: Int = 1
    var unlockedThemes: [String] = []
    var butterBlooms = false
    var seasonsPack = false
}

enum LevelEngine {
    static func level(for count: Int) -> Int {
        let safeCount = max(0, count)
        var index = 0
        for stage in LevelConfig.stages where stage.at != nil && stage.at! <= safeCount {
            index = stage.id
        }
        return min(index + 1, 7)
    }

    static func litTicks(_ count: Int) -> Int {
        let currentLevel = level(for: count)
        guard currentLevel < 7 else { return 50 }
        let currentStage = LevelConfig.stages[currentLevel - 1]
        let nextStage = LevelConfig.stages[currentLevel]
        guard let start = currentStage.at, let end = nextStage.at, end > start else { return 0 }
        let progress = Double(max(0, count) - start) / Double(end - start)
        return min(50, max(0, Int(floor(progress * 50))))
    }

    static func mealsToNext(_ count: Int) -> Int? {
        let currentLevel = level(for: count)
        guard currentLevel < 7, let next = LevelConfig.stages[currentLevel].at else { return nil }
        return max(0, next - max(0, count))
    }

    static func progressCaption(_ count: Int) -> String {
        guard let remaining = mealsToNext(count) else {
            return "You are in full bloom — the horizon is planting more"
        }
        return "\(remaining) more meals to \(LevelConfig.stages[level(for: count)].name)"
    }
}

@MainActor
final class LevelStore: ObservableObject {
    static let shared = LevelStore()
    private static let earnedThemesCloudKey = "rafe.levels.earnedThemes.v1"

    @Published private(set) var count = 0
    @Published private(set) var progress = LevelProgress()

    private let defaults: UserDefaults
    private let keyPrefix: String
    private let cloudStore: NSUbiquitousKeyValueStore?
    private let evaluateProGift: Bool
    private var counted: [CountedMeal]
    private var cloudObserver: NSObjectProtocol?
    private var giftEvaluationScheduled = false

    init(defaults: UserDefaults = .standard,
         keyPrefix: String = "rafe.levels",
         cloudStore: NSUbiquitousKeyValueStore? = .default,
         evaluateProGift: Bool = true) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.cloudStore = cloudStore
        self.evaluateProGift = evaluateProGift
        cloudStore?.synchronize()
        let decoder = JSONDecoder()
        counted = defaults.data(forKey: "\(keyPrefix).countedMeals")
            .flatMap { try? decoder.decode([CountedMeal].self, from: $0) } ?? []
        count = counted.count
        progress = defaults.data(forKey: "\(keyPrefix).progress")
            .flatMap { try? decoder.decode(LevelProgress.self, from: $0) } ?? LevelProgress()
        progress.highest = max(progress.highest, LevelEngine.level(for: count))
        mergeEarnedThemeFlags()
        applyEarnedRewards(for: count)
        persist()
        if let cloudStore {
            cloudObserver = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: cloudStore,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.mergeCloudEarnedThemes() }
            }
        }
        reconcileProGiftIfEligible()
    }

    deinit {
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
    }

    var pendingCelebrationLevel: Int? {
        progress.highest > progress.celebrated ? progress.highest : nil
    }

    var needsBackfill: Bool { !defaults.bool(forKey: "\(keyPrefix).backfillDone") }

    func recordMeal(id: String, day: Date) {
        guard !counted.contains(where: { $0.mealID == id }) else { return }
        let normalizedDay = Calendar.current.startOfDay(for: day)
        guard counted.filter({ Calendar.current.isDate($0.day, inSameDayAs: normalizedDay) }).count < 6 else { return }
        counted.append(CountedMeal(mealID: id, day: normalizedDay))
        recompute()
    }

    func backfillIfNeeded(meals: [Meal]) {
        let key = "\(keyPrefix).backfillDone"
        guard !defaults.bool(forKey: key) else { return }
        var dayCounts: [Date: Int] = [:]
        var seen = Set<String>()
        let eligibleMeals = meals
            .filter { !$0.isPantryTemplate }
            .sorted { $0.createdAt < $1.createdAt }
        counted = []
        for meal in eligibleMeals {
            let day = Calendar.current.startOfDay(for: meal.createdAt)
            let id = meal.id.uuidString
            guard !seen.contains(id), (dayCounts[day] ?? 0) < 6 else { continue }
            seen.insert(id)
            dayCounts[day, default: 0] += 1
            counted.append(CountedMeal(mealID: id, day: day))
        }
        count = counted.count
        progress.highest = max(progress.highest, LevelEngine.level(for: count))
        progress.celebrated = max(progress.celebrated, progress.highest)
        applyEarnedRewards(for: count)
        defaults.set(true, forKey: key)
        persist()
        reconcileProGiftIfEligible()
    }

    func recompute() {
        count = counted.count
        let reached = LevelEngine.level(for: count)
        progress.highest = max(progress.highest, reached)
        applyEarnedRewards(for: count)
        persist()
        reconcileProGiftIfEligible()
    }

    func unlockTheme(_ id: String) {
        guard let theme = RafeThemeID(rawValue: id),
              let requiredMeals = ThemeProductCatalog.requiredMeals(for: theme),
              count >= requiredMeals || progress.highest >= LevelEngine.level(for: requiredMeals),
              !progress.unlockedThemes.contains(id) else { return }
        progress.unlockedThemes.append(id)
        progress.unlockedThemes.sort()
        persistEarnedThemeFlags()
        persist()
    }

    func markCelebrated(_ level: Int) {
        progress.celebrated = max(progress.celebrated, min(level, progress.highest))
        persist()
    }

    private func applyEarnedRewards(for count: Int) {
        let reachedLevel = LevelEngine.level(for: count)
        if reachedLevel >= 2 { progress.butterBlooms = true }
        if reachedLevel >= 3 { progress.seasonsPack = true }
        if reachedLevel >= 4 { unlockTheme(RafeThemeID.pearlPeony.rawValue) }
        if reachedLevel >= 5 { unlockTheme(RafeThemeID.ivoryOnyx.rawValue) }
        if reachedLevel >= 7 { unlockTheme(RafeThemeID.velvetVerdigris.rawValue) }
    }

    private func mergeEarnedThemeFlags() {
        let local = Set(progress.unlockedThemes)
            .union(defaults.stringArray(forKey: "\(keyPrefix).unlockedThemes") ?? [])
        let remote = Set((cloudStore?.array(forKey: Self.earnedThemesCloudKey) as? [String]) ?? [])
        let earnedLevel = max(progress.highest, LevelEngine.level(for: count))
        let locallyEarned = Set(ThemeProductCatalog.paidThemes.compactMap { theme -> String? in
            guard let requiredMeals = ThemeProductCatalog.requiredMeals(for: theme),
                  local.contains(theme.rawValue),
                  count >= requiredMeals || earnedLevel >= LevelEngine.level(for: requiredMeals) else { return nil }
            return theme.rawValue
        })
        let remotelyEarned = Set(ThemeProductCatalog.paidThemes.map(\.rawValue).filter { remote.contains($0) })
        progress.unlockedThemes = locallyEarned.union(remotelyEarned).sorted()
        persistEarnedThemeFlags()
    }

    private func persistEarnedThemeFlags() {
        defaults.set(progress.unlockedThemes, forKey: "\(keyPrefix).unlockedThemes")
        cloudStore?.set(progress.unlockedThemes, forKey: Self.earnedThemesCloudKey)
        cloudStore?.synchronize()
        NotificationCenter.default.post(name: .rafeEarnedThemesChanged, object: nil)
    }

    private func persist() {
        let encoder = JSONEncoder()
        defaults.set(try? encoder.encode(counted), forKey: "\(keyPrefix).countedMeals")
        defaults.set(try? encoder.encode(progress), forKey: "\(keyPrefix).progress")
        defaults.set(progress.unlockedThemes, forKey: "\(keyPrefix).unlockedThemes")
    }

    private func reconcileProGiftIfEligible() {
        guard evaluateProGift, count >= 500, !giftEvaluationScheduled else { return }
        giftEvaluationScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            let subscriptions = SubscriptionCenter.shared
            await subscriptions.configureOnce()
            ProGiftStore.shared.evaluate(
                mealCount: self.count,
                paidSubscriptionActive: subscriptions.paidSubscriptionActive,
                statusResolved: subscriptions.hasResolvedPaidSubscriptionStatus
            )
            self.giftEvaluationScheduled = false
        }
    }

    private func mergeCloudEarnedThemes() {
        mergeEarnedThemeFlags()
        applyEarnedRewards(for: count)
        persist()
    }

    static func preview(count: Int, pendingCelebration: Bool = false) -> LevelStore {
        let prefix = "rafe.levels.preview.\(UUID().uuidString)"
        let store = LevelStore(defaults: .standard, keyPrefix: prefix, cloudStore: nil, evaluateProGift: false)
        let calendar = Calendar.current
        let base = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        for index in 0..<max(0, count) {
            let day = calendar.date(byAdding: .day, value: index / 6, to: base) ?? base
            store.counted.append(CountedMeal(mealID: "preview-\(index)", day: day))
        }
        store.count = store.counted.count
        store.progress.highest = LevelEngine.level(for: store.count)
        store.progress.celebrated = pendingCelebration ? max(1, store.progress.highest - 1) : store.progress.highest
        store.applyEarnedRewards(for: store.count)
        store.persist()
        return store
    }
}

enum LevelThemePreferences {
    static let selectionKey = "rafe.selectedTheme.v1"
    static let unlockedThemesKey = "rafe.levels.unlockedThemes"

    static func selectedTheme(in defaults: UserDefaults = .standard) -> RafeThemeID? {
        defaults.string(forKey: selectionKey).flatMap(RafeThemeID.init(rawValue:))
    }

    static func persistSelection(_ theme: RafeThemeID, to defaults: UserDefaults = .standard) {
        defaults.set(theme.rawValue, forKey: selectionKey)
    }

    static func earnedThemeIDs(in defaults: UserDefaults = .standard) -> Set<String> {
        let decoder = JSONDecoder()
        let count = defaults.data(forKey: "rafe.levels.countedMeals")
            .flatMap { try? decoder.decode([CountedMeal].self, from: $0) }?.count ?? 0
        let progress = defaults.data(forKey: "rafe.levels.progress")
            .flatMap { try? decoder.decode(LevelProgress.self, from: $0) } ?? LevelProgress()
        let highest = max(progress.highest, LevelEngine.level(for: count))
        let saved = Set(defaults.stringArray(forKey: unlockedThemesKey) ?? [])
        let localEarned = Set(ThemeProductCatalog.paidThemes.compactMap { theme -> String? in
            guard let meals = ThemeProductCatalog.requiredMeals(for: theme),
                  saved.contains(theme.rawValue),
                  count >= meals || highest >= LevelEngine.level(for: meals) else { return nil }
            return theme.rawValue
        })
        let cloudEarned = Set((NSUbiquitousKeyValueStore.default.array(forKey: "rafe.levels.earnedThemes.v1") as? [String]) ?? [])
        return localEarned.union(cloudEarned.intersection(Set(ThemeProductCatalog.paidThemes.map(\.rawValue))))
    }
}

extension Notification.Name {
    static let rafeEarnedThemesChanged = Notification.Name("rafeEarnedThemesChanged")
}

// MARK: - Wheel and eight plant stages

struct LevelWheel: View {
    var count: Int
    @State private var tickPop = false

    var body: some View {
        Canvas { context, size in
            let lit = LevelEngine.litTicks(count)
            let level = LevelEngine.level(for: count)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for index in 0..<50 {
                let angle = CGFloat(index) * 7.2 * .pi / 180 - .pi / 2
                let direction = CGPoint(x: cos(angle), y: sin(angle))
                let isLit = level >= 7 || index < lit
                let isNext = level < 7 && index == lit
                let inner: CGFloat = 88
                let length: CGFloat = isNext ? 20 : 14
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + direction.x * inner,
                                      y: center.y + direction.y * inner))
                tick.addLine(to: CGPoint(x: center.x + direction.x * (inner + length),
                                         y: center.y + direction.y * (inner + length)))
                let tint = isLit ? Theme.accent : (isNext ? Theme.petal : Theme.hairline.opacity(0.72))
                let width: CGFloat = isNext ? (tickPop ? 7 : 6) : 4
                context.stroke(tick, with: .color(tint), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
        }
        .overlay {
            PlantStage(stage: count > 800 ? 8 : LevelEngine.level(for: count))
                .frame(width: 112, height: 112)
        }
        .frame(width: 210, height: 210)
        .onChange(of: count) { _, _ in
            withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { tickPop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { tickPop = false }
            }
        }
    }
}

struct PlantStage: View {
    var stage: Int

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 112
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: (size.width - 112 * scale) / 2 + x * scale,
                        y: (size.height - 112 * scale) / 2 + y * scale)
            }
            let soil = Path(ellipseIn: CGRect(x: p(35, 91).x, y: p(35, 91).y,
                                             width: 42 * scale, height: 8 * scale))
            context.stroke(soil, with: .color(Theme.hairline), lineWidth: 1.4 * scale)

            if stage <= 1 {
                let seed = Path(ellipseIn: CGRect(x: p(49, 76).x, y: p(49, 76).y,
                                                 width: 14 * scale, height: 9 * scale))
                context.fill(seed, with: .color(Theme.butter))
                context.stroke(seed, with: .color(Theme.accent), lineWidth: 1.4 * scale)
            } else {
                var stem = Path()
                stem.move(to: p(56, 86))
                stem.addCurve(to: p(56, 42), control1: p(50, 68), control2: p(63, 57))
                context.stroke(stem, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2 * scale, lineCap: .round))
                drawLeaf(in: &context, from: p(55, 69), to: p(34, 58), control: p(35, 65), scale: scale)
                if stage >= 3 { drawLeaf(in: &context, from: p(57, 61), to: p(76, 48), control: p(76, 62), scale: scale) }
                if stage >= 4 { drawLeaf(in: &context, from: p(55, 79), to: p(39, 73), control: p(42, 79), scale: scale) }

                switch stage {
                case 2:
                    drawBud(in: &context, center: p(56, 37), scale: scale, size: 0.58)
                case 3:
                    drawBud(in: &context, center: p(56, 37), scale: scale, size: 0.78)
                case 4:
                    drawBud(in: &context, center: p(56, 36), scale: scale, size: 1)
                case 5:
                    drawFlower(in: &context, center: p(56, 35), scale: scale)
                case 6:
                    drawFlower(in: &context, center: p(52, 35), scale: scale)
                    drawBud(in: &context, center: p(72, 43), scale: scale, size: 0.72)
                case 7:
                    drawFlower(in: &context, center: p(49, 39), scale: scale)
                    drawFlower(in: &context, center: p(68, 43), scale: scale)
                default:
                    drawFlower(in: &context, center: p(56, 37), scale: scale)
                    drawFlower(in: &context, center: p(39, 44), scale: scale)
                    drawFlower(in: &context, center: p(73, 44), scale: scale)
                    let halo = Path(ellipseIn: CGRect(x: p(22, 16).x, y: p(22, 16).y,
                                                     width: 68 * scale, height: 68 * scale))
                    context.stroke(halo, with: .color(Theme.petal.opacity(0.72)),
                                   style: StrokeStyle(lineWidth: 1.3 * scale, dash: [3 * scale, 4 * scale]))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func drawLeaf(in context: inout GraphicsContext, from start: CGPoint, to end: CGPoint,
                          control: CGPoint, scale: CGFloat) {
        var leaf = Path()
        leaf.move(to: start)
        leaf.addQuadCurve(to: end, control: control)
        leaf.addQuadCurve(to: start, control: CGPoint(x: (start.x + end.x) / 2 + 5 * scale,
                                                      y: (start.y + end.y) / 2 + 3 * scale))
        let vein = Path { path in path.move(to: start); path.addLine(to: end) }
        context.fill(leaf, with: .color(Theme.accent.opacity(0.18)))
        context.stroke(leaf, with: .color(Theme.accent), lineWidth: 1.2 * scale)
        context.stroke(vein, with: .color(Theme.accent.opacity(0.82)), lineWidth: 0.9 * scale)
    }

    private func drawBud(in context: inout GraphicsContext, center: CGPoint, scale: CGFloat, size: CGFloat) {
        let bud = Path(ellipseIn: CGRect(x: center.x - 4 * size * scale,
                                         y: center.y - 6 * size * scale,
                                         width: 8 * size * scale,
                                         height: 12 * size * scale))
        context.fill(bud, with: .color(Theme.petal.opacity(0.34)))
        context.stroke(bud, with: .color(Theme.accent), lineWidth: 1.2 * size * scale)
        var sepal = Path()
        sepal.move(to: CGPoint(x: center.x, y: center.y + 5 * size * scale))
        sepal.addLine(to: CGPoint(x: center.x - 3 * size * scale, y: center.y + 2 * size * scale))
        sepal.move(to: CGPoint(x: center.x, y: center.y + 5 * size * scale))
        sepal.addLine(to: CGPoint(x: center.x + 3 * size * scale, y: center.y + 2 * size * scale))
        context.stroke(sepal, with: .color(Theme.accent),
                       style: StrokeStyle(lineWidth: 1.1 * size * scale, lineCap: .round))
    }

    private func drawFlower(in context: inout GraphicsContext, center: CGPoint, scale: CGFloat) {
        for index in 0..<5 {
            let angle = CGFloat(index) * .pi * 2 / 5 - .pi / 2
            let petalCenter = CGPoint(x: center.x + cos(angle) * 7 * scale,
                                      y: center.y + sin(angle) * 7 * scale)
            let petal = Path(ellipseIn: CGRect(x: petalCenter.x - 3.2 * scale,
                                               y: petalCenter.y - 5 * scale,
                                               width: 6.4 * scale, height: 10 * scale))
                .applying(CGAffineTransform(translationX: -petalCenter.x, y: -petalCenter.y)
                    .concatenating(CGAffineTransform(rotationAngle: angle + .pi / 2))
                    .concatenating(CGAffineTransform(translationX: petalCenter.x, y: petalCenter.y)))
            context.fill(petal, with: .color(Theme.petal.opacity(0.62)))
            context.stroke(petal, with: .color(Theme.accent.opacity(0.7)), lineWidth: 1 * scale)
        }
        let centerDot = Path(ellipseIn: CGRect(x: center.x - 3 * scale, y: center.y - 3 * scale,
                                              width: 6 * scale, height: 6 * scale))
        context.fill(centerDot, with: .color(Theme.butter))
        context.stroke(centerDot, with: .color(Theme.accent.opacity(0.8)), lineWidth: 0.8 * scale)
    }
}

// MARK: - Reward tiles

private struct LevelRewardTile: View {
    let reward: LevelReward
    let unlocked: Bool
    let selected: Bool
    let statusText: String?
    let price: String
    let onUse: () -> Void
    let onBuy: () -> Void

    private var glyph: LevelGlyph {
        switch reward.kind {
        case .door: .door
        case .gift: reward.id == 1 ? .bloom : .leaf
        case .theme: .sparkles
        case .proGift: .gift
        case .teaser: .horizon
        }
    }

    private var iconTint: Color {
        switch reward.kind {
        case .door: Theme.aquaMist
        case .gift: Theme.butter
        case .theme: Theme.petal
        case .proGift: Theme.butter
        case .teaser: Theme.textSecondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(iconTint.opacity(0.28))
                    LevelGlyphView(glyph: unlocked ? glyph : .lock,
                                   color: unlocked ? Theme.textPrimary : Theme.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reward.title)
                        .font(.levelsBody(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(reward.sub)
                        .font(.levelsBody(size: 11, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if case .proGift = reward.kind, unlocked, let statusText {
                        Text(statusText)
                            .font(.levelsBody(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 5)
                trailingAction
            }
            if !unlocked, case .theme = reward.kind {
                HStack {
                    Button(action: onBuy) {
                        HStack(spacing: 5) {
                            LevelGlyphView(glyph: .sparkles, color: Theme.accentRose).frame(width: 15, height: 15)
                            Text(price.isEmpty ? "See plans" : "Buy now · \(price)")
                        }
                        .font(.levelsBody(size: 10.5, weight: .semibold))
                        .foregroundStyle(Theme.accentRose)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Theme.accentRose.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surfaceInset.opacity(unlocked ? 0.78 : 0.55)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Theme.hairline.opacity(0.72), lineWidth: 0.8))
    }

    @ViewBuilder
    private var trailingAction: some View {
        if case .teaser = reward.kind {
            Text("Keep walking")
                .font(.levelsBody(size: 9.5, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize()
        } else if !unlocked {
            HStack(spacing: 4) {
                LevelGlyphView(glyph: .lock, color: Theme.textSecondary).frame(width: 13, height: 13)
                Text("Level \(reward.level)")
                    .font(.levelsBody(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.surface))
        } else if case .theme = reward.kind {
            if selected {
                statusPill("In use", glyph: .check)
            } else {
                Button(action: onUse) { actionPill("Use") }
                    .buttonStyle(.plain)
            }
        } else if case .proGift = reward.kind {
            statusPill("Earned", glyph: .check)
        } else {
            statusPill("Unlocked", glyph: .check)
        }
    }

    private func actionPill(_ title: String) -> some View {
        Text(title)
            .font(.levelsBody(size: 10.5, weight: .bold))
            .foregroundStyle(Theme.onPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule().fill(Theme.primaryFill))
    }

    private func statusPill(_ title: String, glyph: LevelGlyph) -> some View {
        HStack(spacing: 4) {
            LevelGlyphView(glyph: glyph, color: Theme.accent).frame(width: 13, height: 13)
            Text(title).font(.levelsBody(size: 9.5, weight: .semibold)).foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.accent.opacity(0.10)))
    }
}

// MARK: - Levels page

@MainActor
struct LevelsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store: LevelStore
    @State private var themeStore = ThemeStore.shared
    @State private var infoOpen = false
    @State private var filter = 0
    @State private var wheelWiggle = 0.0
    @State private var toast: String?
    @ObservedObject private var themePurchases = ThemePurchaseStore.shared
    @ObservedObject private var proGift = ProGiftStore.shared
    var onLogMeal: () -> Void
    var onPro: () -> Void

    private let filters = ["All", "Themes", "Gifts"]

    init(store: LevelStore = .shared, onLogMeal: @escaping () -> Void = {}, onPro: @escaping () -> Void = {}) {
        self.store = store
        self.onLogMeal = onLogMeal
        self.onPro = onPro
    }

    private var level: Int { LevelEngine.level(for: store.count) }
    private var stage: LevelStage { LevelConfig.stages[level - 1] }
    private var rewardCount: Int { min(level, 7) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                navigationBar
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        hero
                        if infoOpen { infoCard.transition(reduceMotion ? .identity : .opacity) }
                        rewardsHeader
                        filterChips
                        stageRail
                        footnote
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button(action: onLogMeal) {
                    HStack(spacing: 10) {
                        LevelGlyphView(glyph: .plus, color: Theme.onPrimary).frame(width: 20, height: 20)
                        Text("Log a meal")
                            .font(.levelsBody(size: 16, weight: .bold))
                    }
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Capsule().fill(Theme.primaryFill))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Theme.background.opacity(0.96))
            }
            if let toast {
                VStack {
                    Text(toast)
                        .font(.levelsBody(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.onScrim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.textPrimary))
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
                .zIndex(2)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.82), value: infoOpen)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: toast)
        .task { await restorePurchasedThemes() }
        .onChange(of: store.count) { _, _ in showToast("A little more rain for the garden.") }
    }

    private var navigationBar: some View {
        HStack {
            Button { dismiss() } label: {
                LevelGlyphView(glyph: .chevronL, color: Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(.plain)
            Spacer()
            Text("Levels")
                .font(levelsSerif(20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Button { infoOpen.toggle() } label: {
                LevelGlyphView(glyph: .info, color: infoOpen ? Theme.onPetal : Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(infoOpen ? Theme.petal : Theme.surface))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(infoOpen ? "Hide level guide" : "Show level guide")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var hero: some View {
        VStack(spacing: 7) {
            Button {
                wheelTapped()
            } label: {
                LevelWheel(count: store.count)
            }
            .buttonStyle(.plain)
            .rotationEffect(.degrees(wheelWiggle))
            .accessibilityLabel("Level progress wheel, \(LevelEngine.litTicks(store.count)) of 50 marks lit")
            Text("LEVEL \(level)")
                .font(.levelsBody(size: 10, weight: .bold))
                .tracking(2.2)
                .foregroundStyle(Theme.accent)
            Text(stage.name)
                .font(levelsSerif(34, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(LevelEngine.progressCaption(store.count))
                .font(.levelsBody(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(store.count) \(store.count == 1 ? "meal" : "meals") logged")
                .font(.levelsBody(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.brandTint))
                .padding(.top, 2)
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: ThemeStore.shared.shapes.cardRadius, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: ThemeStore.shared.shapes.cardRadius, style: .continuous)
            .strokeBorder(Theme.hairline.opacity(0.55), lineWidth: 0.8))
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            infoRow("Every meal counts once.")
            infoRow("Up to six meals count each day.")
            infoRow("Your garden never grows backward.")
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
    }

    private func infoRow(_ title: String) -> some View {
        HStack(spacing: 10) {
            Circle().fill(Theme.petal.opacity(0.32)).frame(width: 27, height: 27)
                .overlay(LevelGlyphView(glyph: .check, color: Theme.accent).frame(width: 16, height: 16))
            Text(title).font(.levelsBody(size: 12, weight: .medium)).foregroundStyle(Theme.textPrimary)
        }
    }

    private var rewardsHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Rewards")
                .font(levelsSerif(22, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Text("\(rewardCount) of 7 unlocked")
                .font(.levelsBody(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.top, 2)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters.indices, id: \.self) { index in
                    Button { filter = index } label: {
                        Text(filters[index])
                            .font(.levelsBody(size: 12, weight: .semibold))
                            .foregroundStyle(filter == index ? Theme.onPetal : Theme.textSecondary)
                            .padding(.horizontal, 15)
                            .frame(height: 44)
                            .background(Capsule().fill(filter == index ? Theme.petal : Theme.surface))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .contentMargins(.horizontal, 1)
    }

    private var stageRail: some View {
        VStack(spacing: 0) {
            ForEach(LevelConfig.stages.indices, id: \.self) { index in
                if stageMatchesFilter(index: index) {
                    stageRow(LevelConfig.stages[index], index: index, isLast: index == LevelConfig.stages.count - 1)
                }
            }
        }
    }

    private func stageRow(_ item: LevelStage, index: Int, isLast: Bool) -> some View {
        let stageLevel = index + 1
        let reached = index < level - 1
        let current = index == level - 1
        let isHorizon = item.at == nil
        return HStack(alignment: .top, spacing: 13) {
            VStack(spacing: 0) {
                stageNode(number: stageLevel, reached: reached, current: current, horizon: isHorizon)
                if !isLast {
                    Rectangle()
                        .fill(index < level - 1 ? Theme.accent.opacity(0.65) : Theme.hairline.opacity(0.75))
                        .frame(width: 1.5, height: 28)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.name)
                        .font(levelsSerif(20, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    if current {
                        Text("You are here")
                            .font(.levelsBody(size: 9, weight: .bold))
                            .foregroundStyle(Theme.onPetal)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Theme.petal))
                    }
                }
                Text(stageLevel == 8 ? "Beyond the count" : "Level \(stageLevel) · \(item.at ?? 0) meals")
                    .font(.levelsBody(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(item.sell)
                    .font(levelsSerif(12, weight: .regular).italic())
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let reward = LevelConfig.rewards.first(where: { $0.level == stageLevel }) {
                    rewardTile(reward)
                }
            }
            .padding(.bottom, isLast ? 6 : 23)
        }
    }

    private func stageNode(number: Int, reached: Bool, current: Bool, horizon: Bool) -> some View {
        ZStack {
            if current && !reduceMotion {
                Circle().stroke(Theme.petal.opacity(0.45), lineWidth: 1.5).frame(width: 43, height: 43)
                    .scaleEffect(1.13)
                    .opacity(0.75)
            }
            Circle()
                .fill(reached ? Theme.accent : (current ? Theme.petal : Theme.surfaceInset))
                .frame(width: 34, height: 34)
                .overlay(Circle().strokeBorder(horizon ? Theme.textSecondary : (current ? Theme.petal : Theme.hairline),
                                               style: StrokeStyle(lineWidth: 1.2, dash: horizon ? [3, 3] : [])))
            if reached {
                LevelGlyphView(glyph: .check, color: Theme.onPrimary).frame(width: 18, height: 18)
            } else if horizon {
                LevelGlyphView(glyph: .horizon, color: Theme.textSecondary).frame(width: 20, height: 20)
            } else {
                Text("\(number)")
                    .font(levelsSerif(14, weight: .bold))
                    .foregroundStyle(current ? Theme.onPetal : Theme.textSecondary)
            }
        }
        .frame(width: 36, height: 36)
        .padding(.top, 1)
        .accessibilityLabel(horizon ? "Horizon, more stages coming" : "Level \(number) \(reached ? "reached" : (current ? "current" : "locked"))")
    }

    private func rewardTile(_ reward: LevelReward) -> some View {
        let levelUnlocked = reward.level <= level && reward.level <= 7
        let themeID: RafeThemeID? = {
            if case let .theme(rawValue) = reward.kind { return RafeThemeID(rawValue: rawValue) }
            return nil
        }()
        let unlocked: Bool = {
            if let themeID {
                return store.progress.unlockedThemes.contains(themeID.rawValue) || themePurchases.owns(themeID)
            }
            if case .proGift = reward.kind { return proGift.isEarned }
            return levelUnlocked
        }()
        let selected = themeID.map { themeStore.selectedThemeID == $0 } ?? false
        let statusText: String? = {
            guard case .proGift = reward.kind else { return nil }
            if proGift.isActive, let expiry = proGift.expirationDate {
                return "Active through \(expiry.formatted(date: .abbreviated, time: .omitted))"
            }
            if proGift.isPending { return "Starts when your paid plan ends" }
            if proGift.isExpired, let expiry = proGift.expirationDate {
                return "Gift ended \(expiry.formatted(date: .abbreviated, time: .omitted))"
            }
            return nil
        }()
        return LevelRewardTile(
            reward: reward,
            unlocked: unlocked,
            selected: selected,
            statusText: statusText,
            price: themeID.map { themePurchases.price(for: $0) } ?? "",
            onUse: { useTheme(themeID) },
            onBuy: { buyTheme(themeID) }
        )
    }

    private var footnote: some View {
        HStack(alignment: .top, spacing: 8) {
            LevelGlyphView(glyph: .leaf, color: Theme.accent).frame(width: 18, height: 18)
            Text("Meals are counted once, with a daily cap of six. Removing a meal never takes a level away.")
                .font(.levelsBody(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 1)
    }

    private func stageMatchesFilter(index: Int) -> Bool {
        guard filter != 0 else { return true }
        guard let reward = LevelConfig.rewards.first(where: { $0.level == index + 1 }) else { return filter == 0 }
        switch filter {
        case 1: if case .theme = reward.kind { return true }
        case 2:
            if case .gift = reward.kind { return true }
            if case .proGift = reward.kind { return true }
        default: break
        }
        return false
    }

    private func useTheme(_ id: RafeThemeID?) {
        guard let id else { return }
        guard themeStore.canUse(id, levelUnlocks: Set(store.progress.unlockedThemes)) else {
            showToast(id.lockedWhisper ?? "This palette is still taking root.")
            return
        }
        themeStore.select(id)
        showToast("\(id.title) is ready for your garden.")
    }

    private func buyTheme(_ id: RafeThemeID?) {
        guard let id, !themePurchases.isBusy else { return }
        Task { @MainActor in
            switch await themePurchases.purchase(id) {
            case .purchased:
                themeStore.select(id)
                showToast("\(id.title) is ready for your garden.")
            case .pending:
                showToast("Your purchase is waiting for approval.")
            case .unverified:
                showToast("The purchase could not be verified. Please try again.")
            case .unavailable:
                showToast("That theme is not available for purchase right now.")
            case .failed:
                showToast("The purchase could not be completed.")
            case .cancelled:
                break
            }
        }
    }

    private func restorePurchasedThemes() async {
        await themePurchases.prepare()
    }

    private func wheelTapped() {
        if !reduceMotion {
            withAnimation(.easeInOut(duration: 0.08).repeatCount(4, autoreverses: true)) {
                wheelWiggle = 3
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                wheelWiggle = 0
            }
        }
        showToast("Every meal leaves a little mark on the wheel.")
    }

    private func showToast(_ message: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toast == message { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { toast = nil } }
        }
    }

    private func levelsSerif(_ size: CGFloat, weight: Font.Weight) -> Font {
        .custom("Fraunces-9ptBlack", size: size, relativeTo: size >= 34 ? .largeTitle : .title).weight(weight)
    }
}

// MARK: - Celebration

struct CelebrationView: View {
    let level: Int
    var onContinue: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store = LevelStore.shared
    @ObservedObject private var themePurchases = ThemePurchaseStore.shared
    @ObservedObject private var proGift = ProGiftStore.shared
    @State private var appeared = false

    private var stage: LevelStage { LevelConfig.stages[min(max(level - 1, 0), 6)] }
    private var reward: LevelReward? { LevelConfig.rewards.first(where: { $0.level == level }) }

    var body: some View {
        ZStack {
            Theme.scrim.ignoresSafeArea()
            GeometryReader { proxy in
                ForEach(0..<14, id: \.self) { index in
                    Ellipse()
                        .fill(confettiColor(index))
                        .frame(width: 7, height: 11)
                        .rotationEffect(.degrees(Double(index * 29)))
                        .position(x: CGFloat((index * 67 + 31) % max(Int(proxy.size.width), 1)),
                                  y: CGFloat((index * 83 + 47) % max(Int(proxy.size.height), 1)))
                        .opacity(appeared ? 0.75 : 0)
                }
            }
            VStack(spacing: 10) {
                ZStack {
                    Circle().fill(Theme.surfaceInset)
                    Circle().stroke(Theme.petal.opacity(0.72), lineWidth: 2)
                    PlantStage(stage: min(max(level, 1), 7)).frame(width: 104, height: 104)
                }
                .frame(width: 132, height: 132)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.84)
                .padding(.bottom, 4)
                Text("LEVEL UP")
                    .font(.levelsBody(size: 10, weight: .bold))
                    .tracking(2.4)
                    .foregroundStyle(Theme.accent)
                Text("Level \(level)")
                    .font(.custom("Fraunces-9ptBlack", size: 38, relativeTo: .largeTitle).weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(stage.name)
                    .font(.custom("Fraunces-9ptBlack", size: 23, relativeTo: .title).weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(stage.at ?? 0) meals logged. Thank you for showing up.")
                    .font(.levelsBody(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                if let reward {
                    Text("NEW FOR YOU")
                        .font(.levelsBody(size: 9, weight: .bold))
                        .tracking(1.8)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 5)
                    LevelRewardTile(
                        reward: reward,
                        unlocked: true,
                        selected: false,
                        statusText: proGift.isActive
                            ? proGift.expirationDate.map { "Active through \($0.formatted(date: .abbreviated, time: .omitted))" }
                            : (proGift.isPending ? "Starts when your paid plan ends" : nil),
                        price: {
                            if case let .theme(rawValue) = reward.kind,
                               let id = RafeThemeID(rawValue: rawValue) {
                                return themePurchases.price(for: id)
                            }
                            return ""
                        }(),
                        onUse: { applyReward(reward) },
                        onBuy: {}
                    )
                }
                Button(action: onContinue) {
                    Text("Continue")
                        .font(.levelsBody(size: 15, weight: .bold))
                        .foregroundStyle(Theme.onPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(Theme.primaryFill))
                }
                .buttonStyle(.plain)
                .padding(.top, 3)
            }
            .padding(22)
            .frame(maxWidth: 350)
            .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Theme.hairline.opacity(0.75), lineWidth: 1))
            .shadow(color: Theme.shadow.opacity(0.18), radius: 28, y: 12)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
            .offset(y: appeared || reduceMotion ? 0 : 18)
            .padding(.horizontal, 24)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Level up. Level \(level), \(stage.name).")
        .onAppear {
            if !reduceMotion {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { appeared = true }
            } else {
                appeared = true
            }
            RafeFeedback.celebrate(.bloom, key: "levelUp")
        }
    }

    private func applyReward(_ reward: LevelReward) {
        if case let .theme(raw) = reward.kind, let id = RafeThemeID(rawValue: raw) {
            ThemeStore.shared.select(id)
        }
    }

    private func confettiColor(_ index: Int) -> Color {
        [Theme.petal, Theme.butter, Theme.aquaMist, Theme.periwinkle, Theme.accent][index % 5]
    }
}

@MainActor
private func levelsPreview(count: Int, dark: Bool) -> some View {
    LevelsView(store: .preview(count: count))
        .preferredColorScheme(dark ? .dark : .light)
}

@MainActor
private struct PearlLevelsPreview: View {
    @State private var store = LevelStore.preview(count: 90)

    var body: some View {
        LevelsView(store: store)
            .onAppear {
                UserDefaults.standard.set([RafeThemeID.pearlPeony.rawValue],
                                         forKey: LevelThemePreferences.unlockedThemesKey)
                ThemeStore.shared.select(.pearlPeony)
            }
    }
}

#Preview("0 meals · Light") { levelsPreview(count: 0, dark: false) }
#Preview("0 meals · Dark") { levelsPreview(count: 0, dark: true) }
#Preview("14 meals · Light") { levelsPreview(count: 14, dark: false) }
#Preview("14 meals · Dark") { levelsPreview(count: 14, dark: true) }
#Preview("90 meals · Light") { levelsPreview(count: 90, dark: false) }
#Preview("90 meals · Dark") { levelsPreview(count: 90, dark: true) }
#Preview("179 meals · Light") { levelsPreview(count: 179, dark: false) }
#Preview("179 meals · Dark") { levelsPreview(count: 179, dark: true) }
#Preview("180 meals · Light") {
    ZStack {
        levelsPreview(count: 180, dark: false)
        CelebrationView(level: 5, onContinue: {})
    }
}
#Preview("180 meals · Dark") {
    ZStack {
        levelsPreview(count: 180, dark: true)
        CelebrationView(level: 5, onContinue: {})
    }
}
#Preview("800 meals · Light") { levelsPreview(count: 800, dark: false) }
#Preview("800 meals · Dark") { levelsPreview(count: 800, dark: true) }
#Preview("950 meals · Light") { levelsPreview(count: 950, dark: false) }
#Preview("950 meals · Dark") { levelsPreview(count: 950, dark: true) }


#Preview("Pearl & Peony active") { PearlLevelsPreview() }
