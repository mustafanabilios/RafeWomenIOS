import SwiftUI

struct MealSlotGlyph: View {
    enum Kind: String, CaseIterable { case breakfast, lunch, dinner, snack }
    let kind: Kind
    var color: Color
    var weight: CGFloat

    init(kind: Kind, color: Color, weight: CGFloat = 1.7) {
        self.kind = kind; self.color = color; self.weight = weight
    }
    /// Adapts to MealType, MealSlot or any String-raw enum without naming it.
    init<M>(slot: M, color: Color, weight: CGFloat = 1.7)
    where M: RawRepresentable, M.RawValue == String {
        self.kind = Kind(rawValue: slot.rawValue.lowercased()) ?? .snack
        self.color = color; self.weight = weight
    }

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: c.x + (x - 12) * s, y: c.y + (y - 12) * s)
            }
            var p = Path()
            switch kind {
            case .breakfast:
                p.move(to: pt(4, 18));  p.addLine(to: pt(20, 18))
                p.move(to: pt(6, 18))
                p.addArc(center: pt(12, 18), radius: 6 * s,
                         startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.move(to: pt(12, 9));  p.addLine(to: pt(12, 6.8))
                p.move(to: pt(7, 13));  p.addLine(to: pt(5.4, 11.4))
                p.move(to: pt(17, 13)); p.addLine(to: pt(18.6, 11.4))
            case .lunch:
                p.addEllipse(in: CGRect(x: pt(7.8, 7.8).x, y: pt(7.8, 7.8).y,
                                        width: 8.4 * s, height: 8.4 * s))
                for i in 0..<8 {
                    let a = Double(i) * .pi / 4
                    p.move(to: CGPoint(x: c.x + cos(a) * 6.6 * s, y: c.y + sin(a) * 6.6 * s))
                    p.addLine(to: CGPoint(x: c.x + cos(a) * 8.8 * s, y: c.y + sin(a) * 8.8 * s))
                }
            case .dinner:
                p.move(to: pt(15, 4.6))
                p.addCurve(to: pt(15, 19.4), control1: pt(6, 7), control2: pt(6, 17))
                p.addCurve(to: pt(15, 4.6),  control1: pt(10.5, 16.5), control2: pt(10.5, 7.5))
                p.move(to: pt(18, 5.6)); p.addLine(to: pt(18, 8.4))
                p.move(to: pt(16.6, 7)); p.addLine(to: pt(19.4, 7))
            case .snack:
                p.move(to: pt(12, 8.8))
                p.addCurve(to: pt(6.2, 12.6),  control1: pt(9.2, 6.6),  control2: pt(6.2, 8.8))
                p.addCurve(to: pt(10.4, 19.4), control1: pt(6.2, 16.2), control2: pt(8.2, 19.4))
                p.addQuadCurve(to: pt(12, 18.6), control: pt(11.2, 19.0))
                p.addQuadCurve(to: pt(13.6, 19.4), control: pt(12.8, 19.0))
                p.addCurve(to: pt(17.8, 12.6), control1: pt(15.8, 19.4), control2: pt(17.8, 16.2))
                p.addCurve(to: pt(12, 8.8),    control1: pt(17.8, 8.8),  control2: pt(14.8, 6.6))
                p.move(to: pt(12, 8.8))
                p.addCurve(to: pt(13.2, 5.6), control1: pt(12, 7.4), control2: pt(12.4, 6.4))
                p.move(to: pt(13.4, 6.8))
                p.addCurve(to: pt(17.2, 5.6), control1: pt(14.6, 5.2), control2: pt(16.2, 5.0))
                p.addCurve(to: pt(13.4, 6.8), control1: pt(16.6, 6.8), control2: pt(15.0, 7.2))
            }
            ctx.stroke(p, with: .color(color),
                       style: StrokeStyle(lineWidth: weight * s, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}



#Preview("Meal glyphs · light") {
    HStack(spacing: 22) {
        ForEach(MealSlotGlyph.Kind.allCases, id: \.self) { k in
            MealSlotGlyph(kind: k, color: .black).frame(width: 26, height: 26)
        }
    }
    .padding(24)
    .background(Color.rafeLinen)
}

#Preview("Meal glyphs · dark") {
    HStack(spacing: 22) {
        ForEach(MealSlotGlyph.Kind.allCases, id: \.self) { k in
            MealSlotGlyph(kind: k, color: .white).frame(width: 26, height: 26)
        }
    }
    .padding(24)
    .background(Color.rafeInk)
    .preferredColorScheme(.dark)
}
