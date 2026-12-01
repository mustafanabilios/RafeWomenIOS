//
//  RhythmCardArt.swift
//  RafeWomen
//
//  The approved night-rhythm SVG. Existing stage-derived style data drives
//  the orbit; twinkles, centre breathing and orbit rotation share one clock.
//

import SwiftUI

struct RhythmCardArt: View {
    let isActive: Bool
    let backOffset: CGFloat
    let frontOffset: CGFloat
    let style: RhythmCardArtStyle
    private let orbitDots: [PosterOrbitDot]

    init(isActive: Bool, backOffset: CGFloat, frontOffset: CGFloat, style: RhythmCardArtStyle) {
        self.isActive = isActive
        self.backOffset = backOffset
        self.frontOffset = frontOffset
        self.style = style
        // This marks today's position on the designed rotating ring, not cycle-day data.
        let weekday = PosterArtData.weekdayMarker(now: .now, calendar: .current)
        orbitDots = PosterArtData.rhythmDots(style: style, weekdayMarker: weekday)
    }

    var body: some View {
        GeometryReader { proxy in
            let space = PosterSpace(canvasSize: proxy.size)
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    gradient: InsightsDeckPalette.posterGradient(for: .rhythm),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .drawingGroup()

                PosterLayer(space: space, parallax: backOffset) {
                    backArtwork(space: space)
                }
                .drawingGroup()

                PosterLayer(space: space, parallax: frontOffset) {
                    moon(space: space)
                }
                .drawingGroup()

                AmbientClock(isActive: isActive) { time in
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            for star in PosterArtData.rhythmStars {
                                PosterCanvas.fillCircle(
                                    &context,
                                    space: space,
                                    x: star.x,
                                    y: star.y,
                                    radius: star.radius,
                                    color: InsightsDeckPalette.cream,
                                    opacity: PosterMotion.twinkleOpacity(
                                        time: time,
                                        delay: star.delay,
                                        duration: star.duration
                                    )
                                )
                            }
                            PosterCanvas.fillCircle(
                                &context,
                                space: space,
                                x: 150,
                                y: 250,
                                radius: 14 * PosterMotion.breatheScale(time: time),
                                color: InsightsDeckPalette.rhythmAqua
                            )
                        }
                        .frame(width: space.layerSize.width, height: space.layerSize.height)
                        .offset(x: space.layerOffset(backOffset))

                        Canvas { context, _ in
                            drawOrbit(context: &context, space: space, time: time)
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

    private func backArtwork(space: PosterSpace) -> some View {
        ZStack(alignment: .topLeading) {
            PosterCircle(space: space, x: 150, y: 250, radius: 62, fill: nil, stroke: InsightsDeckPalette.rhythmAqua, strokeOpacity: 0.26)
            PosterCircle(space: space, x: 150, y: 250, radius: 100, fill: nil, stroke: InsightsDeckPalette.rhythmAqua, strokeOpacity: 0.20)
            Circle()
                .stroke(
                    InsightsDeckPalette.rhythmAqua.opacity(0.14),
                    style: StrokeStyle(lineWidth: space.length(1), dash: [space.length(2), space.length(7)])
                )
                .frame(width: space.length(276), height: space.length(276))
                .position(space.point(x: 150, y: 250))
            PosterCircle(space: space, x: 150, y: 250, radius: 34, fill: InsightsDeckPalette.rhythmAqua, fillOpacity: 0.12)
        }
    }

    private func moon(space: PosterSpace) -> some View {
        ZStack(alignment: .topLeading) {
            PosterCircle(space: space, x: 62, y: 86, radius: 26, fill: InsightsDeckPalette.summaryButter)
            PosterCircle(space: space, x: 73, y: 78, radius: 22, fill: InsightsDeckPalette.rhythmDeep)
        }
    }

    private func drawOrbit(context: inout GraphicsContext, space: PosterSpace, time: TimeInterval) {
        let spin = PosterMotion.spinDegrees(time: time, duration: 150)
        for dot in orbitDots {
            let position = PosterSpace.rotatedPoint(x: dot.x, y: dot.y, around: CGPoint(x: 150, y: 250), degrees: spin)
            switch dot.kind {
            case .today:
                PosterCanvas.fillCircle(&context, space: space, x: position.x, y: position.y, radius: 16, color: InsightsDeckPalette.summaryButter, opacity: 0.22)
                PosterCanvas.fillCircle(&context, space: space, x: position.x, y: position.y, radius: 7.5, color: InsightsDeckPalette.summaryButter)
            case .past:
                PosterCanvas.fillCircle(&context, space: space, x: position.x, y: position.y, radius: dot.radius, color: dot.colour.color)
            case .future:
                PosterCanvas.strokeCircle(&context, space: space, x: position.x, y: position.y, radius: dot.radius, color: dot.colour.color, lineWidth: 1.2)
            case .completed:
                PosterCanvas.fillCircle(&context, space: space, x: position.x, y: position.y, radius: 4.6, color: InsightsDeckPalette.rhythmAqua, opacity: 0.5)
            case .pending:
                PosterCanvas.strokeCircle(&context, space: space, x: position.x, y: position.y, radius: dot.radius, color: InsightsDeckPalette.rhythmAqua, opacity: 0.34, lineWidth: 1.2)
            }
        }
    }

}
