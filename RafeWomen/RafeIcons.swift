import SwiftUI

struct HomeOutline: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(5, 11))
        path.addCurve(to: p(12, 4.6),  control1: p(6.6, 6.1),  control2: p(9.1, 4.6))
        path.addCurve(to: p(19, 11),   control1: p(14.9, 4.6), control2: p(17.4, 6.1))
        path.addLine(to: p(19, 17.4))
        path.addQuadCurve(to: p(17.2, 19.2), control: p(19, 19.2))
        path.addLine(to: p(6.8, 19.2))
        path.addQuadCurve(to: p(5, 17.4), control: p(5, 19.2))
        path.closeSubpath()
        return path
    }
}

struct HomeDoor: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(10.1, 19.2))
        path.addLine(to: p(10.1, 16.6))
        path.addCurve(to: p(12, 14.9), control1: p(10.1, 15.5), control2: p(10.9, 14.9))
        path.addCurve(to: p(13.9, 16.6), control1: p(13.1, 14.9), control2: p(13.9, 15.5))
        path.addLine(to: p(13.9, 19.2))
        return path
    }
}

struct RafeWave: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(3.5, 12.5))
        path.addCurve(to: p(10, 12.5),  control1: p(5.6, 7.0),  control2: p(7.9, 7.0))
        path.addCurve(to: p(16.5, 12.5), control1: p(12.1, 18.0), control2: p(14.4, 18.0))
        return path
    }
}

struct WaveDot: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var path = Path()
        path.addEllipse(in: CGRect(x: r.minX + (20.2-1.9)*s, y: r.minY + (12.5-1.9)*s,
                                   width: 3.8*s, height: 3.8*s))
        return path
    }
}

struct PersonHead: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var path = Path()
        path.addEllipse(in: CGRect(x: r.minX + (12-3.3)*s, y: r.minY + (8.4-3.3)*s,
                                   width: 6.6*s, height: 6.6*s))
        return path
    }
}

struct PersonShoulders: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(5.2, 19.4))
        path.addCurve(to: p(12, 13.6),  control1: p(6.3, 15.2),  control2: p(8.8, 13.6))
        path.addCurve(to: p(18.8, 19.4), control1: p(15.2, 13.6), control2: p(17.7, 15.2))
        return path
    }
}

/// Two stacked chevrons in the app's monoline style, drawn on the same
/// 24-point grid as the other Rafe icons. Points down; rotate it to point up.
struct RafeDoubleChevron: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(6.5, 6.2))
        path.addLine(to: p(12, 11.7))
        path.addLine(to: p(17.5, 6.2))
        path.move(to: p(6.5, 12.8))
        path.addLine(to: p(12, 18.3))
        path.addLine(to: p(17.5, 12.8))
        return path
    }
}

/// A bowl seen from the side, drawn in the app's monoline style with the same
/// geometry the serving-size card uses.
struct RafeBowlShape: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.addArc(center: p(12, 10.5), radius: 7.5 * s,
                    startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        path.move(to: p(9, 19.6))
        path.addLine(to: p(15, 19.6))
        return path
    }
}

struct RafeTabIcon: View {
    let tab: RafeTab
    let active: Bool
    @State private var drawn = false
    private var ink: Color { active ? Theme.accent : Theme.textSecondary }
    private var accent: Color { Theme.accent }
    private var style: StrokeStyle { .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round) }

    var body: some View {
        ZStack {
            switch tab {
            case .home:
                HomeDoor().fill(accent.opacity(drawn && active ? 1 : 0))
                HomeOutline().trim(from: 0, to: drawn ? 1 : 0).stroke(ink, style: style)
                HomeDoor().trim(from: 0, to: drawn ? 1 : 0).stroke(ink, style: style)
            case .insights:
                RafeWave().trim(from: 0, to: drawn ? 1 : 0).stroke(ink, style: style)
                WaveDot().fill(active ? accent : ink)
                    .opacity(drawn ? 1 : 0)
                    .scaleEffect(drawn ? 1 : 0.4)
            case .you:
                PersonHead().fill(accent.opacity(drawn && active ? 1 : 0))
                PersonHead().trim(from: 0, to: drawn ? 1 : 0).stroke(ink, style: style)
                PersonShoulders().trim(from: 0, to: drawn ? 1 : 0).stroke(ink, style: style)
            }
        }
        .frame(width: 22, height: 22)
        .scaleEffect(active ? 1.06 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: active)
        .animation(.easeOut(duration: 0.45).delay(0.35), value: drawn)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { drawn = true } }
    }
}