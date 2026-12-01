//
//  PosterSpace.swift
//  RafeWomen
//
//  SVG viewBox mapping and shared drawing helpers for the Insights posters.
//  Coordinates and path geometry are transcribed from
//  docs/InsightsDeck/Design/InsightsDeck.dc.html.
//

import SwiftUI

struct PosterSpace: Equatable {
    static let cardWidth: CGFloat = 390
    static let cardHeight: CGFloat = 728
    static let layerWidth: CGFloat = 470
    static let layerHeight: CGFloat = 728
    static let viewBoxMinX: CGFloat = -40
    static let viewBoxWidth: CGFloat = 380
    static let viewBoxHeight: CGFloat = 560
    static let svgScale: CGFloat = max(layerWidth / viewBoxWidth, layerHeight / viewBoxHeight)
    static let svgInsetX: CGFloat = (layerWidth - viewBoxWidth * svgScale) / 2

    private let layoutScale: CGFloat

    init(canvasSize: CGSize = CGSize(width: cardWidth, height: cardHeight)) {
        let widthScale = Self.safeRatio(canvasSize.width, denominator: Self.cardWidth)
        let heightScale = Self.safeRatio(canvasSize.height, denominator: Self.cardHeight)
        let fitted = min(widthScale, heightScale)
        layoutScale = Self.clamp(fitted.isFinite ? fitted : 0, lower: 0, upper: 4)
    }

    var unitScale: CGFloat { Self.svgScale * layoutScale }

    var layerSize: CGSize {
        CGSize(width: Self.layerWidth * layoutScale, height: Self.layerHeight * layoutScale)
    }

    var leftBleed: CGFloat { -40 * layoutScale }

    func layerOffset(_ parallax: CGFloat) -> CGFloat {
        let safeParallax = Self.clamp(parallax.isFinite ? parallax : 0, lower: -200, upper: 200)
        return leftBleed + safeParallax
    }

    func point(x: CGFloat, y: CGFloat) -> CGPoint {
        let safeX = Self.clamp(x.isFinite ? x : 0, lower: -10_000, upper: 10_000)
        let safeY = Self.clamp(y.isFinite ? y : 0, lower: -10_000, upper: 10_000)
        let layerX = (safeX - Self.viewBoxMinX) * Self.svgScale + Self.svgInsetX
        let layerY = safeY * Self.svgScale
        return CGPoint(x: layerX * layoutScale, y: layerY * layoutScale)
    }

    func length(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return 0 }
        return Self.clamp(value, lower: -10_000, upper: 10_000) * unitScale
    }

    static func rotatedPoint(x: CGFloat, y: CGFloat, around center: CGPoint, degrees: Double) -> CGPoint {
        guard x.isFinite, y.isFinite, center.x.isFinite, center.y.isFinite, degrees.isFinite else { return center }
        let radians = degrees * .pi / 180
        let dx = x - center.x
        let dy = y - center.y
        let rotatedX = center.x + dx * CGFloat(cos(radians)) - dy * CGFloat(sin(radians))
        let rotatedY = center.y + dx * CGFloat(sin(radians)) + dy * CGFloat(cos(radians))
        return CGPoint(
            x: rotatedX.isFinite ? Self.clamp(rotatedX, lower: -10_000, upper: 10_000) : center.x,
            y: rotatedY.isFinite ? Self.clamp(rotatedY, lower: -10_000, upper: 10_000) : center.y
        )
    }

    private static func safeRatio(_ numerator: CGFloat, denominator: CGFloat) -> CGFloat {
        guard numerator.isFinite, numerator > 0, denominator.isFinite, denominator > 0 else { return 0 }
        let result = numerator / denominator
        return result.isFinite ? result : 0
    }

    private static func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        guard value.isFinite else { return lower }
        return min(max(value, lower), upper)
    }
}

struct PosterLayer<Content: View>: View {
    let space: PosterSpace
    let parallax: CGFloat
    let content: Content

    init(space: PosterSpace, parallax: CGFloat, @ViewBuilder content: () -> Content) {
        self.space = space
        self.parallax = parallax
        self.content = content()
    }

    var body: some View {
        content
            .frame(width: space.layerSize.width, height: space.layerSize.height, alignment: .topLeading)
            .offset(x: space.layerOffset(parallax))
    }
}

struct PosterCircle: View {
    let space: PosterSpace
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let fill: Color?
    var fillOpacity: Double = 1
    var stroke: Color? = nil
    var strokeOpacity: Double = 1
    var lineWidth: CGFloat = 1

    var body: some View {
        Circle()
            .fill(fill.map { $0.opacity(Self.unit(fillOpacity)) } ?? .clear)
            .overlay {
                if let stroke {
                    Circle().stroke(stroke.opacity(Self.unit(strokeOpacity)), lineWidth: space.length(lineWidth))
                }
            }
            .frame(width: space.length(radius * 2), height: space.length(radius * 2))
            .position(space.point(x: x, y: y))
    }

    private static func unit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

struct PosterEllipse: View {
    let space: PosterSpace
    let x: CGFloat
    let y: CGFloat
    let radiusX: CGFloat
    let radiusY: CGFloat
    let rotation: Double
    let color: Color
    var opacity: Double = 1
    var stroke: Color? = nil
    var strokeOpacity: Double = 1
    var lineWidth: CGFloat = 1

    var body: some View {
        Ellipse()
            .fill(color.opacity(Self.unit(opacity)))
            .overlay {
                if let stroke {
                    Ellipse().stroke(stroke.opacity(Self.unit(strokeOpacity)), lineWidth: space.length(lineWidth))
                }
            }
            .frame(width: space.length(radiusX * 2), height: space.length(radiusY * 2))
            .rotationEffect(.degrees(rotation.isFinite ? rotation : 0))
            .position(space.point(x: x, y: y))
    }

    private static func unit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

enum PosterPathKind {
    case summaryHill
    case gardenRearHillOne
    case gardenRearHillTwo
    case gardenFrontHill
    case weightRearHillOne
    case weightRearHillTwo
    case weightTrail
}

struct PosterSVGPath: Shape {
    let space: PosterSpace
    let kind: PosterPathKind

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { space.point(x: x, y: y) }
        var path = Path()

        switch kind {
        case .summaryHill:
            path.move(to: point(-40, 470))
            path.addCurve(to: point(150, 462), control1: point(30, 436), control2: point(92, 446))
            path.addCurve(to: point(340, 440), control1: point(208, 478), control2: point(270, 474))
            path.addLine(to: point(340, 560))
            path.addLine(to: point(-40, 560))
        case .gardenRearHillOne:
            path.move(to: point(-40, 360))
            path.addCurve(to: point(150, 352), control1: point(20, 320), control2: point(90, 330))
            path.addCurve(to: point(340, 320), control1: point(210, 374), control2: point(280, 360))
            path.addLine(to: point(340, 560))
            path.addLine(to: point(-40, 560))
        case .gardenRearHillTwo:
            path.move(to: point(-40, 410))
            path.addCurve(to: point(170, 410), control1: point(40, 380), control2: point(110, 392))
            path.addCurve(to: point(340, 392), control1: point(230, 428), control2: point(290, 420))
            path.addLine(to: point(340, 560))
            path.addLine(to: point(-40, 560))
        case .gardenFrontHill:
            path.move(to: point(-40, 466))
            path.addCurve(to: point(160, 466), control1: point(30, 440), control2: point(100, 448))
            path.addCurve(to: point(340, 448), control1: point(220, 484), control2: point(280, 476))
            path.addLine(to: point(340, 560))
            path.addLine(to: point(-40, 560))
        case .weightRearHillOne:
            path.move(to: point(-40, 400))
            path.addCurve(to: point(170, 396), control1: point(30, 360), control2: point(110, 372))
            path.addCurve(to: point(340, 372), control1: point(230, 420), control2: point(290, 402))
            path.addLine(to: point(340, 560))
            path.addLine(to: point(-40, 560))
        case .weightRearHillTwo:
            path.move(to: point(-40, 452))
            path.addCurve(to: point(190, 452), control1: point(50, 420), control2: point(130, 430))
            path.addCurve(to: point(340, 430), control1: point(250, 474), control2: point(290, 458))
            path.addLine(to: point(340, 560))
            path.addLine(to: point(-40, 560))
        case .weightTrail:
            path.move(to: point(70, 575))
            path.addCurve(to: point(200, 430), control1: point(70, 500), control2: point(230, 500))
            path.addCurve(to: point(150, 300), control1: point(170, 360), control2: point(90, 360))
            path.addCurve(to: point(196, 152), control1: point(210, 240), control2: point(220, 240))
        }
        path.closeSubpathIfNeeded(for: kind)
        return path
    }
}

private extension Path {
    mutating func closeSubpathIfNeeded(for kind: PosterPathKind) {
        switch kind {
        case .weightTrail: break
        default: closeSubpath()
        }
    }
}

enum PosterCanvas {
    static func fillCircle(
        _ context: inout GraphicsContext,
        space: PosterSpace,
        x: CGFloat,
        y: CGFloat,
        radius: CGFloat,
        color: Color,
        opacity: Double = 1
    ) {
        guard radius.isFinite, radius > 0 else { return }
        let center = space.point(x: x, y: y)
        let diameter = space.length(radius * 2)
        let rect = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
        context.fill(Path(ellipseIn: rect), with: .color(color.opacity(unit(opacity))))
    }

    static func strokeCircle(
        _ context: inout GraphicsContext,
        space: PosterSpace,
        x: CGFloat,
        y: CGFloat,
        radius: CGFloat,
        color: Color,
        opacity: Double = 1,
        lineWidth: CGFloat = 1,
        dash: [CGFloat] = []
    ) {
        guard radius.isFinite, radius > 0 else { return }
        let center = space.point(x: x, y: y)
        let diameter = space.length(radius * 2)
        let rect = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
        let safeDash = dash.map { space.length($0) }.filter { $0.isFinite && $0 > 0 }
        let style = StrokeStyle(lineWidth: max(space.length(lineWidth), 0.1), dash: safeDash)
        context.stroke(Path(ellipseIn: rect), with: .color(color.opacity(unit(opacity))), style: style)
    }

    static func fillEllipse(
        _ context: inout GraphicsContext,
        space: PosterSpace,
        x: CGFloat,
        y: CGFloat,
        radiusX: CGFloat,
        radiusY: CGFloat,
        rotation: Double = 0,
        color: Color,
        opacity: Double = 1
    ) {
        guard radiusX.isFinite, radiusY.isFinite, radiusX > 0, radiusY > 0 else { return }
        let center = space.point(x: x, y: y)
        var transformed = context
        transformed.translateBy(x: center.x, y: center.y)
        if rotation.isFinite { transformed.rotate(by: .degrees(rotation)) }
        let width = space.length(radiusX * 2)
        let height = space.length(radiusY * 2)
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        transformed.fill(Path(ellipseIn: rect), with: .color(color.opacity(unit(opacity))))
    }

    static func fillLocalEllipse(
        _ context: inout GraphicsContext,
        space: PosterSpace,
        x: CGFloat,
        y: CGFloat,
        radiusX: CGFloat,
        radiusY: CGFloat,
        rotation: Double = 0,
        color: Color,
        opacity: Double = 1
    ) {
        guard x.isFinite, y.isFinite, radiusX.isFinite, radiusY.isFinite,
              radiusX > 0, radiusY > 0 else { return }
        var transformed = context
        transformed.translateBy(x: space.length(x), y: space.length(y))
        if rotation.isFinite { transformed.rotate(by: .degrees(rotation)) }
        let width = space.length(radiusX * 2)
        let height = space.length(radiusY * 2)
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        transformed.fill(Path(ellipseIn: rect), with: .color(color.opacity(unit(opacity))))
    }

    static func strokeLocalEllipse(
        _ context: inout GraphicsContext,
        space: PosterSpace,
        x: CGFloat,
        y: CGFloat,
        radiusX: CGFloat,
        radiusY: CGFloat,
        rotation: Double = 0,
        color: Color,
        opacity: Double = 1,
        lineWidth: CGFloat = 1
    ) {
        guard x.isFinite, y.isFinite, radiusX.isFinite, radiusY.isFinite,
              radiusX > 0, radiusY > 0 else { return }
        var transformed = context
        transformed.translateBy(x: space.length(x), y: space.length(y))
        if rotation.isFinite { transformed.rotate(by: .degrees(rotation)) }
        let width = space.length(radiusX * 2)
        let height = space.length(radiusY * 2)
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        transformed.stroke(Path(ellipseIn: rect), with: .color(color.opacity(unit(opacity))), lineWidth: max(space.length(lineWidth), 0.1))
    }

    static func unit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}
