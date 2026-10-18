import SwiftUI
import UIKit

// MARK: - The four elements, traced on a 200-unit grid
struct LogoR: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var p = Path()
        p.move(to: P(62,44)); p.addCurve(to: P(87,34), control1: P(66,33), control2: P(79,29))
        p.addCurve(to: P(96,53), control1: P(94,38), control2: P(96,45)); p.addLine(to: P(96,118))
        p.addCurve(to: P(112,142), control1: P(96,130), control2: P(102,138)); p.addLine(to: P(64,142))
        p.addCurve(to: P(76,118), control1: P(72,136), control2: P(76,128)); p.addLine(to: P(76,56))
        p.addCurve(to: P(62,44), control1: P(76,47), control2: P(70,43)); p.closeSubpath()
        p.move(to: P(96,88)); p.addCurve(to: P(131,62), control1: P(110,84), control2: P(122,74))
        p.addLine(to: P(146,70)); p.addCurve(to: P(100,99), control1: P(134,85), control2: P(118,95))
        p.closeSubpath(); return p
    }
}
struct LogoLeaf: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var p = Path()
        p.move(to: P(132,62)); p.addCurve(to: P(183,17), control1: P(138,39), control2: P(157,23))
        p.addCurve(to: P(138,69), control1: P(181,44), control2: P(164,63))
        p.addCurve(to: P(132,62), control1: P(136,66), control2: P(134,64)); p.closeSubpath(); return p
    }
}
struct LogoVein: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var p = Path()
        p.move(to: P(141,59)); p.addCurve(to: P(176,25), control1: P(152,45), control2: P(165,33))
        return p
    }
}
struct LogoCrescent: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var p = Path()
        p.move(to: P(150,74)); p.addCurve(to: P(169,96), control1: P(161,74), control2: P(169,84))
        p.addCurve(to: P(121,158), control1: P(169,124), control2: P(151,148))
        p.addCurve(to: P(47,148), control1: P(95,166), control2: P(65,162))
        p.addCurve(to: P(115,146), control1: P(69,156), control2: P(95,156))
        p.addCurve(to: P(151,98), control1: P(139,134), control2: P(151,116))
        p.addCurve(to: P(140,84), control1: P(151,90), control2: P(146,85))
        p.addCurve(to: P(150,74), control1: P(142,78), control2: P(146,74)); p.closeSubpath(); return p
    }
}
struct LogoSpine: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var p = Path()
        p.move(to: P(150,80)); p.addCurve(to: P(152,130), control1: P(162,92), control2: P(164,112))
        p.addCurve(to: P(84,156), control1: P(138,150), control2: P(112,160))
        p.addCurve(to: P(44,138), control1: P(66,153), control2: P(52,146))
        return p
    }
}
struct LogoWave: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var p = Path()
        p.move(to: P(40,96)); p.addCurve(to: P(64,138), control1: P(35,116), control2: P(44,132))
        p.addCurve(to: P(128,135), control1: P(86,145), control2: P(110,143))
        p.addCurve(to: P(74,130), control1: P(108,140), control2: P(88,138))
        p.addCurve(to: P(55,98), control1: P(60,122), control2: P(53,110))
        p.addCurve(to: P(40,96), control1: P(51,94), control2: P(44,93)); p.closeSubpath(); return p
    }
}

// MARK: - reveal masks (animatable)
struct RevealRect: Shape {
    var bbox: CGRect; var progress: CGFloat; var fromBottom: Bool
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        let b = CGRect(x: r.minX + bbox.minX*s, y: r.minY + bbox.minY*s,
                       width: bbox.width*s, height: bbox.height*s)
        if fromBottom {
            let h = b.height * progress
            return Path(CGRect(x: b.minX, y: b.maxY - h, width: b.width, height: h))
        } else {
            return Path(CGRect(x: b.minX, y: b.minY, width: b.width * progress, height: b.height))
        }
    }
}
struct RevealCircle: Shape {
    var center: CGPoint; var maxR: CGFloat; var progress: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func path(in r: CGRect) -> Path {
        let s = r.width / 200
        let c = CGPoint(x: r.minX + center.x*s, y: r.minY + center.y*s)
        return Path(ellipseIn: CGRect(x: c.x - maxR*s*progress, y: c.y - maxR*s*progress,
                                      width: maxR*s*progress*2, height: maxR*s*progress*2))
    }
}

// MARK: - static variants
struct RafeLogoStatic: View {
    enum Variant { case full, mono, knockout }
    var variant: Variant = .full
    var size: CGFloat = 40
    var body: some View {
        let u = size / 200
        ZStack {
            switch variant {
            case .full:
                LogoR().fill(Color.rafeLogoR)
                LogoLeaf().fill(Color.rafeSage)
                LogoVein().stroke(Color.rafeLinen, style: .init(lineWidth: 4*u, lineCap: .round))
                LogoCrescent().fill(Color.rafeCoral)
                LogoWave().fill(Color.rafeLogoWave)
            case .mono:
                LogoR().fill(Color.rafeStroke); LogoLeaf().fill(Color.rafeStroke)
                LogoCrescent().fill(Color.rafeStroke); LogoWave().fill(Color.rafeStroke)
            case .knockout:
                LogoR().stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                LogoLeaf().stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                LogoCrescent().stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                LogoWave().stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Rafe")
    }
}

// MARK: - the animated component ("The Inking")
struct RafeLogoAnimated: View {
    enum Mode: Equatable { case full, short, none, spinner }
    var size: CGFloat = 110
    var autoPlay: Mode = .none
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var d: [CGFloat] = [0, 0, 0, 0]
    @State private var ink: CGFloat = 0
    @State private var leaf: CGFloat = 0
    @State private var cres: CGFloat = 0
    @State private var wave: CGFloat = 0
    @State private var sway = false
    @State private var ripple = false
    @State private var settled = false
    @State private var breathe = false
    @State private var hideOutline = false

    var body: some View {
        if size < 40 || autoPlay == .none {
            RafeLogoStatic(variant: .full, size: size)
        } else if autoPlay == .spinner && reduce {
            RafeLogoStatic(variant: .knockout, size: size)
        } else {
            let u = size / 200
            ZStack {
                LogoR().fill(Color.rafeLogoR)
                    .mask(RevealRect(bbox: CGRect(x: 56, y: 26, width: 62, height: 120),
                                     progress: ink, fromBottom: true))
                ZStack {
                    LogoLeaf().fill(Color.rafeSage)
                        .mask(RevealCircle(center: CGPoint(x: 136, y: 66), maxR: 62, progress: leaf))
                    LogoVein().stroke(Color.rafeLinen, style: .init(lineWidth: 4*u, lineCap: .round))
                        .opacity(leaf > 0.8 ? 1 : 0)
                }
                .rotationEffect(.degrees(sway ? 3 : 0), anchor: UnitPoint(x: 0.15, y: 0.9))
                .animation(.easeInOut(duration: 0.35), value: sway)
                LogoCrescent().fill(Color.rafeCoral)
                    .mask(LogoSpine().trim(from: 0, to: cres)
                        .stroke(Color.white, style: .init(lineWidth: 34*u, lineCap: .round)))
                LogoWave().fill(Color.rafeLogoWave)
                    .mask(RevealRect(bbox: CGRect(x: 30, y: 88, width: 112, height: 56),
                                     progress: wave, fromBottom: false))
                    .offset(y: ripple ? -2*u : 0)
                    .animation(.easeInOut(duration: 0.22), value: ripple)
                ZStack {
                    LogoR().trim(from: 0, to: d[0]).stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                    LogoLeaf().trim(from: 0, to: d[1]).stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                    LogoCrescent().trim(from: 0, to: d[2]).stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                    LogoWave().trim(from: 0, to: d[3]).stroke(Color.rafeLogoOutline, lineWidth: 1.6*u)
                }
                .opacity(hideOutline || settled ? 0 : 1)
                .animation(.easeOut(duration: 0.35), value: settled)
            }
            .frame(width: size, height: size)
            .scaleEffect(breathe ? 1.015 : 1)
            .animation(.easeInOut(duration: 0.45), value: breathe)
            .onAppear { run() }
            .accessibilityLabel("Rafe")
        }
    }

    private func run() {
        switch autoPlay {
        case .none: return
        case .spinner:
            hideOutline = false
            for i in 0..<4 {
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false).delay(Double(i) * 0.15)) {
                    d[i] = 1
                }
            }
            return
        case .full, .short: break
        }
        if reduce { finishInstantly(); return }
        let short = (autoPlay == .short)
        if short { hideOutline = true }
        let steps: [(Double, () -> Void)] = short ? [
            (0.00, { withAnimation(.easeInOut(duration: 0.3)) { self.ink = 1 }; tick() }),
            (0.20, { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { self.leaf = 1 }; tick() }),
            (0.40, { withAnimation(.easeInOut(duration: 0.3)) { self.cres = 1 }; tick() }),
            (0.60, { withAnimation(.easeInOut(duration: 0.3)) { self.wave = 1 }; tick() }),
            (0.90, { withAnimation(.easeOut(duration: 0.3)) { self.settled = true; self.breathe = true }; soft()
                     DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { self.breathe = false } })
        ] : [
            (0.00, { for i in 0..<4 { withAnimation(.easeOut(duration: 0.5).delay(Double(i) * 0.12)) { self.d[i] = 1 } } }),
            (0.72, { }),
            (1.10, { withAnimation(.easeInOut(duration: 0.5)) { self.ink = 1 }; tick() }),
            (1.50, { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { self.leaf = 1 }; tick()
                     DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) {
                         withAnimation(.easeInOut(duration: 0.35)) { self.sway = true }
                         DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                             withAnimation(.easeInOut(duration: 0.35)) { self.sway = false }
                         }
                     } }),
            (1.80, { withAnimation(.easeInOut(duration: 0.5)) { self.cres = 1 }; tick() }),
            (2.20, { withAnimation(.easeInOut(duration: 0.4)) { self.wave = 1 }; tick()
                     DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                         withAnimation(.easeInOut(duration: 0.2)) { self.ripple = true }
                         DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                             withAnimation(.easeInOut(duration: 0.2)) { self.ripple = false }
                         }
                     } }),
            (2.60, { withAnimation(.easeOut(duration: 0.45)) { self.settled = true; self.breathe = true }; soft()
                     DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { self.breathe = false } })
        ]
        for (time, action) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + time) { action() }
        }
    }

    private func finishInstantly() {
        d = [1, 1, 1, 1]
        ink = 1; leaf = 1; cres = 1; wave = 1; settled = true
        hideOutline = true
    }

    private func tick() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.4)
    }

    private func soft() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
}

#Preview("Sequence") {
    VStack(spacing: 30) {
        RafeLogoAnimated(size: 160, autoPlay: .full)
        RafeLogoStatic(variant: .mono, size: 60)
        RafeLogoStatic(variant: .knockout, size: 60)
        RafeLogoAnimated(size: 44, autoPlay: .spinner)
    }.padding(40).background(Color.rafeLinen)
}
