import SwiftUI
import UIKit

// MARK: - Stage model (content data, not view hex)

enum WelcomeStage: String, CaseIterable, Identifiable, Codable {
    case cycle, pregnancy, nursing, normal
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cycle: "Cycle"
        case .pregnancy: "Pregnancy"
        case .nursing: "Nursing"
        case .normal: "Normal"
        }
    }
    var dailyKcal: Int {
        let stage: LifeStage = switch self {
        case .cycle: .cycle
        case .pregnancy: .pregnant
        case .nursing: .breastfeeding
        case .normal: .normal
        }
        return DailyTargetService.typicalStartingTarget(for: stage)
    }
    var whisper: String {
        switch self {
        case .cycle: "Energy ebbs and flows — Rafe follows, never pushes."
        case .pregnancy: "Nourishment for two, without pressure."
        case .nursing: "Steady energy for you both."
        case .normal: "Just you — your pace, your plate, your calm."
        }
    }
    var palette: StagePalette {
        switch self {
        case .cycle:     .init(accent: Color(r:180,g:88,b:106),  petalL: Color(r:242,g:184,b:198), petalD: Color(r:232,g:143,b:166), center: Color(r:242,g:215,b:140), wash: Color(r:244,g:227,b:220))
        case .pregnancy: .init(accent: Color(r:95,g:122,b:98),   petalL: Color(r:207,g:224,b:200), petalD: Color(r:169,g:196,b:158), center: Color(r:242,g:215,b:140), wash: Color(r:233,g:239,b:228))
        case .nursing:   .init(accent: Color(r:44,g:110,b:122),  petalL: Color(r:191,g:224,b:228), petalD: Color(r:143,g:199,b:206), center: Color(r:242,g:215,b:140), wash: Color(r:226,g:238,b:240))
        case .normal:    .init(accent: Color(r:156,g:122,b:36),  petalL: Color(r:246,g:227,b:184), petalD: Color(r:239,g:201,b:120), center: Color(r:232,g:163,b:174), wash: Color(r:246,g:237,b:216))
        }
    }
}
struct StagePalette { let accent, petalL, petalD, center, wash: Color }
private extension Color { init(r: Double, g: Double, b: Double) { self.init(.sRGB, red: r/255, green: g/255, blue: b/255) } }

/// The botanical plate is an illustration: it keeps its own paper and ink in
/// light and dark mode, so the flower always reads on its cream arch.
private enum PlateInk {
    static let ink = Color(r: 58, g: 46, b: 40)
    static let leaf = Color(r: 95, g: 122, b: 98)
    static let paperMid = Color(r: 246, g: 232, b: 220)
    static let paperEnd = Color(r: 239, g: 231, b: 218)
}

// MARK: - Design-space helpers (300 × 340 plate)

private enum D {
    static let w: CGFloat = 300, h: CGFloat = 340
    static let cx: CGFloat = 150, cy: CGFloat = 148
    static func p(_ x: CGFloat, _ y: CGFloat, _ r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + x / w * r.width, y: r.minY + y / h * r.height)
    }
    static func sx(_ r: CGRect) -> CGFloat { r.width / w }
    static func sy(_ r: CGRect) -> CGFloat { r.height / h }
    static let flowerAnchor = UnitPoint(x: 0.5, y: cy / h)
}

private struct ArchShape: InsettableShape {
    var insetAmount: CGFloat = 0
    func inset(by amount: CGFloat) -> ArchShape {
        var s = self
        s.insetAmount += amount
        return s
    }
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        var p = Path()
        let rad = r.width / 2
        p.move(to: CGPoint(x: r.minX, y: r.maxY - 26))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + rad))
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + rad), radius: rad,
                 startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 26))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 26, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 26, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - 26), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

private struct PetalShape: Shape {
    var angle: Double; var inner: Bool
    func path(in r: CGRect) -> Path {
        let rx: CGFloat = inner ? 20 : 26, ry: CGFloat = inner ? 32 : 42
        let cy: CGFloat = inner ? 116 : 104
        let e = Path(ellipseIn: CGRect(x: D.cx - rx, y: cy - ry, width: rx*2, height: ry*2))
        // Applied right-to-left: rotate about the flower centre, then scale to the rect.
        let t = CGAffineTransform(scaleX: D.sx(r), y: D.sy(r))
            .translatedBy(x: D.cx, y: D.cy)
            .rotated(by: angle * .pi / 180)
            .translatedBy(x: -D.cx, y: -D.cy)
        return e.applying(t)
    }
}

private struct StemShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: D.p(150,168,r))
        p.addCurve(to: D.p(150,322,r), control1: D.p(150,210,r), control2: D.p(150,250,r))
        return p
    }
}

private struct LeafShape: Shape {
    var left: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if left {
            p.move(to: D.p(150,268,r))
            p.addCurve(to: D.p(106,224,r), control1: D.p(120,262,r), control2: D.p(104,244,r))
            p.addCurve(to: D.p(150,268,r), control1: D.p(132,230,r), control2: D.p(148,248,r))
        } else {
            p.move(to: D.p(150,244,r))
            p.addCurve(to: D.p(194,200,r), control1: D.p(180,238,r), control2: D.p(196,220,r))
            p.addCurve(to: D.p(150,244,r), control1: D.p(168,206,r), control2: D.p(152,224,r))
        }
        p.closeSubpath()
        return p
    }
}

struct StageGlyph: View {
    var stage: WelcomeStage; var color: Color
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x*s + (size.width-24*s)/2, y: y*s + (size.height-24*s)/2) }
            var p = Path()
            switch stage {
            case .cycle:
                p.addArc(center: pt(13.5,10), radius: 5.5*s, startAngle: .degrees(60), endAngle: .degrees(300), clockwise: true)
            case .pregnancy:
                p.move(to: pt(12,20)); p.addLine(to: pt(12,10))
                p.move(to: pt(12,13)); p.addQuadCurve(to: pt(6,9), control: pt(7,14))
                p.move(to: pt(12,11)); p.addQuadCurve(to: pt(18,7), control: pt(17,12))
            case .nursing:
                p.move(to: pt(12,4))
                p.addCurve(to: pt(6,15), control1: pt(8,9), control2: pt(6,12))
                p.addArc(center: pt(12,15), radius: 6*s, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addCurve(to: pt(12,4), control1: pt(18,12), control2: pt(16,9))
            case .normal:
                p.addEllipse(in: CGRect(x: pt(8,8).x, y: pt(8,8).y, width: 8*s, height: 8*s))
                for i in 0..<8 {
                    let a = Double(i)*45 * .pi/180
                    p.move(to: CGPoint(x: pt(12,12).x + cos(a)*9*s, y: pt(12,12).y + sin(a)*9*s))
                    p.addLine(to: CGPoint(x: pt(12,12).x + cos(a)*11*s, y: pt(12,12).y + sin(a)*11*s))
                }
            }
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.7*s, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct ArrowGlyph: View {
    var color: Color
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height)/24
            var p = Path()
            p.move(to: CGPoint(x: 5*s, y: 12*s)); p.addLine(to: CGPoint(x: 19*s, y: 12*s))
            p.move(to: CGPoint(x: 13*s, y: 6*s)); p.addLine(to: CGPoint(x: 19*s, y: 12*s))
            p.addLine(to: CGPoint(x: 13*s, y: 18*s))
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.8*s, lineCap: .round, lineJoin: .round))
        }
    }
}

// MARK: - Blooming plate

struct BloomingPlate: View {
    var stage: WelcomeStage
    var bloomToken: Int
    var reduce: Bool
    @State private var bloomed = false
    @State private var sway = false
    @State private var drift = false
    @State private var bloomTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let r = CGRect(origin: .zero, size: geo.size)
            let pal = stage.palette
            ZStack {
                ArchShape().fill(LinearGradient(colors: [pal.petalL, PlateInk.paperMid, PlateInk.paperEnd], startPoint: .top, endPoint: .bottom))
                ArchShape().strokeBorder(PlateInk.ink.opacity(0.16), lineWidth: 1)
                ArchShape().inset(by: 7).strokeBorder(PlateInk.ink.opacity(0.10), lineWidth: 1)
                ticks(r)
                flower(r, pal)
                pollen(r, pal)
            }
        }
        .aspectRatio(D.w/D.h, contentMode: .fit)
        .shadow(color: Color.black.opacity(0.12), radius: 22, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Blooming flower, \(stage.title)")
        .onAppear { rebloom() }
        .onChange(of: bloomToken) { _, _ in rebloom() }
        .onDisappear { bloomTask?.cancel(); sway = false; drift = false }
    }

    private func rebloom() {
        bloomTask?.cancel()
        sway = false; drift = false
        if reduce {
            // Static, fully bloomed plate: no reset flicker, no looping motion.
            bloomed = true
            return
        }
        var t = Transaction()
        t.animation = nil
        t.disablesAnimations = true
        withTransaction(t) { bloomed = false }
        bloomTask = Task {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            withAnimation { bloomed = true }
            try? await Task.sleep(for: .milliseconds(2300))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 3.5).repeatForever(autoreverses: true)) { sway = true }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: false)) { drift = true }
        }
    }

    private func anim(_ d: Double) -> Animation? {
        reduce ? nil : .spring(response: 0.65, dampingFraction: 0.8).delay(d)
    }

    @ViewBuilder private func ticks(_ r: CGRect) -> some View {
        ForEach(0..<13, id: \.self) { i in
            let a = Double(-180 + i*15) * .pi/180
            let long = i % 3 == 0
            let mid: CGFloat = long ? 112 : 115
            let pos = D.p(D.cx + cos(a)*mid, D.cy + sin(a)*mid, r)
            Capsule()
                .fill(long ? PlateInk.leaf : PlateInk.ink.opacity(0.35))
                .frame(width: 3*D.sx(r), height: (long ? 16 : 10)*D.sy(r))
                .position(x: pos.x, y: pos.y)
                .rotationEffect(.degrees(Double(-180 + i*15) + 90))
                .opacity(bloomed ? 1 : 0)
                .scaleEffect(bloomed ? 1 : 0.3)
                .animation(anim(0.15 + Double(i)*0.04), value: bloomed)
        }
    }

    @ViewBuilder private func flower(_ r: CGRect, _ pal: StagePalette) -> some View {
        ZStack {
            StemShape()
                .trim(from: 0, to: bloomed ? 1 : 0)
                .stroke(PlateInk.leaf, style: StrokeStyle(lineWidth: 3*D.sx(r), lineCap: .round))
                .animation(reduce ? nil : .easeOut(duration: 0.9).delay(0.25), value: bloomed)
            LeafShape(left: true).fill(PlateInk.leaf)
                .opacity(bloomed ? 1 : 0)
                .scaleEffect(bloomed ? 1 : 0.1, anchor: UnitPoint(x: 0.5, y: 262/D.h))
                .animation(anim(0.85), value: bloomed)
            LeafShape(left: false).fill(PlateInk.leaf)
                .opacity(bloomed ? 1 : 0)
                .scaleEffect(bloomed ? 1 : 0.1, anchor: UnitPoint(x: 0.5, y: 244/D.h))
                .animation(anim(1.0), value: bloomed)
            ForEach(0..<8, id: \.self) { i in
                PetalShape(angle: Double(i)*45, inner: false).fill(pal.petalL.opacity(0.85))
                    .opacity(bloomed ? 1 : 0)
                    .scaleEffect(bloomed ? 1 : 0.05, anchor: D.flowerAnchor)
                    .animation(anim(1.0 + Double(i)*0.06), value: bloomed)
            }
            ForEach(0..<6, id: \.self) { i in
                PetalShape(angle: Double(i)*60 + 22, inner: true).fill(pal.petalD.opacity(0.9))
                    .opacity(bloomed ? 1 : 0)
                    .scaleEffect(bloomed ? 1 : 0.05, anchor: D.flowerAnchor)
                    .animation(anim(1.35 + Double(i)*0.06), value: bloomed)
            }
            Circle().fill(pal.center)
                .overlay(Circle().strokeBorder(PlateInk.ink.opacity(0.25), lineWidth: 1.2))
                .frame(width: 34*D.sx(r), height: 34*D.sx(r))
                .position(D.p(D.cx, D.cy, r))
                .opacity(bloomed ? 1 : 0)
                .scaleEffect(bloomed ? 1 : 0.2, anchor: D.flowerAnchor)
                .animation(anim(1.55), value: bloomed)
            ForEach(0..<6, id: \.self) { i in
                let a = Double(i)*60 * .pi/180
                Circle().fill(pal.center)
                    .frame(width: 4.8*D.sx(r), height: 4.8*D.sx(r))
                    .position(D.p(D.cx + cos(a)*24, D.cy + sin(a)*24, r))
                    .opacity(bloomed ? 1 : 0)
                    .animation(anim(1.8 + Double(i)*0.05), value: bloomed)
            }
        }
        .rotationEffect(.degrees(sway ? 0.8 : -0.8), anchor: UnitPoint(x: 0.5, y: 300/D.h))
    }

    @ViewBuilder private func pollen(_ r: CGRect, _ pal: StagePalette) -> some View {
        if !reduce {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(pal.petalD)
                    .frame(width: 4.4*D.sx(r), height: 4.4*D.sx(r))
                    .position(D.p(110 + CGFloat(i)*40, 210 - CGFloat(i)*14, r))
                    .opacity(drift ? 0 : (bloomed ? 0.6 : 0))
                    .offset(y: drift ? -26 : 6)
            }
        }
    }
}

// MARK: - First page

/// The first onboarding page. Sign in with Apple is driven by the host through
/// `onApple` (the app's existing AuthService flow), so no second auth path lives here.
struct WelcomeFirstPageView: View {
    var selected: Binding<WelcomeStage>? = nil
    var signInEcho: String? = nil
    var forceReduceMotion = false
    let onContinue: (WelcomeStage) -> Void
    let onApple: () -> Void
    let onPrivacy: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.rafeStage) private var room
    @State private var localStage: WelcomeStage = .cycle
    @State private var appeared = false
    @State private var bloomToken = 0
    @ScaledMetric(relativeTo: .largeTitle) private var logoSize: CGFloat = 44

    private var reduce: Bool { systemReduce || forceReduceMotion }

    private var stage: WelcomeStage {
        get { selected?.wrappedValue ?? localStage }
        nonmutating set { if let selected { selected.wrappedValue = newValue } else { localStage = newValue } }
    }

    /// Accent tints read on light paper; in dark mode text falls back to the primary ink.
    private func accentText(_ s: WelcomeStage) -> Color {
        scheme == .dark ? Color.rafeInk : s.palette.accent
    }

    var body: some View {
        GeometryReader { geo in
            // On a short screen (a closed iPhone Duo, an iPhone SE) the flower
            // is smaller, so both ways in are in sight without scrolling.
            let isTight = room.isShort && !room.isBook
            let archW = min(252, geo.size.width * 0.64) * (isTight ? 0.58 : 1)
            ZStack {
                fullBleedBackground                       // paint FIRST, full-bleed
                // One page: the flower, then the choices. A book: one each.
                RafeBookSpread {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            BloomingPlate(stage: stage, bloomToken: bloomToken, reduce: reduce)
                                .frame(width: archW, height: archW * D.h / D.w)
                                .padding(.top, isTight ? 0 : 8)
                            wordmark.padding(.top, isTight ? 10 : 16)
                            Text("Your calm nutrition companion through every season of you.")
                                .font(.rafeSerif(19, .regular).italic())
                                .foregroundStyle(Color.rafeInk.opacity(0.84))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 300)
                                .padding(.top, isTight ? 8 : 12)
                                .reveal(appeared, 1.3, reduce)
                            if !room.isBook { choices }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 4)
                        .padding(.top, isTight ? 8 : 16)
                        .padding(.bottom, isTight ? 8 : 24)
                        .frame(minHeight: geo.size.height)
                    }
                    .scrollClipDisabled()                // the stage selector bleeds to the screen edge
                    .scrollContentBackground(.hidden)    // no scroll paint at edges
                } second: {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            choices
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 24)
                        .frame(minHeight: geo.size.height)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { appeared = true }
    }

    /// Her season, what it means, and the way in.
    @ViewBuilder
    private var choices: some View {
        index.padding(.top, 16).reveal(appeared, 1.5, reduce)
        caption.padding(.top, 10).reveal(appeared, 1.62, reduce)
        if room.isBook { Color.clear.frame(height: 26) } else { Spacer(minLength: 14) }
        cta.reveal(appeared, 1.8, reduce)
        privacy.padding(.top, 6).reveal(appeared, 2.1, reduce)
    }

    /// The ONLY background paint on this page. The paint carries no padding, clip or
    /// inset of its own. The host lays this page out inside a 24pt-padded column
    /// (OnboardingV2Container.swift:37), so the field is measured against the window
    /// and offset back to the screen's origin; it then spans edge to edge regardless
    /// of any ancestor inset.
    private var fullBleedBackground: some View {
        GeometryReader { g in
            let frame = g.frame(in: .global)
            let screen = Self.windowSize
            ZStack {
                Color.rafeLinen
                RadialGradient(colors: [stage.palette.wash.opacity(scheme == .dark ? 0.16 : 0.55), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 520)
                RadialGradient(colors: [Color.rafeMint.opacity(0.10), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: 520)
            }
            .frame(width: screen.width, height: screen.height)
            .offset(x: -frame.minX, y: -frame.minY)
        }
        .ignoresSafeArea(.all)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static var windowSize: CGSize {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        return window?.bounds.size ?? UIScreen.main.bounds.size
    }

    private var wordmark: some View {
        VStack(alignment: .center, spacing: 8) {
            // Row 1 — emblem + wordmark, centered as one group
            HStack(spacing: 14) {
                RafeLogoMark(size: logoSize)
                    .opacity(appeared ? 1 : 0)
                    .scaleEffect(appeared ? 1 : 0.6)
                    .rotationEffect(.degrees(appeared ? 0 : -8))
                    .animation(reduce ? nil : .spring(response: 0.8, dampingFraction: 0.72).delay(0.7),
                               value: appeared)
                HStack(spacing: 0) {
                    ForEach(Array("Rafe".enumerated()), id: \.offset) { i, c in
                        Text(String(c))
                            .font(.rafeSerif(46, .bold))
                            .foregroundStyle(Color.rafeInk)
                            .opacity(appeared ? 1 : 0)
                            .offset(y: appeared ? 0 : 18)
                            .animation(reduce ? nil : .spring(response: 0.7, dampingFraction: 0.8).delay(0.9 + Double(i)*0.09),
                                       value: appeared)
                    }
                }
                // Letters of one Latin word: always in reading order.
                .environment(\.layoutDirection, .leftToRight)
            }

            // Row 2 — WOMEN rule, centered on the SAME page axis (not under the text)
            HStack(spacing: 10) {
                Capsule().fill(Color.rafeHairline).frame(width: 26, height: 1)
                Text("WOMEN")
                    .font(.rafeSans(10, .bold))
                    .tracking(5)
                    .foregroundStyle(Color.rafeStroke)
                Capsule().fill(Color.rafeHairline).frame(width: 26, height: 1)
            }
            .opacity(appeared ? 1 : 0)
            .animation(reduce ? nil : .easeOut(duration: 0.9).delay(1.15), value: appeared)
        }
        .frame(maxWidth: .infinity)          // one center axis = page center
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Rafe Women")
    }

    /// The selector bleeds to the screen edges (the host column pads 24, this page 4) so
    /// its fades dissolve at the true edge; its content inset restores the 28pt margin.
    private var index: some View {
        StageSelectorRow(
            stages: WelcomeStage.allCases,
            selection: Binding(get: { stage }, set: { select($0) }),
            pageInset: Self.pageMargin
        )
        .padding(.horizontal, -Self.pageMargin)
    }

    private static let pageMargin: CGFloat = 28

    private var caption: some View {
        VStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(stage.title).font(.rafeSerif(19, .bold)).foregroundStyle(Color.rafeInk)
                    Text("·").foregroundStyle(Color.rafeSub)
                    kcalLine
                }
                VStack(spacing: 2) {
                    Text(stage.title).font(.rafeSerif(19, .bold)).foregroundStyle(Color.rafeInk)
                    kcalLine
                }
            }
            .animation(reduce ? nil : .easeOut(duration: 0.4), value: stage)
            Text(stage.whisper)
                .font(.rafeSerif(11.5, .semibold).italic())
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
                .id(stage)
                .transition(.opacity)
        }
    }

    private var kcalLine: some View {
        HStack(spacing: 6) {
            Text("\(stage.dailyKcal)")
                .font(.rafeSerif(13.5, .bold)).foregroundStyle(accentText(stage))
                .contentTransition(.numericText(value: Double(stage.dailyKcal)))
            Text("kcal a day, gently kept").font(.rafeSans(11)).foregroundStyle(Color.rafeSub)
        }
    }

    private var cta: some View {
        VStack(spacing: 10) {
            Button {
                RafeFeedback.haptic(.medium())
                onContinue(stage)
            } label: {
                HStack(spacing: 10) {
                    Text("Get Started").font(.rafeSans(16, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    ArrowGlyph(color: Color.rafeOnBrand).frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.rafeOnBrand)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(Color.rafeBrand))
                .shadow(color: Color.rafeBrand.opacity(0.26), radius: 15, y: 10)
                .contentShape(Capsule())
            }
            .buttonStyle(PressStyle())

            Button(action: onApple) {
                HStack(spacing: 8) {
                    Image(systemName: "apple.logo")
                    Text("Sign in with Apple").lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.rafeSans(15, .semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Capsule().fill(Color.black))
                .overlay(Capsule().strokeBorder(Color.rafeHairline, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel("Sign in with Apple")

            if let signInEcho {
                Text(signInEcho)
                    .font(.rafeSerif(12, .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .transition(.opacity)
            }
        }
    }

    private var privacy: some View {
        Button { onPrivacy() } label: {
            (Text("Your garden stays on this device unless you turn on iCloud sync. Meal estimates use an AI service; see the ")
                .font(.rafeSans(10.5))
                .foregroundStyle(Color.rafeSub)
            + Text("Privacy Policy")
                .font(.rafeSans(10.5, .semibold))
                .foregroundStyle(Color.rafeBrand)
                .underline())
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your garden stays on this device unless you turn on iCloud sync. Meal estimates use an AI service. Privacy Policy")
        .accessibilityAddTraits(.isLink)
    }

    private func select(_ s: WelcomeStage) {
        guard s != stage else { return }
        withAnimation(reduce ? nil : .easeOut(duration: 0.4)) { stage = s }
        bloomToken += 1
        RafeFeedback.haptic(.selection)
    }
}

private extension View {
    func reveal(_ on: Bool, _ d: Double, _ reduce: Bool) -> some View {
        opacity(on ? 1 : 0)
            .offset(y: on ? 0 : 16)
            .animation(reduce ? nil : .spring(response: 0.9, dampingFraction: 0.85).delay(d), value: on)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Previews

private func previewPage(reduce: Bool = false, stage: WelcomeStage? = nil) -> some View {
    WelcomeFirstPageView(
        selected: stage.map { .constant($0) },
        forceReduceMotion: reduce,
        onContinue: { _ in }, onApple: {}, onPrivacy: {}
    )
}

#Preview("Welcome · iPhone SE") {
    previewPage().frame(width: 375, height: 667)
}
#Preview("Welcome · iPhone 15") {
    previewPage().frame(width: 393, height: 852)
}
#Preview("Welcome · Pro Max · Normal · Dark") {
    previewPage(stage: .normal).frame(width: 430, height: 932).preferredColorScheme(.dark)
}
#Preview("Welcome · Reduce Motion") {
    previewPage(reduce: true).frame(width: 393, height: 852)
}
