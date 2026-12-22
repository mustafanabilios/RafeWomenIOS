//
//  GardenCardArt.swift
//  RafeWomen
//
//  The approved night-garden SVG: layered moon and hills, the exact GFD
//  flower table, newest-first real bloom colours, and one shared motion clock.
//

import SwiftUI

struct GardenCardArt: View {
    let isActive: Bool
    let backOffset: CGFloat
    let frontOffset: CGFloat
    var tendedDays: Int = 7
    var colours: [Color] = []
    /// Who is in the garden today, resting on a flower or on the hill.
    var visitor: GardenVisitor?

    @Environment(\.rafeWinter) private var isWinter

    /// Winter: snow in the night sky over the hills, falling into place for
    /// a few seconds when the card comes forward, then still.
    private static let winterFlakes = SnowField.flakes(
        count: 70,
        seed: 7,
        yRange: 0.03...0.97,
        radii: [0.9, 1.2, 1.5, 1.5, 1.9, 2.3, 2.8]
    )

    private var flowerCount: Int { PosterArtData.gardenFlowerCount(tendedDays: tendedDays) }

    var body: some View {
        GeometryReader { proxy in
            let space = PosterSpace(canvasSize: proxy.size)
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    gradient: InsightsDeckPalette.posterGradient(for: .garden),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .drawingGroup()

                PosterLayer(space: space, parallax: backOffset) {
                    rearArtwork(space: space)
                }
                .drawingGroup()

                PosterLayer(space: space, parallax: frontOffset) {
                    PosterSVGPath(space: space, kind: .gardenFrontHill)
                        .fill(InsightsDeckPalette.gardenFrontHill)
                }
                .drawingGroup()

                if isWinter {
                    SnowfallLayer(flakes: Self.winterFlakes, play: isActive, fallDistance: 0.14)
                        .frame(width: proxy.size.width, height: proxy.size.height * 0.64)
                }

                AmbientClock(isActive: isActive) { time in
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            for star in PosterArtData.gardenStars {
                                let opacity = PosterMotion.twinkleOpacity(time: time, delay: star.delay)
                                PosterCanvas.fillCircle(
                                    &context,
                                    space: space,
                                    x: star.x,
                                    y: star.y,
                                    radius: star.radius,
                                    color: InsightsDeckPalette.gardenStar,
                                    opacity: opacity
                                )
                            }
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .offset(x: space.layerOffset(backOffset))

                        Canvas { context, _ in
                            drawFlowersAndFireflies(context: &context, space: space, time: time)
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .offset(x: space.layerOffset(frontOffset))
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if let visitor {
                    visitorArt(visitor, space: space)
                        .frame(width: space.layerSize.width, height: space.layerSize.height, alignment: .topLeading)
                        .offset(x: space.layerOffset(frontOffset))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }

    private func visitorArt(_ visitor: GardenVisitor, space: PosterSpace) -> some View {
        let box: CGFloat = visitor == .bee ? 28 : 34
        // Its feet, in the poster's own units: the crest of the front hill
        // for the snail, the top of a flower for the others.
        let feet: (x: CGFloat, y: CGFloat)
        if visitor == .snail {
            feet = (150, 464)
        } else {
            let flower = PosterArtData.gardenFlowers[1]
            feet = (flower.x + 2, flower.y - 9 * PosterArtData.gardenScale(flower.scale) - (visitor == .bee ? 9 : 0))
        }
        let centre = space.point(x: feet.x, y: feet.y - box * 0.36)
        return GardenVisitorArt(visitor: visitor, onNight: true)
            .frame(width: space.length(box), height: space.length(box))
            .position(centre)
    }

    private func rearArtwork(space: PosterSpace) -> some View {
        ZStack(alignment: .topLeading) {
            PosterCircle(space: space, x: 236, y: 104, radius: 84, fill: InsightsDeckPalette.gardenMoon, fillOpacity: 0.07)
            PosterCircle(space: space, x: 236, y: 104, radius: 56, fill: InsightsDeckPalette.gardenMoon, fillOpacity: 0.14)
            PosterCircle(space: space, x: 236, y: 104, radius: 32, fill: InsightsDeckPalette.gardenMoon)
            PosterSVGPath(space: space, kind: .gardenRearHillOne)
                .fill(InsightsDeckPalette.gardenHillNear)
            PosterSVGPath(space: space, kind: .gardenRearHillTwo)
                .fill(InsightsDeckPalette.gardenHillFar)
        }
    }

    private func drawFlowersAndFireflies(context: inout GraphicsContext, space: PosterSpace, time: TimeInterval) {
        for flower in PosterArtData.gardenFlowers.prefix(flowerCount) {
            let center = space.point(x: flower.x, y: flower.y)
            var flowerContext = context
            flowerContext.translateBy(x: center.x, y: center.y)
            flowerContext.rotate(by: .degrees(PosterMotion.swayDegrees(time: time, delay: flower.swayDelay)))
            let flowerScale = PosterArtData.gardenScale(flower.scale)
            flowerContext.scaleBy(x: flowerScale, y: flowerScale)

            var stem = Path()
            stem.move(to: CGPoint(x: 0, y: space.length(4)))
            stem.addQuadCurve(
                to: CGPoint(x: 0, y: space.length(84)),
                control: CGPoint(x: space.length(3), y: space.length(36))
            )
            flowerContext.stroke(
                stem,
                with: .color(InsightsDeckPalette.gardenStem),
                style: StrokeStyle(lineWidth: space.length(1.5))
            )

            let petalColour = PosterArtData.gardenColour(for: flower.index, newestFirst: colours) ?? flower.defaultColour.color
            for petal in PosterArtData.gardenPetals {
                PosterCanvas.fillLocalEllipse(
                    &flowerContext,
                    space: space,
                    x: petal.x,
                    y: petal.y,
                    radiusX: 3.7,
                    radiusY: 5.4,
                    rotation: petal.rotation,
                    color: petalColour
                )
                PosterCanvas.strokeLocalEllipse(
                    &flowerContext,
                    space: space,
                    x: petal.x,
                    y: petal.y,
                    radiusX: 3.7,
                    radiusY: 5.4,
                    rotation: petal.rotation,
                    color: InsightsDeckPalette.gardenNightInk,
                    opacity: 0.3,
                    lineWidth: 0.4
                )
            }
            let centreColour = flower.defaultColour == .butter
                ? InsightsDeckPalette.gardenPetal
                : InsightsDeckPalette.summaryButter
            PosterCanvas.fillLocalEllipse(
                &flowerContext,
                space: space,
                x: 0,
                y: 0,
                radiusX: 2.6,
                radiusY: 2.6,
                color: centreColour
            )

            if isWinter {
                // A small cap of snow resting on the top petal.
                SnowPaint.cap(
                    &flowerContext,
                    centerX: 0,
                    top: space.length(-11.4),
                    width: space.length(9),
                    shade: nil
                )
            }
        }

        for fly in PosterArtData.gardenFireflies {
            PosterCanvas.fillCircle(
                &context,
                space: space,
                x: fly.x,
                y: fly.y,
                radius: fly.radius,
                color: InsightsDeckPalette.gardenMoon,
                opacity: PosterMotion.twinkleOpacity(time: time, delay: fly.delay)
            )
        }
    }

}
