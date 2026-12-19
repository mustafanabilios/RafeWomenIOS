//
//  HomeMeadowBackdrop.swift
//  RafeWomen
//
//  The quiet sky, hill and grass the first-meal plant grows on. It sits
//  behind the ring and the daily numbers only — never behind the header
//  or the macro row — so the ring stays the hero.
//

import SwiftUI

struct HomeMeadowBackdrop: View {
    /// The card shows the soft sky wash; the share image paints its own,
    /// so it asks for the hill and grass alone.
    var showsSky = true

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.rafeWinter) private var isWinter
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            guard width > 4, height > 4 else { return }

            let mirrored = layoutDirection == .rightToLeft
            func x(_ fraction: CGFloat) -> CGFloat {
                mirrored ? width * (1 - fraction) : width * fraction
            }

            if showsSky {
                let sky = Path(
                    roundedRect: CGRect(origin: .zero, size: size),
                    cornerRadius: 18,
                    style: .continuous
                )
                context.fill(sky, with: .color(Theme.accent.opacity(0.045)))
            }

            // A gentle hill, cresting under the plant on the trailing side.
            let crest = height * 0.095
            var hill = Path()
            hill.move(to: CGPoint(x: x(0), y: height))
            hill.addCurve(
                to: CGPoint(x: x(0.34), y: height - crest * 0.68),
                control1: CGPoint(x: x(0.12), y: height - crest * 0.10),
                control2: CGPoint(x: x(0.22), y: height - crest * 0.68)
            )
            hill.addCurve(
                to: CGPoint(x: x(0.86), y: height - crest),
                control1: CGPoint(x: x(0.55), y: height - crest * 0.70),
                control2: CGPoint(x: x(0.70), y: height - crest * 1.16)
            )
            hill.addCurve(
                to: CGPoint(x: x(1), y: height - crest * 0.45),
                control1: CGPoint(x: x(0.94), y: height - crest * 0.80),
                control2: CGPoint(x: x(1), y: height - crest * 0.62)
            )
            hill.addLine(to: CGPoint(x: x(1), y: height))
            hill.closeSubpath()
            context.fill(hill, with: .color(Theme.accent.opacity(0.10)))

            // The same crest again, open, for the winter snow to lie on.
            var ridge = Path()
            ridge.move(to: CGPoint(x: x(0), y: height))
            ridge.addCurve(
                to: CGPoint(x: x(0.34), y: height - crest * 0.68),
                control1: CGPoint(x: x(0.12), y: height - crest * 0.10),
                control2: CGPoint(x: x(0.22), y: height - crest * 0.68)
            )
            ridge.addCurve(
                to: CGPoint(x: x(0.86), y: height - crest),
                control1: CGPoint(x: x(0.55), y: height - crest * 0.70),
                control2: CGPoint(x: x(0.70), y: height - crest * 1.16)
            )
            ridge.addCurve(
                to: CGPoint(x: x(1), y: height - crest * 0.45),
                control1: CGPoint(x: x(0.94), y: height - crest * 0.80),
                control2: CGPoint(x: x(1), y: height - crest * 0.62)
            )

            // A handful of blades, only where the plant lives, so the ring
            // keeps its clean ground.
            let blades: [(t: CGFloat, length: CGFloat, lean: CGFloat)] = [
                (0.58, 7, 1.6), (0.66, 10, -1.2), (0.74, 6, 1.1),
                (0.82, 11, -1.8), (0.90, 8, 1.4), (0.96, 6, -1.0),
                (0.16, 5, 1.0), (0.27, 4, -0.8)
            ]
            let unit = min(max(crest / 17, 0.5), 2.6)
            for blade in blades {
                let baseY = height - crest * 0.22
                let lean = blade.lean * unit * (mirrored ? -1 : 1)
                let length = blade.length * unit
                var path = Path()
                path.move(to: CGPoint(x: x(blade.t), y: baseY))
                path.addQuadCurve(
                    to: CGPoint(x: x(blade.t) + lean, y: baseY - length),
                    control: CGPoint(x: x(blade.t) + lean * 0.45, y: baseY - length * 0.55)
                )
                context.stroke(
                    path,
                    with: .color(Theme.accent.opacity(0.26)),
                    style: StrokeStyle(lineWidth: max(1, unit), lineCap: .round)
                )
            }

            // Winter: a thin layer of settled snow along the crest. Still,
            // drawn once, nothing moves.
            if isWinter {
                var snow = context
                snow.clip(to: Path(
                    roundedRect: CGRect(origin: .zero, size: size),
                    cornerRadius: 18,
                    style: .continuous
                ))
                let thickness = max(2.6, 3.4 * min(unit, 1.4))
                snow.stroke(
                    ridge.offsetBy(dx: 0, dy: 0.8),
                    with: .color(Theme.accent.opacity(colorScheme == .dark ? 0.0 : 0.16)),
                    style: StrokeStyle(lineWidth: thickness, lineCap: .round, lineJoin: .round)
                )
                snow.stroke(
                    ridge.offsetBy(dx: 0, dy: -thickness * 0.2),
                    with: .color(.white.opacity(colorScheme == .dark ? 0.82 : 0.96)),
                    style: StrokeStyle(lineWidth: thickness, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview("Meadow backdrop") {
    VStack(spacing: 20) {
        HomeMeadowBackdrop()
            .frame(height: GrowthPlantMetrics.bandHeight)
        HomeMeadowBackdrop()
            .frame(height: GrowthPlantMetrics.bandHeight)
            .environment(\.colorScheme, .dark)
    }
    .padding(20)
    .background(Theme.surface)
}
