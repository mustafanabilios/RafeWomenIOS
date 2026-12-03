//  RafeWidgetViews.swift
//  RafeWomen — Widget Extension (iOS 17+)
//
//  Reads the app-published snapshot. Most actions are deep links back into the
//  app's flows; the water buttons are the exception: they run an App Intent in
//  the widget process, queue the amount for the app and update the widget in
//  place, without opening the app.

import AppIntents
import WidgetKit
import SwiftUI

// MARK: - Palette (light / dark)

struct WP {
    let cream, creamDeep, ink, green, sage, terracotta, amber,
        periwinkle, track, secondary, water: Color

    init(_ dark: Bool) {
        if dark {
            cream      = Color(.sRGB, red: 21/255,  green: 36/255,  blue: 29/255)
            creamDeep  = Color(.sRGB, red: 28/255,  green: 46/255,  blue: 38/255)
            ink        = Color(.sRGB, red: 234/255, green: 242/255, blue: 236/255)
            green      = Color(.sRGB, red: 143/255, green: 214/255, blue: 186/255)
            sage       = Color(.sRGB, red: 86/255,  green: 112/255, blue: 98/255)
            terracotta = Color(.sRGB, red: 224/255, green: 132/255, blue: 118/255)
            amber      = Color(.sRGB, red: 226/255, green: 190/255, blue: 118/255)
            periwinkle = Color(.sRGB, red: 169/255, green: 180/255, blue: 232/255)
            track      = Color(.sRGB, red: 52/255,  green: 72/255,  blue: 62/255)
            secondary  = Color(.sRGB, red: 159/255, green: 180/255, blue: 168/255)
            water      = Color(.sRGB, red: 143/255, green: 216/255, blue: 224/255)
        } else {
            cream      = Color(.sRGB, red: 0.961, green: 0.945, blue: 0.906)
            creamDeep  = Color(.sRGB, red: 0.937, green: 0.914, blue: 0.863)
            ink        = Color(.sRGB, red: 0.180, green: 0.216, blue: 0.184)
            green      = Color(.sRGB, red: 0.243, green: 0.361, blue: 0.286)
            sage       = Color(.sRGB, red: 0.698, green: 0.737, blue: 0.651)
            terracotta = Color(.sRGB, red: 0.678, green: 0.322, blue: 0.278)
            amber      = Color(.sRGB, red: 0.851, green: 0.643, blue: 0.255)
            periwinkle = Color(.sRGB, red: 0.545, green: 0.576, blue: 0.788)
            track      = Color(.sRGB, red: 0.878, green: 0.855, blue: 0.792)
            secondary  = Color(.sRGB, red: 0.478, green: 0.459, blue: 0.412)
            water      = Color(.sRGB, red: 0.624, green: 0.761, blue: 0.831)
        }
    }
}

// MARK: - Aesthetic divider

struct RafeDivider: View {
    var axis: Axis = .horizontal
    var color: Color

    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: color.opacity(0),    location: 0),
                    .init(color: color.opacity(0.22), location: 0.28),
                    .init(color: color.opacity(0.22), location: 0.72),
                    .init(color: color.opacity(0),    location: 1)
                ],
                startPoint: axis == .vertical ? .top : .leading,
                endPoint:   axis == .vertical ? .bottom : .trailing
            )
            .frame(width:  axis == .vertical ? 0.8 : nil,
                   height: axis == .vertical ? nil : 0.8)

            Rectangle()
                .fill(color.opacity(0.9))
                .frame(width: 4.5, height: 4.5)
                .rotationEffect(.degrees(45))
        }
        .frame(width:  axis == .vertical ? 16 : nil,
               height: axis == .vertical ? nil : 16)
        .padding(.vertical, axis == .vertical ? 4 : 0)
        .accessibilityHidden(true)
    }
}

// MARK: - Timeline

struct RafeWidgetEntry: TimelineEntry {
    let date: Date
    let family: WidgetFamily
    let snap: RafeWidgetSnapshot
}

struct RafeWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> RafeWidgetEntry {
        .init(date: .now, family: context.family, snap: .fallback)
    }
    func getSnapshot(in context: Context, completion: @escaping (RafeWidgetEntry) -> Void) {
        completion(.init(date: .now, family: context.family, snap: .load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RafeWidgetEntry>) -> Void) {
        let entry = RafeWidgetEntry(date: .now, family: context.family, snap: .load())
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

// MARK: - Root view

struct RafeWidgetView: View {
    let entry: RafeWidgetEntry
    @Environment(\.colorScheme) private var scheme
    private var p: WP { WP(scheme == .dark) }
    private var s: RafeWidgetSnapshot { entry.snap }
    private var isLarge: Bool { entry.family == .systemLarge }

    var body: some View {
        Group {
            if isLarge { large } else { medium }
        }
        .widgetContainerBackground(p.cream)
    }

    // Three equal, centred thirds: water | ring | macros.
    private var top: some View {
        HStack(alignment: .center, spacing: 8) {
            WaterColumn(waterMl: s.waterMl, waterGoalMl: s.waterGoal,
                        compact: !isLarge, p: p)
                .frame(maxWidth: .infinity)

            ConsumedRing(progress: s.consumedFraction, kcal: s.consumedKcal,
                         goal: s.kcalGoal, diameter: isLarge ? 112 : 92, p: p)
                .frame(maxWidth: .infinity)

            macroColumn
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var medium: some View {
        top.padding(.horizontal, 12).padding(.vertical, 10)
    }

    private var large: some View {
        VStack(spacing: 10) {
            top
            RafeDivider(axis: .horizontal, color: p.ink)
            extra
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var talkToLogURL: URL {
        URL(string: "rafe://meal/add?talk=1") ?? RafeWidgetRoute.addMeal
    }

    private var macroColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("TODAY")
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(p.secondary)
                Spacer(minLength: 2)
                Text("\(s.meals.count) meals")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(p.ink)
            }
            .lineLimit(1).minimumScaleFactor(0.8)

            MacroRow(name: "Protein", value: s.protein, goal: s.proteinGoal, color: p.green, p: p)
            MacroRow(name: "Carbs", value: s.carbs, goal: s.carbsGoal, color: p.amber, p: p)
            MacroRow(name: "Fat", value: s.fat, goal: s.fatGoal, color: p.periwinkle, p: p)

            HStack(spacing: 5) {
                Link(destination: talkToLogURL) {
                    HStack(spacing: 3) {
                        Image(systemName: "waveform").font(.system(size: 8, weight: .bold))
                        Text("Talk").font(.system(size: 9.5, weight: .bold))
                    }
                    .lineLimit(1)
                    .foregroundStyle(p.green)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(Capsule().fill(p.green.opacity(0.12)))
                }
                Link(destination: RafeWidgetRoute.addMeal) {
                    HStack(spacing: 3) {
                        PlusGlyph(color: p.cream).frame(width: 8, height: 8)
                        Text("Log").font(.system(size: 9.5, weight: .bold))
                    }
                    .lineLimit(1)
                    .foregroundStyle(p.cream)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(Capsule().fill(p.green))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var extra: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("LAST MEALS")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(p.secondary)

            if s.meals.isEmpty {
                Text("Nothing logged yet — the day is yours.")
                    .font(.system(size: 11.5, weight: .semibold, design: .serif)).italic()
                    .foregroundStyle(p.secondary)
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(Array(s.meals.suffix(2).reversed())) { m in
                    HStack(spacing: 8) {
                        LeafGlyph(color: p.green).frame(width: 12, height: 12)
                        Text(m.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(p.ink)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text("\(m.kcal) kcal")
                            .font(.system(size: 11, weight: .semibold, design: .serif))
                            .foregroundStyle(p.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Text(whisper)
                .font(.system(size: 11, weight: .semibold, design: .serif)).italic()
                .foregroundStyle(p.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    private var whisper: String {
        let pct = s.consumedPercent
        if pct >= 100 { return "Full bloom — every cell says thank you." }
        if pct >= 60 { return "A steady day, gently kept." }
        if pct > 0 { return "A calm start — the garden stirs." }
        return "The bottle and the plate wait, no rush."
    }
}

// MARK: - Consumed ring

struct ConsumedRing: View {
    let progress: Double          // 0...1
    let kcal: Int
    let goal: Int
    let diameter: CGFloat
    let p: WP

    private let ticks = 60
    private var clamped: Double { min(max(progress, 0), 1) }
    private var percent: Int { Int((clamped * 100).rounded()) }

    var body: some View {
        ZStack {
            // dark green for what is consumed, sage for what is left
            ForEach(0..<ticks, id: \.self) { i in
                let a = Double(i) / Double(ticks)
                Capsule()
                    .fill(a < clamped ? p.green : p.sage)
                    .frame(width: 1.6, height: diameter * 0.055)
                    .offset(y: -diameter * 0.455)
                    .rotationEffect(.degrees(a * 360))
            }

            // the terracotta drop marks the progress point
            Image(systemName: "drop.fill")
                .font(.system(size: diameter * 0.105))
                .foregroundStyle(p.terracotta)
                .offset(y: -diameter * 0.5)
                .rotationEffect(.degrees(clamped * 360))

            // the inner content stays inside 60% of the diameter
            VStack(spacing: diameter * 0.018) {
                Text("CONSUMED")
                    .font(.system(size: max(7, diameter * 0.072), weight: .bold))
                    .tracking(diameter * 0.012)
                    .foregroundStyle(p.green)

                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(percent)")
                        .font(.system(size: diameter * 0.30, weight: .semibold, design: .serif))
                        .foregroundStyle(p.ink)
                    Text("%")
                        .font(.system(size: diameter * 0.11, weight: .medium, design: .serif))
                        .foregroundStyle(p.ink.opacity(0.7))
                }
                .lineLimit(1).minimumScaleFactor(0.7)

                Text("\(kcal) / \(goal.formatted()) kcal")
                    .font(.system(size: max(7, diameter * 0.072)))
                    .foregroundStyle(p.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: diameter * 0.60)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) percent of daily calories consumed, \(kcal) of \(goal) kilocalories")
    }
}

// MARK: - Bottle

struct BottleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let neckL = rect.minX + w * 0.36, neckR = rect.maxX - w * 0.36
        let bodyL = rect.minX + w * 0.10, bodyR = rect.maxX - w * 0.10

        p.move(to: CGPoint(x: neckL, y: rect.minY))
        p.addLine(to: CGPoint(x: neckL, y: rect.minY + h * 0.14))
        p.addQuadCurve(to: CGPoint(x: bodyL, y: rect.minY + h * 0.30),
                       control: CGPoint(x: neckL, y: rect.minY + h * 0.26))
        p.addLine(to: CGPoint(x: bodyL, y: rect.maxY - h * 0.08))
        p.addQuadCurve(to: CGPoint(x: bodyL + w * 0.10, y: rect.maxY),
                       control: CGPoint(x: bodyL, y: rect.maxY))
        p.addLine(to: CGPoint(x: bodyR - w * 0.10, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: bodyR, y: rect.maxY - h * 0.08),
                       control: CGPoint(x: bodyR, y: rect.maxY))
        p.addLine(to: CGPoint(x: bodyR, y: rect.minY + h * 0.30))
        p.addQuadCurve(to: CGPoint(x: neckR, y: rect.minY + h * 0.14),
                       control: CGPoint(x: neckR, y: rect.minY + h * 0.26))
        p.addLine(to: CGPoint(x: neckR, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

struct BottleView: View {
    let fraction: Double
    let size: CGSize
    let p: WP

    var body: some View {
        ZStack(alignment: .top) {
            BottleShape().fill(p.creamDeep.opacity(0.7))

            BottleShape()
                .fill(p.water.opacity(0.55))
                .mask(
                    GeometryReader { g in
                        Rectangle()
                            .frame(height: g.size.height * min(max(fraction, 0), 1))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                )

            BottleShape().stroke(p.ink.opacity(0.55), lineWidth: 1.1)

            GeometryReader { g in
                ForEach([0.42, 0.56, 0.70], id: \.self) { y in
                    Rectangle()
                        .fill(p.ink.opacity(0.30))
                        .frame(width: g.size.width * 0.12, height: 0.8)
                        .position(x: g.size.width * 0.74, y: g.size.height * y)
                }
            }

            RoundedRectangle(cornerRadius: 1.5)
                .fill(p.terracotta)
                .frame(width: size.width * 0.30, height: size.height * 0.055)
                .offset(y: -size.height * 0.028)
        }
        .frame(width: size.width, height: size.height)
        .padding(.top, size.height * 0.04)
        .accessibilityLabel("Water, \(Int(min(max(fraction, 0), 1) * 100)) percent of goal")
    }
}

// MARK: - Water column

struct WaterColumn: View {
    let waterMl: Int
    let waterGoalMl: Int
    let compact: Bool
    let p: WP

    private var fraction: Double {
        waterGoalMl > 0 ? min(max(Double(waterMl) / Double(waterGoalMl), 0), 1) : 0
    }

    var body: some View {
        VStack(spacing: compact ? 5 : 7) {
            Spacer(minLength: 0)
            BottleView(fraction: fraction,
                       size: compact ? CGSize(width: 30, height: 54)
                                     : CGSize(width: 36, height: 66),
                       p: p)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(Double(waterMl) / 1000, format: .number.precision(.fractionLength(2)))
                    .font(.system(size: compact ? 13 : 15, weight: .semibold, design: .serif))
                    .foregroundStyle(p.ink)
                    .contentTransition(.numericText())
                Text("/ \(Int(Double(waterGoalMl) / 1000)) L")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(p.secondary)
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            // Dims the number briefly while the tap's update is on its way.
            .invalidatableContent()

            HStack(spacing: 5) {
                WaterButton(amount: 250, filled: true, p: p)
                WaterButton(amount: 500, filled: false, p: p)
            }
            .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WaterButton: View {
    let amount: Int
    let filled: Bool
    let p: WP

    var body: some View {
        // Runs RafeAddWaterIntent in the widget extension: the amount is queued, both
        // widget snapshots are bumped and the timeline reloads. The app is not opened;
        // it saves the queued water the next time it runs.
        Button(intent: RafeAddWaterIntent(milliliters: amount)) {
            Text("+\(amount)")
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(filled ? p.cream : p.green)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(filled ? p.green : p.sage.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Add \(amount) millilitres of water"))
    }
}

// MARK: - Macros

struct MacroRow: View {
    let name: String
    let value: Int
    let goal: Int
    let color: Color
    let p: WP

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Text(name)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer(minLength: 2)
                Text("\(value)/\(goal)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(p.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.75)

            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.track).frame(height: 4)
                    Capsule().fill(color)
                        .frame(width: max(4, g.size.width * min(1, CGFloat(value) / CGFloat(max(1, goal)))),
                               height: 4)
                }
            }
            .frame(height: 4)
        }
    }
}

// MARK: - Monoline glyphs

struct LeafGlyph: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24
            var p = Path()
            p.move(to: CGPoint(x: 6 * s, y: 18 * s))
            p.addQuadCurve(to: CGPoint(x: 8 * s, y: 7 * s), control: CGPoint(x: 4 * s, y: 12 * s))
            p.addQuadCurve(to: CGPoint(x: 12 * s, y: 14 * s), control: CGPoint(x: 12 * s, y: 10 * s))
            p.addQuadCurve(to: CGPoint(x: 16 * s, y: 7 * s), control: CGPoint(x: 12 * s, y: 10 * s))
            p.addQuadCurve(to: CGPoint(x: 18 * s, y: 18 * s), control: CGPoint(x: 20 * s, y: 12 * s))
            p.closeSubpath()
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.7 * s, lineCap: .round, lineJoin: .round))
        }
    }
}

struct PlusGlyph: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24
            var p = Path()
            p.move(to: CGPoint(x: 12 * s, y: 5 * s)); p.addLine(to: CGPoint(x: 12 * s, y: 19 * s))
            p.move(to: CGPoint(x: 5 * s, y: 12 * s)); p.addLine(to: CGPoint(x: 19 * s, y: 12 * s))
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2.4 * s, lineCap: .round))
        }
    }
}

// MARK: - Container background (iOS 17+) with safe fallback

private extension View {
    @ViewBuilder func widgetContainerBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { color }
        } else {
            self.background(color)
        }
    }
}

// MARK: - Previews
// The `#Preview(as:)` form requires a type conforming to Widget, so these are
// plain previews drawn at widget size.

#Preview("Medium · Light") {
    RafeWidgetView(entry: .init(date: .now, family: .systemMedium, snap: .fallback))
        .frame(width: 338, height: 158)
}
#Preview("Medium · Dark") {
    RafeWidgetView(entry: .init(date: .now, family: .systemMedium, snap: .fallback))
        .frame(width: 338, height: 158)
        .preferredColorScheme(.dark)
}
#Preview("Large · Light") {
    RafeWidgetView(entry: .init(date: .now, family: .systemLarge, snap: .fallback))
        .frame(width: 338, height: 354)
}
#Preview("Large · Dark") {
    RafeWidgetView(entry: .init(date: .now, family: .systemLarge, snap: .fallback))
        .frame(width: 338, height: 354)
        .preferredColorScheme(.dark)
}
