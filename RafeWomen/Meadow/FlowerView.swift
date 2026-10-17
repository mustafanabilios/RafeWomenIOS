import SwiftUI

struct FlowerView: View {
    let day: MeadowDay
    @ObservedObject var life: MeadowLife
    var appeared: Bool = true

    var body: some View {
        ZStack {
            if day.isFallow {
                Circle()
                    .strokeBorder(Theme.track, style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .frame(width: 14, height: 14)
                SproutTick()
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    .frame(width: 8, height: 8)
                    .offset(y: -2)
            } else {
                ForEach(0..<day.petals, id: \.self) { index in
                    Ellipse()
                        .fill(day.color.opacity(0.9))
                        .frame(width: day.size * 0.72, height: day.size * 1.2)
                        .offset(y: -day.size * 0.55)
                        .rotationEffect(.degrees(Double(index) * 360 / Double(day.petals)))

                    if day.isOver {
                        Circle()
                            .fill(Theme.coralClay)
                            .frame(width: 3.4, height: 3.4)
                            .offset(y: -day.size * 1.05)
                            .rotationEffect(.degrees(Double(index) * 360 / Double(day.petals)))
                    }
                }

                Circle()
                    .fill(Theme.surface)
                    .overlay(Circle().strokeBorder(day.color, lineWidth: 1.4))
                    .frame(width: day.size * 0.48, height: day.size * 0.48)

                if day.water {
                    Circle()
                        .fill(Theme.aquaMist)
                        .frame(width: 3.8, height: 3.8)
                        .scaleEffect(life.glintCheck ? 1.45 : 0.85)
                        .opacity(life.glintCheck ? 1 : 0.72)
                        .animation(MeadowMotion.spring, value: life.glintCheck)
                        .offset(x: day.size * 0.5, y: -day.size * 0.15)
                }
            }
        }
        .rotationEffect(.degrees(life.breezeAngle(index: day.cycleDay)))
        .animation(
            .easeInOut(duration: MeadowMotion.breezePeriod / 2)
                .delay(Double(day.cycleDay) * MeadowMotion.gustDelayPerIndex),
            value: life.motionTick
        )
        .scaleEffect(life.breatheScale())
        .animation(.easeInOut(duration: MeadowMotion.breathePeriod / 2), value: life.breathing)
        .frame(width: day.size * 2.4, height: day.size * 2.4)
        .scaleEffect(appeared ? 1 : 0.2)
        .opacity(appeared ? 1 : 0)
    }
}

private struct SproutTick: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.5, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.5, y: rect.minY + rect.height * 0.3))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: rect.minX + rect.width * 0.5, y: rect.minY),
            control2: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.2)
        )
        return path
    }
}
