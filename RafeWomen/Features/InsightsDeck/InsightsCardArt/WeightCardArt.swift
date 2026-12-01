//
//  WeightCardArt.swift
//  RafeWomen
//
//  The approved petal-dusk poster. It is decorative artwork only: real
//  measurements stay in the sheet's chart and never alter this path.
//

import SwiftUI

struct WeightCardArt: View {
    let isActive: Bool
    let backOffset: CGFloat
    let frontOffset: CGFloat
    /// Kept for source compatibility. Poster artwork deliberately ignores it;
    /// the real trend chart is shown in the Weight sheet.
    var trendPoints: [WeightRecord] = []

    var body: some View {
        GeometryReader { proxy in
            let space = PosterSpace(canvasSize: proxy.size)
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    gradient: InsightsDeckPalette.posterGradient(for: .weight),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .drawingGroup()

                PosterLayer(space: space, parallax: backOffset) {
                    ZStack(alignment: .topLeading) {
                        PosterCircle(space: space, x: 196, y: 128, radius: 120, fill: InsightsDeckPalette.weightSun, fillOpacity: 0.22)
                        PosterSVGPath(space: space, kind: .weightRearHillOne)
                            .fill(InsightsDeckPalette.weightHillOne.opacity(0.7))
                        PosterSVGPath(space: space, kind: .weightRearHillTwo)
                            .fill(InsightsDeckPalette.weightHillTwo.opacity(0.6))
                    }
                }
                .drawingGroup()

                PosterLayer(space: space, parallax: frontOffset) {
                    frontStaticArtwork(space: space)
                }
                .drawingGroup()

                AmbientClock(isActive: isActive) { time in
                    Canvas { context, _ in
                        let breathing = PosterMotion.breatheScale(time: time)
                        PosterCanvas.fillCircle(
                            &context, space: space, x: 196, y: 128,
                            radius: 24 * breathing,
                            color: InsightsDeckPalette.weightSun
                        )

                        let pulse = PosterMotion.pulseFrame(time: time)
                        PosterCanvas.strokeCircle(
                            &context, space: space, x: 150, y: 300,
                            radius: 9 * pulse.scale,
                            color: InsightsDeckPalette.pine,
                            opacity: pulse.opacity,
                            lineWidth: 2
                        )

                        for petal in PosterArtData.weightPetals {
                            let rise = PosterMotion.riseFrame(time: time, delay: petal.delay, duration: petal.duration)
                            PosterCanvas.fillEllipse(
                                &context,
                                space: space,
                                x: petal.x,
                                y: petal.y + rise.offsetY,
                                radiusX: 3.6,
                                radiusY: 6.4,
                                rotation: rise.rotation,
                                color: petal.colour.color,
                                opacity: rise.opacity
                            )
                        }
                    }
                    .frame(width: space.layerSize.width, height: space.layerSize.height)
                    .offset(x: space.layerOffset(frontOffset))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }

    private func frontStaticArtwork(space: PosterSpace) -> some View {
        ZStack(alignment: .topLeading) {
            PosterCircle(space: space, x: 196, y: 128, radius: 70, fill: InsightsDeckPalette.summaryButter, fillOpacity: 0.2)
            PosterCircle(space: space, x: 196, y: 128, radius: 44, fill: InsightsDeckPalette.summaryButter, fillOpacity: 0.38)

            PosterSVGPath(space: space, kind: .weightTrail)
                .stroke(
                    InsightsDeckPalette.weightPath.opacity(0.95),
                    style: StrokeStyle(lineWidth: space.length(14), lineCap: .round, lineJoin: .round)
                )
            PosterSVGPath(space: space, kind: .weightTrail)
                .stroke(
                    InsightsDeckPalette.weightPetal,
                    style: StrokeStyle(lineWidth: space.length(2), lineCap: .round, dash: [space.length(1), space.length(9)])
                )
            PosterCircle(space: space, x: 150, y: 300, radius: 9, fill: InsightsDeckPalette.pine)
        }
    }
}
