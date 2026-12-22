import SwiftUI

struct RafeIcon: View {
    enum Kind: Equatable {
        case clinician, activity, goal, reminders, premium, account, widget
        case docLine, bracesLine, warningLeaf, appearance, learned
    }

    let kind: Kind
    let color: Color

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 24
            context.translateBy(x: (size.width - 24 * scale) / 2,
                               y: (size.height - 24 * scale) / 2)
            context.scaleBy(x: scale, y: scale)

            var path = Path()
            var filled = Path()

            switch kind {
            case .clinician:
                path.move(to: CGPoint(x: 7, y: 3))
                path.addLine(to: CGPoint(x: 7, y: 8))
                path.addPath(arc(center: CGPoint(x: 10.5, y: 8), radius: 3.5,
                                 startDegrees: 0, endDegrees: 180))
                path.move(to: CGPoint(x: 14, y: 3))
                path.addLine(to: CGPoint(x: 14, y: 8))
                path.move(to: CGPoint(x: 10.5, y: 11.5))
                path.addLine(to: CGPoint(x: 10.5, y: 15))
                path.addQuadCurve(to: CGPoint(x: 13.5, y: 17), control: CGPoint(x: 10.5, y: 17))
                path.addEllipse(in: CGRect(x: 13.9, y: 14.4, width: 5.2, height: 5.2))
                filled.addEllipse(in: CGRect(x: 15.6, y: 16.1, width: 1.8, height: 1.8))

            case .activity:
                path.addEllipse(in: CGRect(x: 10.8, y: 2.4, width: 4.4, height: 4.4))
                path.move(to: CGPoint(x: 13, y: 7))
                path.addLine(to: CGPoint(x: 12, y: 12))
                path.move(to: CGPoint(x: 12, y: 12))
                path.addLine(to: CGPoint(x: 10, y: 18))
                path.move(to: CGPoint(x: 12, y: 12))
                path.addLine(to: CGPoint(x: 15, y: 15))
                path.addLine(to: CGPoint(x: 14, y: 19))
                path.move(to: CGPoint(x: 12.5, y: 9))
                path.addLine(to: CGPoint(x: 9.5, y: 11))
                path.move(to: CGPoint(x: 12.5, y: 9))
                path.addLine(to: CGPoint(x: 16, y: 10.5))

            case .goal:
                path.addEllipse(in: CGRect(x: 5, y: 5, width: 14, height: 14))
                path.addEllipse(in: CGRect(x: 8.5, y: 8.5, width: 7, height: 7))
                filled.addEllipse(in: CGRect(x: 11, y: 11, width: 2, height: 2))

            case .reminders:
                path.move(to: CGPoint(x: 8.5, y: 14))
                path.addLine(to: CGPoint(x: 8.5, y: 10))
                path.addPath(arc(center: CGPoint(x: 12, y: 10), radius: 3.5,
                                 startDegrees: 180, endDegrees: 360))
                path.move(to: CGPoint(x: 15.5, y: 10))
                path.addLine(to: CGPoint(x: 15.5, y: 14))
                path.addLine(to: CGPoint(x: 17, y: 15.5))
                path.addLine(to: CGPoint(x: 7, y: 15.5))
                path.closeSubpath()
                path.addPath(arc(center: CGPoint(x: 12, y: 17.6), radius: 1.6,
                                 startDegrees: 0, endDegrees: 180))
                path.move(to: CGPoint(x: 12, y: 5))
                path.addLine(to: CGPoint(x: 12, y: 6.2))

            case .learned:
                // A small flower on its stem.
                for index in 0..<5 {
                    let angle: CGFloat = CGFloat(index) * 1.2566 - 1.5708
                    let left: CGFloat = 9.9 + 3.5 * cos(angle)
                    let top: CGFloat = 6.9 + 3.5 * sin(angle)
                    path.addEllipse(in: CGRect(x: left, y: top, width: 4.2, height: 4.2))
                }
                filled.addEllipse(in: CGRect(x: 10.9, y: 7.9, width: 2.2, height: 2.2))
                path.move(to: CGPoint(x: 12, y: 14.6))
                path.addLine(to: CGPoint(x: 12, y: 20))

            case .premium:
                path.move(to: CGPoint(x: 12, y: 4))
                path.addLine(to: CGPoint(x: 13.6, y: 10.4))
                path.addLine(to: CGPoint(x: 20, y: 12))
                path.addLine(to: CGPoint(x: 13.6, y: 13.6))
                path.addLine(to: CGPoint(x: 12, y: 20))
                path.addLine(to: CGPoint(x: 10.4, y: 13.6))
                path.addLine(to: CGPoint(x: 4, y: 12))
                path.addLine(to: CGPoint(x: 10.4, y: 10.4))
                path.closeSubpath()

            case .account:
                path.addEllipse(in: CGRect(x: 8.6, y: 5.2, width: 6.8, height: 6.8))
                path.addPath(arc(center: CGPoint(x: 12, y: 19.5), radius: 6.5,
                                 startDegrees: 200, endDegrees: 340))

            case .widget:
                path.addRoundedRect(in: CGRect(x: 5, y: 4, width: 14, height: 16),
                                    cornerSize: CGSize(width: 3, height: 3))
                path.move(to: CGPoint(x: 9.5, y: 17))
                path.addLine(to: CGPoint(x: 14.5, y: 17))

            case .docLine:
                path.move(to: CGPoint(x: 7, y: 3.5))
                path.addLine(to: CGPoint(x: 14.5, y: 3.5))
                path.addLine(to: CGPoint(x: 18, y: 7))
                path.addLine(to: CGPoint(x: 18, y: 20.5))
                path.addLine(to: CGPoint(x: 6, y: 20.5))
                path.addLine(to: CGPoint(x: 6, y: 4.5))
                path.addQuadCurve(to: CGPoint(x: 7, y: 3.5), control: CGPoint(x: 6, y: 3.5))
                path.move(to: CGPoint(x: 14.5, y: 3.5))
                path.addLine(to: CGPoint(x: 14.5, y: 7))
                path.addLine(to: CGPoint(x: 18, y: 7))
                path.move(to: CGPoint(x: 9, y: 11))
                path.addLine(to: CGPoint(x: 15, y: 11))
                path.move(to: CGPoint(x: 9, y: 14.5))
                path.addLine(to: CGPoint(x: 15, y: 14.5))
                path.move(to: CGPoint(x: 9, y: 18))
                path.addLine(to: CGPoint(x: 13, y: 18))

            case .bracesLine:
                path.move(to: CGPoint(x: 9, y: 5))
                path.addCurve(to: CGPoint(x: 6, y: 8), control1: CGPoint(x: 9, y: 5), control2: CGPoint(x: 6, y: 5))
                path.addLine(to: CGPoint(x: 6, y: 10))
                path.addCurve(to: CGPoint(x: 4, y: 12), control1: CGPoint(x: 6, y: 11), control2: CGPoint(x: 4, y: 11))
                path.addCurve(to: CGPoint(x: 6, y: 14), control1: CGPoint(x: 4, y: 13), control2: CGPoint(x: 6, y: 13))
                path.addLine(to: CGPoint(x: 6, y: 16))
                path.addCurve(to: CGPoint(x: 9, y: 19), control1: CGPoint(x: 6, y: 19), control2: CGPoint(x: 9, y: 19))
                path.move(to: CGPoint(x: 15, y: 5))
                path.addCurve(to: CGPoint(x: 18, y: 8), control1: CGPoint(x: 15, y: 5), control2: CGPoint(x: 18, y: 5))
                path.addLine(to: CGPoint(x: 18, y: 10))
                path.addCurve(to: CGPoint(x: 20, y: 12), control1: CGPoint(x: 18, y: 11), control2: CGPoint(x: 20, y: 11))
                path.addCurve(to: CGPoint(x: 18, y: 14), control1: CGPoint(x: 20, y: 13), control2: CGPoint(x: 18, y: 13))
                path.addLine(to: CGPoint(x: 18, y: 16))
                path.addCurve(to: CGPoint(x: 15, y: 19), control1: CGPoint(x: 18, y: 19), control2: CGPoint(x: 15, y: 19))
                path.move(to: CGPoint(x: 13.5, y: 8))
                path.addLine(to: CGPoint(x: 10.5, y: 16))

            case .appearance:
                path.addEllipse(in: CGRect(x: 4, y: 4, width: 16, height: 16))
                filled.addEllipse(in: CGRect(x: 7, y: 8, width: 2.2, height: 2.2))
                filled.addEllipse(in: CGRect(x: 11, y: 6.5, width: 2.2, height: 2.2))
                filled.addEllipse(in: CGRect(x: 15, y: 8, width: 2.2, height: 2.2))
                filled.addEllipse(in: CGRect(x: 8, y: 13, width: 2.2, height: 2.2))
                filled.addEllipse(in: CGRect(x: 14, y: 13, width: 2.2, height: 2.2))

            case .warningLeaf:
                path.move(to: CGPoint(x: 5, y: 18.5))
                path.addQuadCurve(to: CGPoint(x: 18.5, y: 5), control: CGPoint(x: 18.5, y: 5))
                path.addQuadCurve(to: CGPoint(x: 5, y: 18.5), control: CGPoint(x: 5, y: 18.5))
                path.move(to: CGPoint(x: 7.5, y: 16))
                path.addQuadCurve(to: CGPoint(x: 16, y: 7.5), control: CGPoint(x: 12, y: 8))
                path.move(to: CGPoint(x: 12, y: 10))
                path.addLine(to: CGPoint(x: 12, y: 13.5))
                filled.addEllipse(in: CGRect(x: 11.2, y: 15, width: 1.6, height: 1.6))
            }

            let style = StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
            context.stroke(path, with: .color(color), style: style)
            context.fill(filled, with: .color(color))
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }

    private func arc(center: CGPoint, radius: CGFloat,
                     startDegrees: CGFloat, endDegrees: CGFloat) -> Path {
        var path = Path()
        let segmentCount = max(1, Int(ceil((endDegrees - startDegrees) / 90)))
        let step = (endDegrees - startDegrees) / CGFloat(segmentCount)
        let radians = CGFloat.pi / 180
        let initialAngle = startDegrees * radians
        path.move(to: CGPoint(x: center.x + radius * cos(initialAngle),
                              y: center.y + radius * sin(initialAngle)))

        for segment in 0..<segmentCount {
            let start = (startDegrees + CGFloat(segment) * step) * radians
            let end = (startDegrees + CGFloat(segment + 1) * step) * radians
            let delta = end - start
            let controlScale = 4 / 3 * tan(delta / 4)
            let startPoint = CGPoint(x: center.x + radius * cos(start),
                                     y: center.y + radius * sin(start))
            let endPoint = CGPoint(x: center.x + radius * cos(end),
                                   y: center.y + radius * sin(end))
            let startTangent = CGPoint(x: -radius * sin(start), y: radius * cos(start))
            let endTangent = CGPoint(x: -radius * sin(end), y: radius * cos(end))
            let control1 = CGPoint(x: startPoint.x + controlScale * startTangent.x,
                                   y: startPoint.y + controlScale * startTangent.y)
            let control2 = CGPoint(x: endPoint.x - controlScale * endTangent.x,
                                   y: endPoint.y - controlScale * endTangent.y)
            path.addCurve(to: endPoint, control1: control1, control2: control2)
        }
        return path
    }
}
