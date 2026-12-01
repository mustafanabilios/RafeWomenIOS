//
//  SummaryCardArt.swift
//  RafeWomen
//
//  The approved butter-to-petal poster, mapped from its inline SVG.
//  Static circles and the hill are rasterised once; breathing and orbit
//  motion share one ambient clock.
//

import SwiftUI

struct SummaryCardArt: View {
    let isActive: Bool
    let backOffset: CGFloat
    let frontOffset: CGFloat

    private static let orbitMarks: [(CGFloat, CGFloat, Int)] = [
        (150, 222, 0), (293, 382, 1), (56, 384, 2), (26, 243, 3)
    ]

    var body: some View {
        GeometryReader { proxy in
            let space = PosterSpace(canvasSize: proxy.size)
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    gradient: InsightsDeckPalette.posterGradient(for: .summary),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .drawingGroup()

                PosterLayer(space: space, parallax: backOffset) {
                    backArtwork(space: space)
                }
                .drawingGroup()

                AmbientClock(isActive: isActive) { time in
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            let scale = PosterMotion.breatheScale(time: time)
                            PosterCanvas.fillCircle(
                                &context,
                                space: space,
                                x: 150,
                                y: 330,
                                radius: 64 * scale,
                                color: InsightsDeckPalette.summaryCentre
                            )
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .offset(x: space.layerOffset(backOffset))

                        Canvas { context, _ in
                            drawOrbitingMedallions(context: &context, space: space, time: time)
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .offset(x: space.layerOffset(frontOffset))
                    }
                }

                PosterLayer(space: space, parallax: backOffset) {
                    backForeground(space: space)
                }
                .drawingGroup()
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }

    private func backArtwork(space: PosterSpace) -> some View {
        ZStack(alignment: .topLeading) {
            PosterCircle(space: space, x: 150, y: 330, radius: 250, fill: InsightsDeckPalette.summaryHalo, fillOpacity: 0.14)
            PosterCircle(space: space, x: 150, y: 330, radius: 200, fill: InsightsDeckPalette.summaryHalo, fillOpacity: 0.18)
            PosterCircle(space: space, x: 150, y: 330, radius: 152, fill: InsightsDeckPalette.summaryHalo, fillOpacity: 0.26)
            PosterCircle(space: space, x: 150, y: 330, radius: 108, fill: InsightsDeckPalette.summaryHalo, fillOpacity: 0.50)

            PosterSVGPath(space: space, kind: .summaryHill)
                .fill(InsightsDeckPalette.summaryPetal.opacity(0.6))
        }
    }

    private func backForeground(space: PosterSpace) -> some View {
        ZStack(alignment: .topLeading) {
            PosterCircle(space: space, x: 150, y: 330, radius: 108, fill: nil, stroke: InsightsDeckPalette.pine, strokeOpacity: 0.2, lineWidth: 1)
            PosterCircle(space: space, x: 150, y: 330, radius: 152, fill: nil, stroke: InsightsDeckPalette.pine, strokeOpacity: 0.2, lineWidth: 1)
            PosterCircle(space: space, x: 150, y: 330, radius: 200, fill: nil, stroke: InsightsDeckPalette.pine, strokeOpacity: 0.2, lineWidth: 1)
        }
    }

    private func drawOrbitingMedallions(context: inout GraphicsContext, space: PosterSpace, time: TimeInterval) {
        let spin = PosterMotion.spinDegrees(time: time)
        for (x, y, kind) in Self.orbitMarks {
            let orbitPosition = PosterSpace.rotatedPoint(x: x, y: y, around: CGPoint(x: 150, y: 330), degrees: spin)
            let center = space.point(x: orbitPosition.x, y: orbitPosition.y)
            var medallion = context
            medallion.translateBy(x: center.x, y: center.y)
            medallion.rotate(by: .degrees(-spin))

            PosterCanvas.fillLocalEllipse(
                &medallion,
                space: space,
                x: 0,
                y: 0,
                radiusX: 23,
                radiusY: 23,
                color: InsightsDeckPalette.summaryMedallion
            )
            PosterCanvas.strokeLocalEllipse(
                &medallion,
                space: space,
                x: 0,
                y: 0,
                radiusX: 23,
                radiusY: 23,
                color: InsightsDeckPalette.pine,
                opacity: 0.18,
                lineWidth: 1
            )

            switch kind {
            case 0:
                for petal in PosterArtData.summaryPetals {
                    PosterCanvas.fillLocalEllipse(
                        &medallion,
                        space: space,
                        x: petal.x,
                        y: petal.y,
                        radiusX: 3.6,
                        radiusY: 5.4,
                        rotation: petal.rotation,
                        color: InsightsDeckPalette.summaryPetal
                    )
                    PosterCanvas.strokeLocalEllipse(
                        &medallion,
                        space: space,
                        x: petal.x,
                        y: petal.y,
                        radiusX: 3.6,
                        radiusY: 5.4,
                        rotation: petal.rotation,
                        color: InsightsDeckPalette.pine,
                        lineWidth: 0.8
                    )
                }
                PosterCanvas.fillLocalEllipse(
                    &medallion, space: space, x: 0, y: 0, radiusX: 2.8, radiusY: 2.8,
                    color: InsightsDeckPalette.summaryButter
                )
            case 1:
                PosterCanvas.fillLocalEllipse(&medallion, space: space, x: -5, y: 3, radiusX: 7, radiusY: 7, color: InsightsDeckPalette.macrosMoss, opacity: 0.9)
                PosterCanvas.fillLocalEllipse(&medallion, space: space, x: 5, y: 3, radiusX: 7, radiusY: 7, color: InsightsDeckPalette.summaryButter, opacity: 0.95)
                PosterCanvas.fillLocalEllipse(&medallion, space: space, x: 0, y: -5, radiusX: 7, radiusY: 7, color: InsightsDeckPalette.macrosPeriwinkle, opacity: 0.95)
            case 2:
                var smile = Path()
                smile.move(to: CGPoint(x: space.length(-11), y: space.length(5)))
                smile.addCurve(
                    to: CGPoint(x: space.length(11), y: space.length(5)),
                    control1: CGPoint(x: space.length(-5), y: space.length(-8)),
                    control2: CGPoint(x: space.length(5), y: space.length(-8))
                )
                medallion.stroke(
                    smile,
                    with: .color(InsightsDeckPalette.pine),
                    style: StrokeStyle(lineWidth: space.length(2), lineCap: .round)
                )
                PosterCanvas.fillLocalEllipse(&medallion, space: space, x: 11, y: 5, radiusX: 2.6, radiusY: 2.6, color: InsightsDeckPalette.summaryPetal)
            default:
                PosterCanvas.fillLocalEllipse(&medallion, space: space, x: 0, y: 0, radiusX: 9, radiusY: 9, color: InsightsDeckPalette.nightPine)
                PosterCanvas.fillLocalEllipse(&medallion, space: space, x: 4, y: -3, radiusX: 7.5, radiusY: 7.5, color: InsightsDeckPalette.summaryMedallion)
            }
        }
    }

}
