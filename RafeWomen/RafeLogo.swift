import SwiftUI

/// Static brand mark. Decorative motion belongs around this view, never on it.
struct RafeLogo: View {
    var size: CGFloat = 96

    var body: some View {
        Group {
            if let image = UIImage(named: "rafe-logo") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                RafeLogoArtwork()
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Rafe")
    }
}

/// Brand-inspired vector fallback for builds where the supplied logo image
/// is not present in the asset catalog.
private struct RafeLogoArtwork: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            let xOffset = (size.width - scale * 100) / 2
            let yOffset = (size.height - scale * 100) / 2
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: xOffset + x * scale, y: yOffset + y * scale)
            }

            var petal: Path = Path()
            petal.move(to: point(44, 58))
            petal.addCurve(to: point(92, 9), control1: point(51, 34), control2: point(70, 13))
            petal.addCurve(to: point(44, 58), control1: point(92, 39), control2: point(68, 54))
            petal.closeSubpath()
            context.fill(petal, with: .color(Color.rafeDisabled))

            var stem = Path()
            stem.move(to: point(31, 88))
            stem.addCurve(to: point(49, 68), control1: point(43, 87), control2: point(49, 80))
            stem.addLine(to: point(49, 37))
            stem.addCurve(to: point(39, 26), control1: point(49, 30), control2: point(45, 26))
            stem.addCurve(to: point(29, 36), control1: point(33, 26), control2: point(29, 30))
            stem.addCurve(to: point(39, 44), control1: point(29, 42), control2: point(33, 44))
            stem.addCurve(to: point(43, 40), control1: point(42, 44), control2: point(43, 42))
            stem.addLine(to: point(43, 68))
            stem.addCurve(to: point(31, 82), control1: point(43, 77), control2: point(39, 82))
            stem.addCurve(to: point(15, 73), control1: point(24, 82), control2: point(19, 79))
            stem.addLine(to: point(10, 78))
            stem.addCurve(to: point(31, 88), control1: point(16, 86), control2: point(22, 88))
            stem.closeSubpath()
            context.fill(stem, with: .color(Color.rafeStroke))

            var coralSweep = Path()
            coralSweep.move(to: point(45, 66))
            coralSweep.addCurve(to: point(81, 63), control1: point(58, 56), control2: point(73, 57))
            coralSweep.addCurve(to: point(79, 91), control1: point(94, 74), control2: point(91, 88))
            coralSweep.addCurve(to: point(38, 83), control1: point(65, 99), control2: point(48, 94))
            coralSweep.addCurve(to: point(63, 86), control1: point(45, 85), control2: point(54, 88))
            coralSweep.addCurve(to: point(80, 73), control1: point(76, 85), control2: point(85, 80))
            coralSweep.addCurve(to: point(59, 65), control1: point(76, 63), control2: point(66, 62))
            coralSweep.addCurve(to: point(45, 72), control1: point(53, 66), control2: point(49, 69))
            coralSweep.closeSubpath()
            context.fill(coralSweep, with: .color(Color.rafeAccent))

            var leafVein = Path()
            leafVein.move(to: point(48, 53))
            leafVein.addCurve(to: point(83, 27), control1: point(60, 43), control2: point(72, 34))
            context.stroke(
                leafVein,
                with: .color(Color.rafeLinen),
                style: StrokeStyle(lineWidth: max(1, scale * 2), lineCap: .round)
            )
        }
        .accessibilityHidden(true)
    }
}
