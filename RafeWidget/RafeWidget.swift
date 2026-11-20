import WidgetKit
import SwiftUI
import AppIntents
import Foundation

// MIRROR COPY — keep byte-identical to its twin (Shared/ vs RafeWidget/).
struct RafeGardenSnapshot: Codable, Equatable {
    var dayKey: String = ""
    var loggedKcal: Double = 0
    var targetKcal: Double = 0
    var pL: Double = 0
    var pG: Double = 0
    var cL: Double = 0
    var cG: Double = 0
    var fL: Double = 0
    var fG: Double = 0
    var water: Int = 0
    var waterGoal: Int = 8
    var waterMilliliters: Double? = nil
    var waterGoalMilliliters: Double? = nil
    var stems: [StemSnap] = []
    var weekFlowers: [Bool] = Array(repeating: false, count: 7)
    var cycleDay: Int? = nil
    var phaseName: String? = nil
    var topRoot: RootSnap? = nil
    var loggedToday: Bool = false
    var premium: Bool = false

    struct StemSnap: Codable, Identifiable, Equatable {
        var id: UUID
        var name: String
        var time: String
        var kcal: Double
    }

    struct RootSnap: Codable, Equatable {
        var name: String
        var kcal: Double
        var portionLabel: String
        var grams: Double?
        var p: Double
        var c: Double
        var f: Double
    }
}

enum RafeWidgetKit {
    static let group = "group.com.mustafanabil.rafe.shared"
    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func dayKey() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    static var waterKey: String { "rafe.water.\(dayKey())" }

    static func load() -> RafeGardenSnapshot {
        guard let data = defaults.data(forKey: "rafe.widget.snapshot"),
              let snapshot = try? JSONDecoder().decode(RafeGardenSnapshot.self, from: data) else {
            return .init()
        }
        guard snapshot.dayKey == dayKey() else {
            var fresh = RafeGardenSnapshot()
            fresh.premium = snapshot.premium
            return fresh
        }
        return snapshot
    }

    @discardableResult
    static func save(_ snapshot: RafeGardenSnapshot) -> Bool {
        guard load() != snapshot,
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: "rafe.widget.snapshot")
        return true
    }

    static func water() -> Int { defaults.integer(forKey: waterKey) }

    struct PendingLog: Codable {
        var id: UUID
        var name: String
        var type: String
        var date: Date
        var kcal: Double
        var p: Double
        var c: Double
        var f: Double
        var grams: Double?
    }

    static func pending() -> [PendingLog] {
        guard let data = defaults.data(forKey: "rafe.widget.pending"),
              let logs = try? JSONDecoder().decode([PendingLog].self, from: data) else { return [] }
        return logs
    }

    static func appendPending(_ log: PendingLog) {
        var logs = pending()
        logs.append(log)
        defaults.set(try? JSONEncoder().encode(logs), forKey: "rafe.widget.pending")
    }

    static func clearPending() { defaults.removeObject(forKey: "rafe.widget.pending") }

    static func mealType(byHour date: Date = .init()) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case ..<11: "breakfast"
        case ..<17: "lunch"
        case ..<22: "dinner"
        default: "snack"
        }
    }
}

// mirror of RafeTheme — keep in sync
private enum WPInk {
    static let linen = Color(red: 0.965, green: 0.945, blue: 0.918)
    static let night = Color(red: 0.059, green: 0.122, blue: 0.110)
    static let ink = Color(red: 0.122, green: 0.227, blue: 0.204)
    static let cream = Color(red: 0.949, green: 0.933, blue: 0.902)
    static let sub = Color(red: 0.314, green: 0.384, blue: 0.349)
    static let brand = Color(red: 0.184, green: 0.420, blue: 0.353)
    static let mint = Color(red: 0.561, green: 0.839, blue: 0.729)
    static let petal = Color(red: 0.910, green: 0.639, blue: 0.682)
    static let track = Color(red: 0.847, green: 0.804, blue: 0.741)
    static let aqua = Color(red: 0.616, green: 0.831, blue: 0.859)
    static let butter = Color(red: 0.949, green: 0.843, blue: 0.549)
    static let peri = Color(red: 0.663, green: 0.718, blue: 0.910)
}

private struct RafeEntry: TimelineEntry {
    let date: Date
    let snap: RafeGardenSnapshot
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> RafeEntry {
        RafeEntry(date: .now, snap: .init())
    }

    func getSnapshot(in context: Context, completion: @escaping (RafeEntry) -> Void) {
        completion(RafeEntry(date: .now, snap: RafeWidgetKit.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RafeEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0),
            matchingPolicy: .nextTime
        ) ?? Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        let currentSnapshot = RafeWidgetKit.load()
        var tomorrowSnapshot = RafeGardenSnapshot()
        tomorrowSnapshot.premium = currentSnapshot.premium
        let entries = [
            RafeEntry(date: now, snap: currentSnapshot),
            RafeEntry(date: midnight, snap: tomorrowSnapshot)
        ]
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }
}

private struct RootLogIntent: AppIntent {
    static var title: LocalizedStringResource = "Log remembered stem"

    func perform() async -> some IntentResult {
        var snapshot = RafeWidgetKit.load()
        guard snapshot.premium, let root = snapshot.topRoot else { return .result() }
        RafeWidgetKit.defaults.set(true, forKey: "rafe.widget.used")
        let now = Date()
        let id = UUID()
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        RafeWidgetKit.appendPending(.init(
            id: id,
            name: root.name,
            type: RafeWidgetKit.mealType(byHour: now),
            date: now,
            kcal: root.kcal,
            p: root.p,
            c: root.c,
            f: root.f,
            grams: root.grams
        ))
        snapshot.stems.insert(.init(id: id, name: root.name, time: formatter.string(from: now), kcal: root.kcal), at: 0)
        snapshot.loggedKcal += root.kcal
        snapshot.pL += root.p
        snapshot.cL += root.c
        snapshot.fL += root.f
        snapshot.loggedToday = true
        if RafeWidgetKit.save(snapshot) {
            WidgetCenter.shared.reloadTimelines(ofKind: "RafeWidget")
        }
        return .result()
    }
}

struct RafeWidget: Widget {
    let kind = "RafeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            RafeWidgetFace(entry: entry)
        }
        .configurationDisplayName("Rafe garden")
        .description("Calories and water for today, grown quietly.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

/// Medium and Large render the shared RafeWidgetView with the app-published
/// snapshot; Small and the accessory families keep their existing views.
private struct RafeWidgetFace: View {
    let entry: RafeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium, .systemLarge:
            RafeWidgetView(entry: RafeWidgetEntry(date: entry.date, family: family,
                                                  snap: .load()))
        default:
            LegacyWidgetFace(entry: entry)
        }
    }
}

@main
struct RafeWidgetBundle: WidgetBundle {
    var body: some Widget {
        RafeWidget()
        RafeWaterWidget()
        RafeWater250Control()
        RafeWater500Control()
        RafeAddMealControl()
        RafeCameraMealControl()
        RafeLogWeightControl()
        RafeTalkToLogControl()
    }
}

private struct LegacyWidgetFace: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    let entry: RafeEntry

    private var snapshot: RafeGardenSnapshot { entry.snap }
    private var lockDay: RafeLockDay { RafeLockDay(snapshot: snapshot) }
    private var dark: Bool { colorScheme == .dark }
    private var percent: Double {
        snapshot.targetKcal > 0 ? snapshot.loggedKcal / snapshot.targetKcal : 0
    }
    private var waterMilliliters: Double {
        let amount = snapshot.waterMilliliters ?? Double(snapshot.water) * 250
        return amount.isFinite ? max(amount, 0) : 0
    }
    private var waterGoalMilliliters: Double {
        let goal = snapshot.waterGoalMilliliters ?? Double(snapshot.waterGoal) * 250
        return goal.isFinite ? max(goal, 250) : 250
    }
    private var waterProgress: Double {
        guard waterGoalMilliliters.isFinite, waterGoalMilliliters > 0,
              waterMilliliters.isFinite else { return 0 }
        return min(max(waterMilliliters / waterGoalMilliliters, 0), 1)
    }
    private var waterPercent: Int {
        Int((waterProgress * 100).rounded(.down))
    }

    /// Calories faces open Home (calories and water both live there); everything
    /// else keeps opening the water experience, as before.
    private var tapURL: URL? {
        guard snapshot.premium else { return URL(string: "rafe://window") }
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            return URL(string: "rafe://home")
        default:
            return URL(string: "rafe://water")
        }
    }

    var body: some View {
        Group {
            if snapshot.premium {
                familyContent
            } else {
                lockedFace
            }
        }
        .containerBackground(for: .widget) {
            dark ? WPInk.night : WPInk.linen
        }
        .widgetURL(tapURL)
    }

    @ViewBuilder
    private var familyContent: some View {
        switch family {
        case .systemSmall:
            small
        case .systemMedium:
            medium
        case .systemLarge:
            large
        case .accessoryCircular:
            RafeCaloriesCircle(day: lockDay)
        case .accessoryRectangular:
            RafeDayRectangle(day: lockDay)
        case .accessoryInline:
            RafeDayInline(day: lockDay)
        default:
            Text("Rafe · \(Int(percent * 100))% logged")
        }
    }

    @ViewBuilder
    private var lockedFace: some View {
        switch family {
        case .accessoryCircular:
            lockedRing(size: 42)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                lockedRing(size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Premium room").font(.system(size: 11, weight: .semibold))
                    Text("tap to open Rafe").font(.system(size: 9, weight: .medium))
                }
            }
        case .accessoryInline:
            Label("Premium room", systemImage: "lock.fill")
        default:
            VStack(spacing: 7) {
                lockedRing(size: 42)
                Text("a Premium room")
                    .font(.themeSerif(size: 13, weight: .semibold))
                    .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
                Text("tap to open Rafe")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func lockedRing(size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(dark ? WPInk.cream.opacity(0.2) : WPInk.track, lineWidth: 2)
            Circle().stroke(dark ? WPInk.cream.opacity(0.45) : WPInk.sub.opacity(0.5),
                            style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
            Image(systemName: "lock.fill")
                .font(.system(size: size * 0.24, weight: .semibold))
                .foregroundStyle(dark ? WPInk.cream : WPInk.sub)
        }
        .frame(width: size, height: size)
    }

    private var small: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Today").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(dark ? WPInk.cream : WPInk.sub)
                Spacer()
                FlowerMark(bloom: snapshot.loggedToday, dark: dark)
            }
            Spacer(minLength: 4)
            HStack(spacing: 10) {
                ring(size: 62, width: 7)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(max(snapshot.targetKcal - snapshot.loggedKcal, 0)))")
                        .font(.themeSerif(size: 20, weight: .bold))
                        .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
                    Text("kcal left").font(.system(size: 8.5, weight: .semibold))
                        .tracking(1).foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
                    Text("\(Int(waterProgress * 100))% water")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
                }
            }
            Spacer(minLength: 6)
            waterLabel
        }
        .widgetURL(URL(string: "rafe://water"))
    }

    private var medium: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                ring(size: 70, width: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Int(snapshot.loggedKcal))")
                        .font(.themeSerif(size: 24, weight: .bold))
                        .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
                    Text("of \(Int(snapshot.targetKcal)) kcal")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
                }
                macroDots
            }
            VStack(alignment: .leading, spacing: 6) {
                if snapshot.stems.isEmpty {
                    Text("the plot is resting —")
                        .font(.themeSerif(size: 11.5, weight: .medium).italic())
                    Text("plant something?")
                        .font(.themeSerif(size: 11.5, weight: .medium).italic())
                        .foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
                } else {
                    ForEach(snapshot.stems.prefix(3)) { stem in
                        HStack(spacing: 6) {
                            StemMark(dark: dark)
                            Text(stem.name).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(dark ? WPInk.cream : WPInk.ink).lineLimit(1)
                            Spacer(minLength: 0)
                            Text("\(Int(stem.kcal))").font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    waterLabel
                    Button(intent: RootLogIntent()) {
                        HStack(spacing: 4) {
                            Image(systemName: "leaf.fill").font(.system(size: 9))
                            Text(snapshot.topRoot?.name ?? "log")
                                .font(.system(size: 10.5, weight: .bold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(Capsule().fill(WPInk.petal.opacity(0.35)))
                        .foregroundStyle(dark ? WPInk.night : WPInk.ink)
                    }
                    .disabled(snapshot.topRoot == nil)
                }
            }
        }
        .widgetURL(URL(string: "rafe://water"))
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ring(size: 56, width: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Int(snapshot.loggedKcal)) / \(Int(snapshot.targetKcal)) kcal")
                        .font(.themeSerif(size: 15, weight: .bold))
                        .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
                    Text(voiceLine)
                        .font(.themeSerif(size: 10.5, weight: .medium).italic())
                        .foregroundStyle(dark ? WPInk.cream.opacity(0.6) : WPInk.sub)
                }
                Spacer()
            }
            HStack {
                ForEach(0..<7, id: \.self) { index in
                    VStack(spacing: 3) {
                        FlowerMark(bloom: snapshot.weekFlowers[safe: index] ?? false, dark: dark, size: 15)
                        Text(["M", "T", "W", "T", "F", "S", "S"][index])
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(dark ? WPInk.cream.opacity(0.5) : WPInk.sub)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if let phase = snapshot.phaseName, let day = snapshot.cycleDay {
                HStack(spacing: 6) {
                    Image(systemName: "moon.fill").font(.system(size: 9))
                    Text("day \(day) · \(phase)").font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(dark ? WPInk.night : WPInk.ink)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Capsule().fill(WPInk.petal.opacity(0.25)))
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                waterLabel
                Button(intent: RootLogIntent()) { rootLabel }.buttonStyle(.plain)
                Link(destination: URL(string: "rafe://add")!) {
                    Text("open plot").font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(Capsule().fill((dark ? WPInk.cream : WPInk.ink).opacity(0.08)))
                }
            }
        }
        .widgetURL(URL(string: "rafe://water"))
    }

    private var waterLabel: some View {
        HStack(spacing: 6) {
            WidgetWaterBottle(level: waterProgress)
                .frame(width: 19, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Int(waterMilliliters.rounded())) ml")
                    .font(.system(size: 10.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("of \(Int(waterGoalMilliliters.rounded())) ml · \(waterPercent)%")
                    .font(.system(size: 8.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .foregroundStyle(dark ? WPInk.night : WPInk.ink)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.horizontal, 8)
        .background(Capsule().fill(WPInk.aqua.opacity(0.4)))
    }

    private var rootLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "leaf.fill").font(.system(size: 9))
            Text("remembered").font(.system(size: 10.5, weight: .bold))
        }
        .foregroundStyle(dark ? WPInk.night : WPInk.ink)
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(Capsule().fill(WPInk.petal.opacity(0.35)))
    }

    private var voiceLine: String {
        if snapshot.stems.isEmpty { return "the plot is resting." }
        if snapshot.targetKcal > 0, snapshot.loggedKcal > snapshot.targetKcal { return "tides, not verdicts." }
        return "\(snapshot.stems.count) stems today."
    }

    private var macroDots: some View {
        HStack(spacing: 7) {
            dot("P", WPInk.brand, snapshot.pL, snapshot.pG)
            dot("C", WPInk.butter, snapshot.cL, snapshot.cG)
            dot("F", WPInk.peri, snapshot.fL, snapshot.fG)
        }
    }

    private func dot(_ title: String, _ color: Color, _ logged: Double, _ goal: Double) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(title) \(Int(logged))/\(Int(goal))")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(dark ? WPInk.cream.opacity(0.7) : WPInk.sub)
        }
    }

    private func ring(size: CGFloat, width: CGFloat, accessory: Bool = false) -> some View {
        ZStack {
            Circle().stroke(dark ? WPInk.cream.opacity(0.15) : WPInk.track, lineWidth: width)
            Circle().trim(from: 0, to: min(max(percent, 0), 1))
                .stroke(percent > 1 ? WPInk.petal : (dark ? WPInk.mint : WPInk.brand),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if !accessory || family != .accessoryCircular {
                Text("\(Int(percent * 100))%")
                    .font(.system(size: size * 0.24, weight: .bold, design: .serif))
                    .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
            } else {
                Text("\(Int(percent * 100))%")
                    .font(.system(size: size * 0.24, weight: .bold, design: .serif))
                    .foregroundStyle(dark ? WPInk.cream : WPInk.ink)
            }
        }
        .frame(width: size, height: size)
    }
}

private struct FlowerMark: View {
    var bloom: Bool
    var dark: Bool
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                Ellipse()
                    .fill(bloom ? WPInk.petal : .clear)
                    .overlay(Ellipse().stroke(
                        bloom ? .clear : (dark ? WPInk.cream.opacity(0.35) : WPInk.sub.opacity(0.5)),
                        style: StrokeStyle(lineWidth: 1, dash: [2, 2])
                    ))
                    .frame(width: size * 0.36, height: size * 0.6)
                    .offset(y: -size * 0.28)
                    .rotationEffect(.degrees(Double(index) * 72))
            }
            Circle().fill(bloom ? WPInk.butter : .clear).frame(width: size * 0.2)
        }
        .frame(width: size, height: size)
    }
}

private struct StemMark: View {
    var dark: Bool

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.9)
            var path = Path()
            path.move(to: center)
            path.addLine(to: CGPoint(x: center.x, y: size.height * 0.25))
            path.addQuadCurve(to: CGPoint(x: size.width * 0.85, y: size.height * 0.1),
                              control: CGPoint(x: size.width * 0.6, y: size.height * 0.25))
            context.stroke(path, with: .color(dark ? WPInk.mint : WPInk.brand), lineWidth: 1.5)
        }
        .frame(width: 11, height: 14)
    }
}

private extension Font {
    static func themeSerif(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if size < 30 {
            return .system(size: size, weight: .semibold)
        }
        return .system(size: size, weight: weight, design: .serif)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}



private struct WidgetWaterBottle: View {
    let level: Double

    var body: some View {
        GeometryReader { geometry in
            let rect = CGRect(origin: .zero, size: geometry.size)
            let visualLevel = min(max(level, 0), 1)
            let surface = rect.height * (44 + (1 - visualLevel) * 360) / 420
            ZStack {
                WidgetBottleOutline().fill(.white.opacity(0.48))
                Path { path in
                    path.addRect(CGRect(x: rect.minX, y: surface,
                                        width: rect.width, height: max(0, rect.maxY - surface)))
                }
                .fill(WPInk.aqua)
                .clipShape(WidgetBottleOutline())
                WidgetBottleOutline().stroke(WPInk.ink.opacity(0.28), lineWidth: 1)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(WPInk.mint)
                    .frame(width: rect.width * 0.20, height: rect.height * 0.07)
                    .position(x: rect.midX, y: rect.height * 0.045)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct WidgetBottleOutline: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 200 * rect.width,
                    y: rect.minY + y / 420 * rect.height)
        }
        var path = Path()
        path.move(to: point(80, 40))
        path.addLine(to: point(80, 86))
        path.addCurve(to: point(36, 152), control1: point(80, 104), control2: point(36, 118))
        path.addLine(to: point(36, 368))
        path.addCurve(to: point(100, 410), control1: point(36, 396), control2: point(58, 410))
        path.addCurve(to: point(164, 368), control1: point(142, 410), control2: point(164, 396))
        path.addLine(to: point(164, 152))
        path.addCurve(to: point(120, 86), control1: point(164, 118), control2: point(120, 104))
        path.addLine(to: point(120, 40))
        path.closeSubpath()
        return path
    }
}



private extension RafeGardenSnapshot {
    static func lockSample(kcal: Double, target: Double, waterMl: Double,
                           goalMl: Double, premium: Bool = true) -> RafeGardenSnapshot {
        var s = RafeGardenSnapshot()
        s.dayKey = RafeWidgetKit.dayKey()
        s.loggedKcal = kcal
        s.targetKcal = target
        s.waterMilliliters = waterMl
        s.waterGoalMilliliters = goalMl
        s.water = Int((waterMl / 250).rounded())
        s.waterGoal = max(1, Int((goalMl / 250).rounded()))
        s.loggedToday = kcal > 0
        s.premium = premium
        return s
    }
}

#Preview("Calories · circular", as: .accessoryCircular) {
    RafeWidget()
} timeline: {
    RafeEntry(date: .now, snap: .lockSample(kcal: 850, target: 2181, waterMl: 750, goalMl: 2300))
    RafeEntry(date: .now, snap: .lockSample(kcal: 0, target: 2181, waterMl: 0, goalMl: 2300))
    RafeEntry(date: .now, snap: .lockSample(kcal: 2400, target: 2181, waterMl: 2300, goalMl: 2300))
    RafeEntry(date: .now, snap: .lockSample(kcal: 850, target: 2181, waterMl: 750, goalMl: 2300, premium: false))
}

#Preview("Day · rectangular", as: .accessoryRectangular) {
    RafeWidget()
} timeline: {
    RafeEntry(date: .now, snap: .lockSample(kcal: 850, target: 2181, waterMl: 750, goalMl: 2300))
    RafeEntry(date: .now, snap: .lockSample(kcal: 12450, target: 2181, waterMl: 3250, goalMl: 3000))
    RafeEntry(date: .now, snap: .lockSample(kcal: 0, target: 0, waterMl: 0, goalMl: 2000))
}

#Preview("Day · inline", as: .accessoryInline) {
    RafeWidget()
} timeline: {
    RafeEntry(date: .now, snap: .lockSample(kcal: 850, target: 2181, waterMl: 750, goalMl: 2300))
}
