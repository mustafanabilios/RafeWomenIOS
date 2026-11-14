// ============================================================================
// FILE 2 of 2 — RafeWidgetViews.swift
// Add to RafeWidget (extension) target ONLY.
// Replace the existing Medium/Large content with RafeWidgetView. Keep any
// existing Small/Accessory views by branching in the @main content closure:
//   content: { entry in
//       switch entry.family {
//       case .systemMedium, .systemLarge: RafeWidgetView(entry: entry)
//       default: ExistingSmallOrAccessoryView(entry: entry)   // untouched
//       }
//   }
// and set supportedFamilies to include .systemMedium, .systemLarge.
// In the APP: handle rafe://meal/add and rafe://water/add?ml= in onOpenURL
// using the existing router; call RafeWidgetSnapshot.publish(...) + reload.
// ============================================================================
import SwiftUI
import WidgetKit

// MARK: - Palette (light / dark), derived from the approved final design

struct WP {
    let card, ink, sub, hair, mint, mintSoft, butter, peri, berry, aqua, track: Color
    init(_ dark: Bool) {
        if dark {
            card = Color(.sRGB, red: 21/255, green: 36/255, blue: 29/255)
            ink = Color(.sRGB, red: 234/255, green: 242/255, blue: 236/255)
            sub = Color(.sRGB, red: 159/255, green: 180/255, blue: 168/255)
            hair = ink.opacity(0.14); track = ink.opacity(0.16)
            mint = Color(.sRGB, red: 143/255, green: 214/255, blue: 186/255)
            mintSoft = mint.opacity(0.16)
            butter = Color(.sRGB, red: 242/255, green: 215/255, blue: 140/255)
            peri = Color(.sRGB, red: 169/255, green: 180/255, blue: 232/255)
            berry = Color(.sRGB, red: 232/255, green: 163/255, blue: 174/255)
            aqua = Color(.sRGB, red: 143/255, green: 216/255, blue: 224/255)
        } else {
            card = Color(.sRGB, red: 247/255, green: 242/255, blue: 235/255)
            ink = Color(.sRGB, red: 31/255, green: 58/255, blue: 52/255)
            sub = Color(.sRGB, red: 90/255, green: 107/255, blue: 98/255)
            hair = ink.opacity(0.12); track = ink.opacity(0.14)
            mint = Color(.sRGB, red: 47/255, green: 107/255, blue: 90/255)
            mintSoft = mint.opacity(0.12)
            butter = Color(.sRGB, red: 232/255, green: 199/255, blue: 102/255)
            peri = Color(.sRGB, red: 154/255, green: 167/255, blue: 224/255)
            berry = Color(.sRGB, red: 180/255, green: 88/255, blue: 106/255)
            aqua = Color(.sRGB, red: 124/255, green: 199/255, blue: 210/255)
        }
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

    var body: some View {
        Group {
            switch entry.family {
            case .systemLarge: large
            default: medium
            }
        }
        .widgetContainerBackground(p.card)
    }

    private var top: some View {
        HStack(alignment: .center, spacing: 14) {
            waterColumn
            ConsumedRing(fraction: s.consumedFraction, percent: s.consumedPercent,
                         consumed: s.consumedKcal, goal: s.kcalGoal, p: p)
                .frame(width: 118, height: 118)
            macroColumn
        }
    }

    private var medium: some View { top.padding(16) }

    private var large: some View {
        VStack(spacing: 0) {
            top.padding(16)
            VStack(alignment: .leading, spacing: 8) {
                Divider().overlay(p.hair)
                Text("LAST MEALS").font(.system(size: 9, weight: .bold)).tracking(1.6).foregroundStyle(p.sub)
                if s.meals.isEmpty {
                    Text("Nothing logged yet — the day is yours.")
                        .font(.system(size: 11.5, weight: .semibold, design: .serif)).italic()
                        .foregroundStyle(p.sub).frame(maxWidth: .infinity).padding(.vertical, 6)
                } else {
                    ForEach(Array(s.meals.suffix(3).reversed())) { m in
                        HStack(spacing: 8) {
                            LeafGlyph(color: p.mint).frame(width: 13, height: 13)
                            Text(m.name).font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(p.ink).lineLimit(1)
                            Spacer()
                            Text("\(m.kcal)").font(.system(size: 12, weight: .bold, design: .serif))
                                .foregroundStyle(p.sub)
                        }
                        .padding(.vertical, 5)
                    }
                }
                Text(whisper).font(.system(size: 11, weight: .semibold, design: .serif)).italic()
                    .foregroundStyle(p.sub).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16).padding(.bottom, 14)
        }
    }

    private var whisper: String {
        let pct = s.consumedPercent
        if pct >= 100 { return "Full bloom — every cell says thank you." }
        if pct >= 60 { return "A steady day, gently kept." }
        if pct > 0 { return "A calm start — the garden stirs." }
        return "The bottle and the plate wait, no rush."
    }

    private var waterColumn: some View {
        VStack(spacing: 6) {
            WaterBottle(fraction: s.waterFraction, p: p).frame(width: 50, height: 86)
            HStack(spacing: 2) {
                Text(String(format: "%.2f", Double(s.waterMl) / 1000))
                    .font(.system(size: 15, weight: .bold, design: .serif)).foregroundStyle(p.ink)
                Text("/ \(s.waterGoal / 1000) L").font(.system(size: 10, weight: .semibold)).foregroundStyle(p.sub)
            }
            HStack(spacing: 5) {
                Link(destination: RafeWidgetRoute.addWater(250)) {
                    Text("+250").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(p.card).padding(.horizontal, 9).frame(height: 24)
                        .background(Capsule().fill(p.mint))
                }
                Link(destination: RafeWidgetRoute.addWater(500)) {
                    Text("+500").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(p.ink).padding(.horizontal, 9).frame(height: 24)
                        .background(Capsule().fill(p.track))
                }
            }
        }
        .frame(width: 88)
    }

    private var macroColumn: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("TODAY").font(.system(size: 9, weight: .bold)).tracking(1.6).foregroundStyle(p.sub)
                Spacer()
                Text("\(s.meals.count) meal\(s.meals.count == 1 ? "" : "s")")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(p.ink)
            }
            MacroRow(label: "Protein", value: s.protein, goal: s.proteinGoal, color: p.mint, p: p)
            MacroRow(label: "Carbs", value: s.carbs, goal: s.carbsGoal, color: p.butter, p: p)
            MacroRow(label: "Fat", value: s.fat, goal: s.fatGoal, color: p.peri, p: p)
            Link(destination: RafeWidgetRoute.addMeal) {
                HStack(spacing: 7) {
                    PlusGlyph(color: p.card).frame(width: 12, height: 12)
                    Text("Log meal").font(.system(size: 12.5, weight: .bold))
                }
                .foregroundStyle(p.card).frame(maxWidth: .infinity).frame(height: 36)
                .background(Capsule().fill(p.mint))
            }
        }
    }
}

// MARK: - Consumed ring (shows % CONSUMED, not remaining)

struct ConsumedRing: View {
    let fraction: Double; let percent: Int; let consumed: Int; let goal: Int; let p: WP
    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2 - 5
                let lit = Int((fraction * 40).rounded())
                for i in 0..<40 {
                    let a = Double(i) * 9 - 90
                    let rad = a * .pi / 180
                    let on = i < lit
                    var path = Path()
                    path.move(to: CGPoint(x: c.x + cos(rad) * (r - 7), y: c.y + sin(rad) * (r - 7)))
                    path.addLine(to: CGPoint(x: c.x + cos(rad) * r, y: c.y + sin(rad) * r))
                    ctx.stroke(path, with: .color(on ? p.mint : p.track),
                               style: StrokeStyle(lineWidth: on ? 3.4 : 3, lineCap: .round))
                }
                let ca = (fraction * 360 - 90) * .pi / 180
                let cx = c.x + cos(ca) * (r - 3.5), cy = c.y + sin(ca) * (r - 3.5)
                var leaf = Path()
                leaf.move(to: CGPoint(x: 0, y: -7))
                leaf.addCurve(to: CGPoint(x: 0, y: 7), control1: CGPoint(x: 4, y: -3), control2: CGPoint(x: 4, y: 3))
                leaf.addCurve(to: CGPoint(x: 0, y: -7), control1: CGPoint(x: -4, y: 3), control2: CGPoint(x: -4, y: -3))
                ctx.drawLayer { layer in
                    layer.translateBy(x: cx, y: cy)
                    layer.rotate(by: .degrees(fraction * 360))
                    layer.fill(leaf, with: .color(p.berry))
                }
            }
            VStack(spacing: 1) {
                Text("CONSUMED").font(.system(size: 8, weight: .bold)).tracking(1.4).foregroundStyle(p.mint)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(percent)").font(.system(size: 30, weight: .bold, design: .serif)).foregroundStyle(p.ink)
                    Text("%").font(.system(size: 14, weight: .bold, design: .serif)).foregroundStyle(p.mint)
                }
                Text("\(consumed) / \(goal) kcal").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(p.sub)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) percent of daily calories consumed, \(consumed) of \(goal) kilocalories")
    }
}

// MARK: - Water bottle

struct WaterBottle: View {
    let fraction: Double; let p: WP
    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 60, sy = size.height / 100
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            var glass = Path()
            glass.move(to: pt(22, 14)); glass.addLine(to: pt(22, 26))
            glass.addCurve(to: pt(12, 46), control1: pt(22, 32), control2: pt(12, 36))
            glass.addLine(to: pt(12, 84))
            glass.addCurve(to: pt(30, 96), control1: pt(12, 92), control2: pt(18, 96))
            glass.addCurve(to: pt(48, 84), control1: pt(42, 96), control2: pt(48, 92))
            glass.addLine(to: pt(48, 46))
            glass.addCurve(to: pt(38, 26), control1: pt(48, 36), control2: pt(38, 32))
            glass.addLine(to: pt(38, 14)); glass.closeSubpath()
            ctx.fill(glass, with: .color(p.track.opacity(0.35)))
            ctx.stroke(glass, with: .color(p.sub), lineWidth: 1.2)
            let top = 96 - fraction * (96 - 20)
            var water = Path()
            water.move(to: pt(8, top))
            water.addQuadCurve(to: pt(30, top), control: pt(19, top - 4))
            water.addQuadCurve(to: pt(52, top), control: pt(41, top + 4))
            water.addLine(to: pt(52, 100)); water.addLine(to: pt(8, 100)); water.closeSubpath()
            ctx.drawLayer { layer in
                layer.clip(to: glass)
                layer.fill(water, with: .color(p.aqua.opacity(0.85)))
            }
            var cap = Path()
            cap.addRoundedRect(in: CGRect(x: pt(22, 6).x, y: pt(22, 6).y, width: 16 * sx, height: 9 * sy),
                               cornerSize: CGSize(width: 3 * sx, height: 3 * sy))
            ctx.fill(cap, with: .color(p.berry))
            for y in [50.0, 66.0, 82.0] {
                var t = Path(); t.move(to: pt(44, y)); t.addLine(to: pt(48, y))
                ctx.stroke(t, with: .color(p.sub.opacity(0.6)), lineWidth: 1)
            }
        }
        .accessibilityLabel("Water, \(Int(fraction * 100)) percent of goal")
    }
}

// MARK: - Macro row

struct MacroRow: View {
    let label: String; let value: Int; let goal: Int; let color: Color; let p: WP
    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(label).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(p.ink)
                Spacer()
                Text("\(value)/\(goal)").font(.system(size: 10.5, weight: .medium)).foregroundStyle(p.sub)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.track).frame(height: 5)
                    Capsule().fill(color)
                        .frame(width: max(5, geo.size.width * min(1, CGFloat(value) / CGFloat(max(1, goal)))), height: 5)
                }
            }
            .frame(height: 5)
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
