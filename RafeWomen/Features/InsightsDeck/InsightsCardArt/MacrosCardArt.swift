//
//  MacrosCardArt.swift
//  RafeWomen
//
//  The approved aqua poster: three multiply-blended drifting orbs and the
//  exact twelve floating seeds, drawn in the inline SVG coordinate space.
//

import SwiftUI

struct MacrosCardArt: View {
    let isActive: Bool
    let backOffset: CGFloat
    let frontOffset: CGFloat
    /// Protein, carbohydrate and fat multipliers, in that order.
    var orbScales: [Double] = [1, 1, 1]

    var body: some View {
        GeometryReader { proxy in
            let space = PosterSpace(canvasSize: proxy.size)
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    gradient: InsightsDeckPalette.posterGradient(for: .macros),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .drawingGroup()

                AmbientClock(isActive: isActive) { time in
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            drawOrbs(context: &context, space: space, time: time)
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .compositingGroup()
                        .blendMode(.multiply)
                        .offset(x: space.layerOffset(backOffset))

                        Canvas { context, _ in
                            for seed in PosterArtData.macroSeeds {
                                PosterCanvas.fillEllipse(
                                    &context,
                                    space: space,
                                    x: seed.x,
                                    y: seed.y + PosterMotion.floatY(time: time, delay: seed.delay),
                                    radiusX: seed.radiusX,
                                    radiusY: seed.radiusY,
                                    color: seed.colour.color
                                )
                            }
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .offset(x: space.layerOffset(frontOffset))
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }

    private func drawOrbs(context: inout GraphicsContext, space: PosterSpace, time: TimeInterval) {
        let orbs: [(x: CGFloat, y: CGFloat, radius: CGFloat, scaleIndex: Int, drift: CGSize, color: Color, opacity: Double)] = [
            (104, 228, 92, 0, PosterMotion.drift1(time: time), InsightsDeckPalette.macrosMoss, 0.92),
            (196, 236, 92, 1, PosterMotion.drift2(time: time), InsightsDeckPalette.macrosButter, 1),
            (150, 312, 92, 2, PosterMotion.drift3(time: time), InsightsDeckPalette.macrosPeriwinkle, 1)
        ]

        for orb in orbs {
            var blendContext = context
            blendContext.blendMode = .multiply
            let x = orb.x + orb.drift.width
            let y = orb.y + orb.drift.height
            PosterCanvas.fillCircle(
                &blendContext,
                space: space,
                x: x,
                y: y,
                radius: orb.radius * PosterArtData.macroOrbScale(index: orb.scaleIndex, scales: orbScales),
                color: orb.color,
                opacity: orb.opacity
            )
        }
    }

}
