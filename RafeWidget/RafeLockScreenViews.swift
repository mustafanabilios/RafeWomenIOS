import Foundation
import SwiftUI
import WidgetKit

// Lock Screen-only visual language. Accessory widgets often render in vibrant
// mode, so colour is reserved for full-colour previews and filled forms carry
// the hierarchy through silhouette and opacity.
struct RafeLockPalette {
    let fullColor: Bool

    init(_ renderingMode: WidgetRenderingMode) {
        fullColor = renderingMode == .fullColor
    }

    var ink: Color { fullColor ? Color(red: 0.12, green: 0.23, blue: 0.20) : .primary }
    var secondary: Color { fullColor ? Color(red: 0.32, green: 0.39, blue: 0.35) : .primary.opacity(0.68) }
    var track: Color { fullColor ? Color(red: 0.12, green: 0.23, blue: 0.20).opacity(0.24) : .primary.opacity(0.24) }
    var petal: Color { fullColor ? Color(red: 0.88, green: 0.49, blue: 0.57) : .primary }
    var leaf: Color { fullColor ? Color(red: 0.25, green: 0.53, blue: 0.42) : .primary }
    var water: Color { fullColor ? Color(red: 0.34, green: 0.70, blue: 0.75) : .primary }
    var center: Color { fullColor ? Color(red: 0.91, green: 0.73, blue: 0.35) : .primary }
}

struct RafeLockGate<Content: View, LockedContent: View>: View {
    let isUnlocked: Bool
    let content: Content
    let lockedContent: LockedContent

    init(isUnlocked: Bool,
         @ViewBuilder content: () -> Content,
         @ViewBuilder lockedContent: () -> LockedContent) {
        self.isUnlocked = isUnlocked
        self.content = content()
        self.lockedContent = lockedContent()
    }

    var body: some View {
        if isUnlocked {
            content
        } else {
            lockedContent
        }
    }
}

struct RafeLockPetalShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                          control: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.28))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                          control: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.28))
        path.closeSubpath()
        return path
    }
}

struct RafeLockLeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.maxX * 0.82, y: rect.minY + rect.height * 0.02))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY),
                          control: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.maxY * 0.98))
        path.closeSubpath()
        return path
    }
}

struct RafeLockBottleShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: point(0.38, 0.04))
        path.addLine(to: point(0.62, 0.04))
        path.addLine(to: point(0.62, 0.20))
        path.addCurve(to: point(0.82, 0.35), control1: point(0.62, 0.27), control2: point(0.82, 0.25))
        path.addLine(to: point(0.82, 0.88))
        path.addQuadCurve(to: point(0.68, 0.98), control: point(0.82, 0.98))
        path.addLine(to: point(0.32, 0.98))
        path.addQuadCurve(to: point(0.18, 0.88), control: point(0.18, 0.98))
        path.addLine(to: point(0.18, 0.35))
        path.addCurve(to: point(0.38, 0.20), control1: point(0.18, 0.25), control2: point(0.38, 0.27))
        path.closeSubpath()
        return path
    }
}

struct RafeLockDay {
    let snapshot: RafeGardenSnapshot
    private let carriedSnapshot: RafeGardenSnapshot?

    init(snapshot: RafeGardenSnapshot) {
        self.snapshot = snapshot
        if !snapshot.dayKey.isEmpty, snapshot.dayKey == RafeWidgetKit.dayKey() {
            carriedSnapshot = nil
        } else if let data = RafeWidgetKit.defaults.data(forKey: "rafe.widget.snapshot"),
                  let saved = try? JSONDecoder().decode(RafeGardenSnapshot.self, from: data),
                  !saved.dayKey.isEmpty {
            carriedSnapshot = saved
        } else {
            carriedSnapshot = nil
        }
    }

    var calories: Int {
        let amount = snapshot.loggedKcal.isFinite ? max(snapshot.loggedKcal, 0) : 0
        return Int(amount.rounded())
    }

    var calorieGoal: Int? {
        let value = snapshot.targetKcal > 0 ? snapshot.targetKcal : (carriedSnapshot?.targetKcal ?? 0)
        guard value.isFinite, value > 0 else { return nil }
        return max(Int(value.rounded()), 1)
    }

    var caloriePercent: Int {
        guard let calorieGoal else { return 0 }
        return Int((Double(calories) / Double(calorieGoal) * 100).rounded())
    }

    var calorieProgress: Double {
        guard let calorieGoal else { return 0 }
        return min(max(Double(calories) / Double(calorieGoal), 0), 1)
    }

    var isOverCalorieGoal: Bool {
        guard let calorieGoal else { return false }
        return calories >= calorieGoal
    }

    var waterMilliliters: Int {
        let amount = snapshot.waterMilliliters ?? Double(snapshot.water) * 250
        return Int((amount.isFinite ? max(amount, 0) : 0).rounded())
    }

    var waterGoalMilliliters: Int {
        if let carriedSnapshot {
            let carriedGoal = carriedSnapshot.waterGoalMilliliters ?? Double(carriedSnapshot.waterGoal) * 250
            if carriedGoal.isFinite, carriedGoal > 0 {
                return max(Int(carriedGoal.rounded()), 250)
            }
        }
        let storedGoal = snapshot.waterGoalMilliliters ?? Double(snapshot.waterGoal) * 250
        return max(Int((storedGoal.isFinite && storedGoal > 0 ? storedGoal : 2000).rounded()), 250)
    }

    var waterProgress: Double {
        min(max(Double(waterMilliliters) / Double(waterGoalMilliliters), 0), 1)
    }

    var waterPercent: Int {
        Int((Double(waterMilliliters) / Double(waterGoalMilliliters) * 100).rounded())
    }

    var caloriesText: String { Self.grouped(calories) }
    var calorieGoalText: String? { calorieGoal.map(Self.grouped) }
    var calorieSummary: String {
        if let calorieGoalText { return "\(caloriesText) / \(calorieGoalText) kcal" }
        return "\(caloriesText) kcal"
    }
    var calorieAccessibility: String {
        guard let calorieGoalText else { return "Calories, \(caloriesText) kilocalories, \(caloriePercent) percent" }
        return "Calories, \(caloriesText) of \(calorieGoalText) kilocalories, \(caloriePercent) percent"
    }
    var waterLitres: String { Self.litres(waterMilliliters) }
    var waterGoalLitres: String { Self.litres(waterGoalMilliliters) }
    var waterSummary: String { "\(waterLitres) / \(waterGoalLitres) L · \(waterPercent)%" }
    var waterAccessibility: String {
        "Water, \(waterLitres) of \(waterGoalLitres) litres, \(waterPercent) percent"
    }

    private static let groupedFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    private static let litresFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private static func grouped(_ value: Int) -> String {
        groupedFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private static func litres(_ milliliters: Int) -> String {
        litresFormatter.string(from: NSNumber(value: Double(milliliters) / 1000)) ?? "0"
    }
}

private struct RafeLockPetalRing: View {
    let progress: Double
    let isOverGoal: Bool
    let size: CGFloat
    let palette: RafeLockPalette

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { index in
                RafeLockPetalShape()
                    .fill(progress >= Double(index + 1) / 8 ? palette.petal : palette.track)
                    .frame(width: size * 0.16, height: size * 0.29)
                    .offset(y: -size * 0.34)
                    .rotationEffect(.degrees(Double(index) * 45))
                    .widgetAccentable()
            }
            RafeLockLeafShape()
                .fill(isOverGoal ? palette.leaf : palette.track)
                .frame(width: size * 0.20, height: size * 0.12)
                .offset(x: size * 0.23, y: size * 0.20)
                .rotationEffect(.degrees(-28))
                .widgetAccentable()
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct RafeLockProgressRing: View {
    let progress: Double
    let lineWidth: CGFloat
    let palette: RafeLockPalette
    var fill: Color? = nil

    var body: some View {
        ZStack {
            Circle().stroke(palette.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(fill ?? palette.water,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
        .accessibilityHidden(true)
    }
}

struct RafeCaloriesCircle: View {
    let day: RafeLockDay
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = RafeLockPalette(renderingMode)
        ZStack {
            RafeLockPetalRing(progress: day.calorieProgress, isOverGoal: day.isOverCalorieGoal,
                              size: 46, palette: palette)
            VStack(spacing: 0) {
                Text(day.caloriesText)
                    .font(.system(size: 11, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                Text("kcal")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundStyle(palette.secondary)
            }
        }
        .frame(width: 50, height: 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day.calorieAccessibility))
    }
}

struct RafeDayRectangle: View {
    let day: RafeLockDay
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = RafeLockPalette(renderingMode)
        HStack(spacing: 7) {
            ZStack {
                RafeLockPetalRing(progress: day.calorieProgress, isOverGoal: day.isOverCalorieGoal,
                                  size: 32, palette: palette)
                Text("\(day.caloriePercent)%")
                    .font(.system(size: 8, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(day.calorieSummary)
                    .font(.system(size: 9.5, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                HStack(spacing: 4) {
                    RafeWaterBottleMark(level: day.waterProgress, palette: palette)
                        .frame(width: 8, height: 20)
                    Text(day.waterSummary)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(day.calorieAccessibility). \(day.waterAccessibility)"))
    }
}

struct RafeDayInline: View {
    let day: RafeLockDay

    var body: some View {
        Text("\(day.caloriesText) kcal · \(day.caloriePercent)%")
            .font(.system(size: 12, weight: .medium, design: .serif))
            .accessibilityLabel(Text(day.calorieAccessibility))
    }
}

private struct RafeWaterBottleMark: View {
    let level: Double
    let palette: RafeLockPalette

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            ZStack(alignment: .bottom) {
                RafeLockBottleShape().fill(palette.track)
                Rectangle()
                    .fill(palette.water)
                    .frame(height: height * min(max(level, 0), 1))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .clipShape(RafeLockBottleShape())
                    .widgetAccentable()
                RafeLockBottleShape().stroke(palette.secondary.opacity(0.75), lineWidth: 1)
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(palette.secondary)
                    .frame(width: geometry.size.width * 0.28, height: max(1.5, height * 0.06))
                    .position(x: geometry.size.width / 2, y: height * 0.04)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct RafeWaterFace: View {
    let snapshot: RafeGardenSnapshot
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let day = RafeLockDay(snapshot: snapshot)
        let palette = RafeLockPalette(renderingMode)
        RafeLockGate(isUnlocked: snapshot.premium) {
            ZStack {
                RafeLockProgressRing(progress: day.waterProgress, lineWidth: 3.5,
                                     palette: palette, fill: palette.water)
                    .padding(2)
                VStack(spacing: 1) {
                    RafeWaterBottleMark(level: day.waterProgress, palette: palette)
                        .frame(width: 9, height: 16)
                    Text(day.waterLitres)
                        .font(.system(size: 10, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text("L")
                        .font(.system(size: 7, weight: .medium))
                        .foregroundStyle(palette.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(day.waterAccessibility))
        } lockedContent: {
            ZStack {
                RafeLockProgressRing(progress: 0, lineWidth: 3.5, palette: palette)
                    .padding(2)
                Image(systemName: "lock.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.secondary)
            }
            .accessibilityLabel("Premium room")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(snapshot.premium ? Text(day.waterAccessibility) : Text("Premium room"))
        .widgetURL(URL(string: snapshot.premium ? "rafe://water" : "rafe://window"))
    }
}

private struct RafeWaterEntry: TimelineEntry {
    let date: Date
    let snapshot: RafeGardenSnapshot
}

private struct RafeWaterProvider: TimelineProvider {
    func placeholder(in context: Context) -> RafeWaterEntry {
        var snapshot = RafeGardenSnapshot()
        snapshot.waterMilliliters = 1250
        snapshot.waterGoalMilliliters = 2000
        snapshot.premium = true
        return RafeWaterEntry(date: .now, snapshot: snapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (RafeWaterEntry) -> Void) {
        completion(RafeWaterEntry(date: .now, snapshot: RafeWidgetKit.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RafeWaterEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0),
            matchingPolicy: .nextTime
        ) ?? Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        let currentSnapshot = RafeWidgetKit.load()
        let currentDay = RafeLockDay(snapshot: currentSnapshot)
        var tomorrowSnapshot = RafeGardenSnapshot()
        tomorrowSnapshot.premium = currentSnapshot.premium
        tomorrowSnapshot.waterGoalMilliliters = Double(currentDay.waterGoalMilliliters)
        tomorrowSnapshot.waterGoal = max(1, Int((Double(currentDay.waterGoalMilliliters) / 250).rounded()))
        completion(Timeline(entries: [
            RafeWaterEntry(date: now, snapshot: currentSnapshot),
            RafeWaterEntry(date: midnight, snapshot: tomorrowSnapshot)
        ], policy: .after(midnight)))
    }
}

struct RafeWaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RafeWaterWidget", provider: RafeWaterProvider()) { entry in
            RafeWaterFace(snapshot: entry.snapshot)
                .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        }
        .configurationDisplayName("Rafe water")
        .description("A quiet view of today's water, in litres.")
        .supportedFamilies([.accessoryCircular])
    }
}

private func rafeWaterPreviewEntry() -> RafeWaterEntry {
    var snapshot = RafeGardenSnapshot()
    snapshot.waterMilliliters = 1250
    snapshot.waterGoalMilliliters = 2000
    snapshot.premium = true
    return RafeWaterEntry(date: .now, snapshot: snapshot)
}

#Preview(as: .accessoryCircular) {
    RafeWaterWidget()
} timeline: {
    rafeWaterPreviewEntry()
}
