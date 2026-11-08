import SwiftUI

/// Selects the day-progress ornament from the active theme while keeping
/// one accessible value and a compact treatment for small placements.
struct DayGaugeView: View {
    let fraction: Double
    let percent: Int
    let isOverGoal: Bool
    let reduceMotion: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height)
            Group {
                switch ThemeStore.shared.shapes.gauge {
                case .ring:
                    HomeRing(
                        fraction: fraction,
                        percent: percent,
                        isOverGoal: isOverGoal,
                        reduceMotion: reduceMotion,
                        diameter: diameter
                    )
                case .necklace:
                    NecklaceDayGauge(
                        fraction: fraction,
                        percent: percent,
                        isOverGoal: isOverGoal,
                        diameter: diameter
                    )
                case .arch:
                    ArchDayGauge(
                        fraction: fraction,
                        percent: percent,
                        isOverGoal: isOverGoal,
                        diameter: diameter
                    )
                case .moon:
                    MoonDayGauge(
                        fraction: fraction,
                        percent: percent,
                        isOverGoal: isOverGoal,
                        diameter: diameter
                    )
                }
            }
            .frame(width: diameter, height: diameter)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Daily progress"))
        .accessibilityValue(Text("\(percent) percent of target logged"))
    }
}

private struct NecklaceDayGauge: View {
    let fraction: Double
    let percent: Int
    let isOverGoal: Bool
    let diameter: CGFloat

    private var progress: Double { min(max(fraction, 0), 1) }
    private var beadSize: CGFloat { max(1.5, diameter * (diameter < 56 ? 0.06 : 0.045)) }
    private var radius: CGFloat { diameter * (diameter < 56 ? 0.36 : 0.38) }
    private var progressColor: Color { isOverGoal ? Theme.overGoal : Theme.accent }

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            ZStack {
                ForEach(0..<28, id: \.self) { index in
                    let angle = (Double(index) / 28 * 2 * .pi) - .pi / 2
                    let beadIsFilled = Double(index) / 28 < progress
                    Circle()
                        .fill(beadIsFilled ? progressColor : Theme.track)
                        .frame(width: beadSize, height: beadSize)
                        .position(
                            x: center.x + radius * CGFloat(cos(angle)),
                            y: center.y + radius * CGFloat(sin(angle))
                        )
                }
                GaugeCenterLabel(percent: percent, diameter: diameter)
            }
        }
    }
}

private struct ArchDayGauge: View {
    let fraction: Double
    let percent: Int
    let isOverGoal: Bool
    let diameter: CGFloat

    private var progress: Double { min(max(fraction, 0), 1) }
    private var lineWidth: CGFloat { max(2.5, diameter * 0.08) }
    private var progressColor: Color { isOverGoal ? Theme.overGoal : Theme.accent }

    var body: some View {
        ZStack {
            ArchGaugePath()
                .stroke(Theme.track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                .padding(diameter * 0.08)
            ArchGaugePath()
                .trim(from: 0, to: progress)
                .stroke(progressColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                .padding(diameter * 0.08)
                .animation(.easeInOut(duration: 0.45), value: progress)
            GaugeCenterLabel(percent: percent, diameter: diameter)
                .offset(y: diameter * 0.12)
        }
    }
}

private struct MoonDayGauge: View {
    let fraction: Double
    let percent: Int
    let isOverGoal: Bool
    let diameter: CGFloat

    private var progress: Double { min(max(fraction, 0), 1) }
    private var lineWidth: CGFloat { max(2.5, diameter * 0.075) }
    private var progressColor: Color { isOverGoal ? Theme.overGoal : Theme.accent }

    @Environment(\.colorScheme) private var colorScheme

    private var withinGoalColors: [Color] {
        colorScheme == .dark ? Theme.ringGradientDark : Theme.ringGradientLight
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: lineWidth)
                .padding(diameter * 0.1)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        colors: isOverGoal ? Theme.ringGradientOverGoal : withinGoalColors,
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + progress * 360)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(diameter * 0.1)
                .animation(.easeInOut(duration: 0.45), value: progress)

            if diameter >= 56 {
                VStack(spacing: 2) {
                    Image(systemName: "moon.fill")
                        .font(.system(size: diameter * 0.16, weight: .medium))
                        .foregroundStyle(progressColor)
                    Text("\(percent)%")
                        .font(.themeSerif(size: diameter * 0.19, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                    Text("logged")
                        .font(.system(size: max(8, diameter * 0.095), weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                Text("\(percent)%")
                    .font(.system(size: max(8, diameter * 0.27), weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
            }
        }
    }
}

private struct GaugeCenterLabel: View {
    let percent: Int
    let diameter: CGFloat

    var body: some View {
        VStack(spacing: diameter < 56 ? 0 : 2) {
            Text("\(percent)%")
                .font(.system(size: max(8, diameter * (diameter < 56 ? 0.27 : 0.19)), weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            if diameter >= 56 {
                Text("logged")
                    .font(.system(size: max(8, diameter * 0.095), weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

private struct ArchGaugePath: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let shoulderY = rect.minY + rect.height * 0.56
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.92))
        path.addLine(to: CGPoint(x: rect.minX, y: shoulderY))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: shoulderY),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.92))
        return path
    }
}
