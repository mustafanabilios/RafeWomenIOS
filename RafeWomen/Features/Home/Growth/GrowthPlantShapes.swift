//
//  GrowthPlantShapes.swift
//  RafeWomen
//
//  Path drawings for the first-meal plant. Everything is authored in one
//  130 × 200 design space and scaled once, so a seed and a one-year tree
//  are the same drawing at different ages. Colours come from the active
//  theme, never from fixed hexes.
//

import SwiftUI

/// Geometry the Home band and the plant share.
enum GrowthPlantMetrics {
    /// The band the ring and the daily numbers sit in. Taller than the
    /// content so the sky above and the grass below have room for the plant.
    static let bandHeight: CGFloat = 196
    /// The plant's own frame, bottom-aligned in the band.
    static let width: CGFloat = 104
    static let height: CGFloat = 160
    /// Every drawing below is authored here, then scaled once.
    static let designSize = CGSize(width: 130, height: 200)
    /// Where the stem meets the soil, in design space.
    static let soilY: CGFloat = 178
}

private typealias GrowthPoint = (CGFloat, CGFloat) -> CGPoint

// MARK: - Plant artwork

/// One `Canvas` per stage: a seed on the hill, a sprout, a slender seedling,
/// a young sapling and finally the year-old tree.
struct GrowthPlantArtwork: View {
    let stage: GrowthPlantStage

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.rafeWinter) private var isWinter

    var body: some View {
        Canvas { context, size in
            let design = GrowthPlantMetrics.designSize
            let scale = min(size.width / design.width, size.height / design.height)
            guard scale > 0.01 else { return }
            let dx = (size.width - design.width * scale) / 2
            let dy = size.height - design.height * scale
            let point: GrowthPoint = { x, y in
                CGPoint(x: dx + x * scale, y: dy + y * scale)
            }

            var canvas = context
            if layoutDirection == .rightToLeft {
                canvas.translateBy(x: size.width, y: 0)
                canvas.scaleBy(x: -1, y: 1)
            }

            switch stage {
            case .seed:
                Self.drawSeed(in: &canvas, point: point, scale: scale)
            case .sprout:
                Self.drawSprout(in: &canvas, point: point, scale: scale)
            case .seedling:
                Self.drawSeedling(in: &canvas, point: point, scale: scale)
            case .sapling:
                Self.drawSapling(in: &canvas, point: point, scale: scale)
            case .tree:
                Self.drawTree(in: &canvas, point: point, scale: scale)
            }

            if isWinter {
                Self.drawWinterSnow(for: stage, in: &canvas, point: point, scale: scale)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Shared primitives

private extension GrowthPlantArtwork {

    static func ellipse(center: CGPoint, width: CGFloat, height: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - width / 2, y: center.y - height / 2,
                               width: width, height: height))
    }

    /// The soft oval shadow every stage stands on.
    static func groundShadow(_ context: inout GraphicsContext,
                             point: GrowthPoint,
                             scale: CGFloat,
                             width: CGFloat,
                             height: CGFloat,
                             x: CGFloat = 84) {
        let center = point(x, GrowthPlantMetrics.soilY + 2)
        context.fill(
            ellipse(center: center, width: width * scale, height: height * scale),
            with: .color(Theme.accent.opacity(0.14))
        )
    }

    /// A soft leaf: a teardrop growing along +x from its base, rotated into
    /// place. `angle` is in radians, 0 pointing right.
    static func leaf(from base: CGPoint, length: CGFloat, width: CGFloat, angle: CGFloat) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(
            to: CGPoint(x: length, y: 0),
            control1: CGPoint(x: length * 0.26, y: -width),
            control2: CGPoint(x: length * 0.74, y: -width * 0.82)
        )
        path.addCurve(
            to: .zero,
            control1: CGPoint(x: length * 0.74, y: width * 0.62),
            control2: CGPoint(x: length * 0.26, y: width * 0.52)
        )
        return path.applying(CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle))
    }

    /// Five soft petals around a warm center — the app's flower language,
    /// small enough to belong to the tree rather than sit on top of it.
    static func flower(center: CGPoint, radius: CGFloat, rotation: CGFloat) -> Path {
        var path = Path()
        for index in 0..<5 {
            var petal = Path()
            petal.move(to: .zero)
            petal.addCurve(
                to: CGPoint(x: 0, y: -radius),
                control1: CGPoint(x: -radius * 0.56, y: -radius * 0.30),
                control2: CGPoint(x: -radius * 0.44, y: -radius * 0.84)
            )
            petal.addCurve(
                to: .zero,
                control1: CGPoint(x: radius * 0.44, y: -radius * 0.84),
                control2: CGPoint(x: radius * 0.56, y: -radius * 0.30)
            )
            let angle = rotation + CGFloat(index) * (.pi * 2 / 5)
            path.addPath(petal.applying(
                CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
            ))
        }
        return path
    }

    static func strokeWidth(_ base: CGFloat, _ scale: CGFloat) -> CGFloat {
        max(0.9, base * scale)
    }
}

// MARK: - Seed

private extension GrowthPlantArtwork {

    static func drawSeed(in context: inout GraphicsContext, point: GrowthPoint, scale: CGFloat) {
        groundShadow(&context, point: point, scale: scale, width: 26, height: 5.5)
        let center = point(84, 174)
        let tilt = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: -0.30)

        let body = ellipse(center: .zero, width: 15 * scale, height: 9.6 * scale).applying(tilt)
        context.fill(body, with: .color(Theme.accentWarm.opacity(0.88)))

        var seam = Path()
        seam.move(to: CGPoint(x: -5.2 * scale, y: 1.2 * scale))
        seam.addQuadCurve(
            to: CGPoint(x: 4.4 * scale, y: -1.5 * scale),
            control: CGPoint(x: 0, y: -3.2 * scale)
        )
        context.stroke(
            seam.applying(tilt),
            with: .color(Theme.textPrimary.opacity(0.22)),
            style: StrokeStyle(lineWidth: strokeWidth(1.0, scale), lineCap: .round)
        )

        let shine = ellipse(
            center: CGPoint(x: center.x - 2.4 * scale, y: center.y - 2.3 * scale),
            width: 4.6 * scale,
            height: 2.6 * scale
        )
        context.fill(shine, with: .color(.white.opacity(0.30)))
    }
}

// MARK: - Sprout

private extension GrowthPlantArtwork {

    static func drawSprout(in context: inout GraphicsContext, point: GrowthPoint, scale: CGFloat) {
        groundShadow(&context, point: point, scale: scale, width: 30, height: 6)

        var stem = Path()
        stem.move(to: point(84, GrowthPlantMetrics.soilY))
        stem.addCurve(to: point(85, 150), control1: point(86, 168), control2: point(84, 158))
        context.stroke(
            stem,
            with: .color(Theme.accent.opacity(0.80)),
            style: StrokeStyle(lineWidth: strokeWidth(2.1, scale), lineCap: .round)
        )

        let topLeaf = leaf(from: point(85, 152), length: 15 * scale, width: 5.6 * scale, angle: -0.95)
        context.fill(topLeaf, with: .color(Theme.accent.opacity(0.42)))

        let sideLeaf = leaf(from: point(84, 164), length: 9 * scale, width: 3.6 * scale, angle: -2.35)
        context.fill(sideLeaf, with: .color(Theme.accent.opacity(0.30)))
    }
}

// MARK: - Seedling

private extension GrowthPlantArtwork {

    static func drawSeedling(in context: inout GraphicsContext, point: GrowthPoint, scale: CGFloat) {
        groundShadow(&context, point: point, scale: scale, width: 38, height: 7)

        var stem = Path()
        stem.move(to: point(84, GrowthPlantMetrics.soilY))
        stem.addCurve(to: point(83, 96), control1: point(87, 152), control2: point(80, 120))
        context.stroke(
            stem,
            with: .color(Theme.accent.opacity(0.82)),
            style: StrokeStyle(lineWidth: strokeWidth(2.3, scale), lineCap: .round)
        )

        let leftLeaf = leaf(from: point(85, 140), length: 18 * scale, width: 6.4 * scale, angle: -2.15)
        context.fill(leftLeaf, with: .color(Theme.accent.opacity(0.34)))

        let rightLeaf = leaf(from: point(84, 120), length: 21 * scale, width: 7.2 * scale, angle: -0.72)
        context.fill(rightLeaf, with: .color(Theme.accent.opacity(0.44)))

        let bud = ellipse(center: point(83, 94), width: 7 * scale, height: 11 * scale)
        context.fill(bud, with: .color(Theme.accent.opacity(0.50)))
    }
}

// MARK: - Sapling

private extension GrowthPlantArtwork {

    static func drawSapling(in context: inout GraphicsContext, point: GrowthPoint, scale: CGFloat) {
        let bark = Theme.accentWarm.opacity(0.86)
        let leafDeep = Theme.accent.opacity(0.38)
        let leafMid = Theme.accent.opacity(0.24)
        let leafLight = Theme.aquaMist.opacity(0.34)

        groundShadow(&context, point: point, scale: scale, width: 44, height: 7.5, x: 86)

        // A thinner version of the tree's trunk, with the same quiet lean.
        var trunk = Path()
        trunk.move(to: point(82, GrowthPlantMetrics.soilY))
        trunk.addCurve(to: point(83.5, 146), control1: point(81, 166), control2: point(84, 156))
        trunk.addCurve(to: point(84, 112), control1: point(83, 134), control2: point(84.5, 124))
        trunk.addLine(to: point(87.5, 112))
        trunk.addCurve(to: point(88.5, 146), control1: point(87, 124), control2: point(88.5, 134))
        trunk.addCurve(to: point(90, GrowthPlantMetrics.soilY),
                       control1: point(88, 156), control2: point(91, 166))
        trunk.closeSubpath()
        context.fill(trunk, with: .color(bark))

        var leftFork = Path()
        leftFork.move(to: point(84, 138))
        leftFork.addQuadCurve(to: point(76, 116), control: point(79, 128))
        context.stroke(leftFork, with: .color(bark),
                       style: StrokeStyle(lineWidth: strokeWidth(2.2, scale), lineCap: .round))

        var rightFork = Path()
        rightFork.move(to: point(87, 132))
        rightFork.addQuadCurve(to: point(99, 110), control: point(94, 122))
        context.stroke(rightFork, with: .color(bark),
                       style: StrokeStyle(lineWidth: strokeWidth(2.0, scale), lineCap: .round))

        // The young tree's leaves: two tufts at the fork tips and a small
        // crown still gathering above them.
        let leftTuft = leaf(from: point(76, 116), length: 13 * scale, width: 5 * scale, angle: -1.9)
        context.fill(leftTuft, with: .color(leafMid))
        let leftTuftTwo = leaf(from: point(76, 116), length: 11 * scale, width: 4.4 * scale, angle: -1.05)
        context.fill(leftTuftTwo, with: .color(leafDeep))

        let rightTuft = leaf(from: point(99, 110), length: 13 * scale, width: 5 * scale, angle: -0.85)
        context.fill(rightTuft, with: .color(leafMid))
        let rightTuftTwo = leaf(from: point(99, 110), length: 11 * scale, width: 4.4 * scale, angle: -1.85)
        context.fill(rightTuftTwo, with: .color(leafDeep))

        var crown = Path()
        crown.move(to: point(78, 112))
        crown.addCurve(to: point(77, 98), control1: point(74, 108), control2: point(74, 102))
        crown.addCurve(to: point(88, 84), control1: point(79, 90), control2: point(82, 84))
        crown.addCurve(to: point(101, 96), control1: point(96, 84), control2: point(101, 88))
        crown.addCurve(to: point(96, 112), control1: point(103, 104), control2: point(100, 110))
        crown.addCurve(to: point(78, 112), control1: point(90, 116), control2: point(84, 115))
        crown.closeSubpath()

        context.drawLayer { layer in
            layer.clip(to: crown)
            layer.fill(ellipse(center: point(82, 108), width: 26 * scale, height: 22 * scale),
                       with: .color(leafDeep))
            layer.fill(ellipse(center: point(90, 96), width: 30 * scale, height: 28 * scale),
                       with: .color(leafMid))
            layer.fill(ellipse(center: point(96, 92), width: 18 * scale, height: 14 * scale),
                       with: .color(leafLight))
        }
        context.stroke(crown, with: .color(Theme.accent.opacity(0.50)),
                       style: StrokeStyle(lineWidth: strokeWidth(1.3, scale), lineJoin: .round))

        // One blossom, still deciding to open.
        let blossom = point(83, 99)
        context.fill(flower(center: blossom, radius: 4.4 * scale, rotation: 0.5),
                     with: .color(Theme.petal.opacity(0.92)))
        context.fill(ellipse(center: blossom, width: 2.2 * scale, height: 2.2 * scale),
                     with: .color(Theme.butter))
    }
}

// MARK: - Tree

private extension GrowthPlantArtwork {

    static func drawTree(in context: inout GraphicsContext, point: GrowthPoint, scale: CGFloat) {
        let bark = Theme.accentWarm.opacity(0.86)
        let leafDeep = Theme.accent.opacity(0.40)
        let leafMid = Theme.accent.opacity(0.26)
        let leafLight = Theme.aquaMist.opacity(0.36)
        let outline = Theme.accent.opacity(0.55)

        groundShadow(&context, point: point, scale: scale, width: 52, height: 9, x: 83)

        // Trunk: a filled shape, wider at the soil, leaning gently.
        var trunk = Path()
        trunk.move(to: point(76, GrowthPlantMetrics.soilY))
        trunk.addCurve(to: point(80, 140), control1: point(74.5, 166), control2: point(78.5, 154))
        trunk.addCurve(to: point(81, 106), control1: point(81.5, 130), control2: point(80, 118))
        trunk.addLine(to: point(85.5, 106))
        trunk.addCurve(to: point(86, 140), control1: point(86.5, 118), control2: point(87.5, 132))
        trunk.addCurve(to: point(90, GrowthPlantMetrics.soilY),
                       control1: point(87.5, 156), control2: point(89.5, 166))
        trunk.closeSubpath()
        context.fill(trunk, with: .color(bark))

        // Two short root flares so it sits in the soil.
        var rootLeft = Path()
        rootLeft.move(to: point(77.5, 174))
        rootLeft.addQuadCurve(to: point(71, 178.5), control: point(73, 175))
        context.stroke(rootLeft, with: .color(bark),
                       style: StrokeStyle(lineWidth: strokeWidth(2.4, scale), lineCap: .round))

        var rootRight = Path()
        rootRight.move(to: point(88.5, 174))
        rootRight.addQuadCurve(to: point(95, 178.5), control: point(93, 175))
        context.stroke(rootRight, with: .color(bark),
                       style: StrokeStyle(lineWidth: strokeWidth(2.4, scale), lineCap: .round))

        // Forks that leave the trunk just under the crown and vanish into it.
        var leftFork = Path()
        leftFork.move(to: point(80.5, 130))
        leftFork.addQuadCurve(to: point(66, 104), control: point(70, 120))
        context.stroke(leftFork, with: .color(bark),
                       style: StrokeStyle(lineWidth: strokeWidth(2.6, scale), lineCap: .round))

        var rightFork = Path()
        rightFork.move(to: point(84, 122))
        rightFork.addQuadCurve(to: point(100, 98), control: point(94, 112))
        context.stroke(rightFork, with: .color(bark),
                       style: StrokeStyle(lineWidth: strokeWidth(2.2, scale), lineCap: .round))

        // One unified canopy with gentle lobes and a flattened underside.
        var canopy = Path()
        canopy.move(to: point(62, 88))
        canopy.addCurve(to: point(56, 66), control1: point(57, 82), control2: point(54, 74))
        canopy.addCurve(to: point(66, 40), control1: point(57, 52), control2: point(59, 42))
        canopy.addCurve(to: point(90, 26), control1: point(72, 32), control2: point(80, 26))
        canopy.addCurve(to: point(113, 40), control1: point(102, 26), control2: point(108, 30))
        canopy.addCurve(to: point(126, 64), control1: point(119, 46), control2: point(125, 52))
        canopy.addCurve(to: point(114, 86), control1: point(127, 76), control2: point(122, 82))
        canopy.addCurve(to: point(90, 96), control1: point(106, 94), control2: point(98, 96))
        canopy.addCurve(to: point(62, 88), control1: point(74, 97), control2: point(66, 92))
        canopy.closeSubpath()

        // Overlapping, unstroked leaf masses: shadow low and left, the mid
        // fill, then light from the upper right.
        context.drawLayer { layer in
            layer.clip(to: canopy)
            layer.fill(ellipse(center: point(72, 80), width: 46 * scale, height: 42 * scale),
                       with: .color(leafDeep))
            layer.fill(ellipse(center: point(64, 88), width: 30 * scale, height: 24 * scale),
                       with: .color(leafDeep))
            layer.fill(ellipse(center: point(92, 64), width: 70 * scale, height: 58 * scale),
                       with: .color(leafMid))
            layer.fill(ellipse(center: point(106, 50), width: 40 * scale, height: 30 * scale),
                       with: .color(leafLight))
            layer.fill(ellipse(center: point(84, 38), width: 34 * scale, height: 20 * scale),
                       with: .color(leafLight))
        }
        context.stroke(canopy, with: .color(outline),
                       style: StrokeStyle(lineWidth: strokeWidth(1.4, scale), lineJoin: .round))

        // Three blossoms nestled in the foliage, never stuck on top.
        let blossoms: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
            (70, 74, 5.2), (98, 56, 4.6), (84, 88, 4.0)
        ]
        for blossom in blossoms {
            let center = point(blossom.x, blossom.y)
            context.fill(flower(center: center, radius: blossom.r * scale, rotation: 0.4),
                         with: .color(Theme.petal.opacity(0.92)))
            context.fill(flower(center: center, radius: blossom.r * 0.54 * scale, rotation: 1.2),
                         with: .color(Theme.petal.opacity(0.55)))
            context.fill(ellipse(center: center,
                                 width: blossom.r * 0.52 * scale,
                                 height: blossom.r * 0.52 * scale),
                         with: .color(Theme.butter))
        }

        // A thin highlight along one edge so the trunk reads as rounded.
        var highlight = Path()
        highlight.move(to: point(85.6, 164))
        highlight.addQuadCurve(to: point(83.2, 112), control: point(85.8, 138))
        context.stroke(highlight, with: .color(.white.opacity(0.20)),
                       style: StrokeStyle(lineWidth: strokeWidth(1.2, scale), lineCap: .round))
    }
}

// MARK: - Previews

#Preview("Plant stages") {
    VStack(spacing: 18) {
        ForEach(GrowthPlantStage.allCases) { stage in
            HStack(spacing: 18) {
                GrowthPlantArtwork(stage: stage)
                    .frame(width: GrowthPlantMetrics.width, height: GrowthPlantMetrics.height)
                Text(stage.noun)
                    .font(.themeSerif(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
        }
    }
    .padding(.vertical, 24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.surface)
}

#Preview("Plant stages, dark") {
    VStack(spacing: 18) {
        ForEach(GrowthPlantStage.allCases) { stage in
            GrowthPlantArtwork(stage: stage)
                .frame(width: GrowthPlantMetrics.width, height: GrowthPlantMetrics.height)
        }
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.surface)
    .environment(\.colorScheme, .dark)
}

// MARK: - Winter

private extension GrowthPlantArtwork {

    /// A little snow on the plant in winter: a low drift at its foot and a
    /// small cap on its highest point. The seed stays as it is.
    static func drawWinterSnow(for stage: GrowthPlantStage,
                               in context: inout GraphicsContext,
                               point: GrowthPoint,
                               scale: CGFloat) {
        let cap: (x: CGFloat, top: CGFloat, width: CGFloat)
        let driftWidth: CGFloat
        switch stage {
        case .seed:
            return
        case .sprout:
            cap = (85, 146.5, 7.5)
            driftWidth = 26
        case .seedling:
            cap = (83, 87, 9.5)
            driftWidth = 32
        case .sapling:
            cap = (89, 82.2, 21)
            driftWidth = 38
        case .tree:
            cap = (90, 24.2, 38)
            driftWidth = 44
        }
        let shade = Theme.accent.opacity(0.20)

        let footCenter = point(84, GrowthPlantMetrics.soilY + 0.5)
        let drift = ellipse(center: footCenter, width: driftWidth * scale, height: 5 * scale)
        context.fill(drift.offsetBy(dx: 0, dy: 0.8), with: .color(shade))
        context.fill(drift, with: .color(.white))

        let top = point(cap.x, cap.top)
        SnowPaint.cap(&context, centerX: top.x, top: top.y, width: cap.width * scale, shade: shade)
    }
}
