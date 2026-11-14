import SwiftUI

struct DaySymbolView: View {
    let meals: Int
    let size: CGFloat

    var body: some View {
        Group {
            if meals >= 2 {
                BloomView(size: meals >= 3 ? 28 : 20)
            } else if meals == 1 {
                BudShape()
                    .fill(Theme.accentWarm)
                    .frame(width: 11, height: 15)
            } else {
                Circle()
                    .fill(Theme.accentWarm)
                    .frame(width: 5, height: 5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct BloomView: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { petal in
                Ellipse()
                    .fill(Theme.butter)
                    .frame(width: 7.4, height: 10.8)
                    .offset(y: -5.2)
                    .rotationEffect(.degrees(Double(petal) * 72))
            }
            Circle()
                .fill(Theme.accentWarm)
                .frame(width: 5.4, height: 5.4)
        }
        .frame(width: 22, height: 22)
        .scaleEffect(size / 22)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct BudShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 12
        let sy = rect.height / 16
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * sx, y: y * sy)
        }
        var path = Path()
        path.move(to: point(6, 1))
        path.addCurve(to: point(6, 14), control1: point(10, 5), control2: point(10.5, 10))
        path.addCurve(to: point(6, 1), control1: point(1.5, 10), control2: point(2, 5))
        path.closeSubpath()
        return path
    }
}
