import SwiftUI

struct TalkFoodGlyph: View {
    enum Kind {
        case bowl, bread, round, long, dish

        var tint: Color {
            switch self {
            case .bowl: Theme.butter.opacity(0.45)
            case .bread: Theme.accentWarm.opacity(0.22)
            case .round: Theme.petal.opacity(0.30)
            case .long: Theme.aquaMist.opacity(0.30)
            case .dish: Theme.surface
            }
        }
    }

    let kind: Kind

    init(name: String) {
        kind = Self.kind(for: name)
    }

    init(kind: Kind) {
        self.kind = kind
    }

    static func kind(for name: String) -> Kind {
        let key = RootNorm.key(name)
        let bowl = ["فول", "حمص", "شوربة", "عدس", "رز", "أرز", "شوفان", "لبن", "زبادي", "soup", "rice", "beans", "hummus", "oats", "yogurt"]
        let bread = ["خبز", "رغيف", "كعك", "توست", "منقوشة", "سندويش", "bread", "pita", "toast", "sandwich"]
        let round = ["بندورة", "طماطم", "تفاح", "برتقال", "خوخ", "رمان", "tomato", "apple", "orange", "peach"]
        let long = ["خيار", "جزر", "موز", "كوسا", "cucumber", "carrot", "banana", "zucchini"]

        if bowl.contains(where: key.contains) { return .bowl }
        if bread.contains(where: key.contains) { return .bread }
        if round.contains(where: key.contains) { return .round }
        if long.contains(where: key.contains) { return .long }
        return .dish
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(kind.tint)
            TalkFoodGlyphShape(kind: kind)
                .stroke(Theme.textPrimary.opacity(0.85), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                .frame(width: 24, height: 24)
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

private struct TalkFoodGlyphShape: Shape {
    let kind: TalkFoodGlyph.Kind

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch kind {
        case .bowl:
            path.move(to: CGPoint(x: 3.5, y: 11))
            path.addLine(to: CGPoint(x: 20.5, y: 11))
            path.addCurve(to: CGPoint(x: 3.5, y: 11), control1: CGPoint(x: 19.7, y: 17.1), control2: CGPoint(x: 16.9, y: 19.5))
            path.move(to: CGPoint(x: 8, y: 20.5))
            path.addLine(to: CGPoint(x: 16, y: 20.5))
            path.move(to: CGPoint(x: 9, y: 7.5))
            path.addCurve(to: CGPoint(x: 10, y: 4.8), control1: CGPoint(x: 9, y: 6.3), control2: CGPoint(x: 10, y: 6.1))
            path.move(to: CGPoint(x: 13, y: 7.5))
            path.addCurve(to: CGPoint(x: 14, y: 4.8), control1: CGPoint(x: 13, y: 6.3), control2: CGPoint(x: 14, y: 6.1))
        case .bread:
            path.move(to: CGPoint(x: 4, y: 11.5))
            path.addCurve(to: CGPoint(x: 12, y: 5.5), control1: CGPoint(x: 4, y: 7.9), control2: CGPoint(x: 7.6, y: 5.5))
            path.addCurve(to: CGPoint(x: 20, y: 11.5), control1: CGPoint(x: 16.4, y: 5.5), control2: CGPoint(x: 20, y: 7.9))
            path.addCurve(to: CGPoint(x: 18.5, y: 13.3), control1: CGPoint(x: 20, y: 12.9), control2: CGPoint(x: 19.4, y: 13.1))
            path.addLine(to: CGPoint(x: 18.5, y: 18))
            path.addQuadCurve(to: CGPoint(x: 17, y: 19.5), control: CGPoint(x: 18.5, y: 19.5))
            path.addLine(to: CGPoint(x: 7, y: 19.5))
            path.addQuadCurve(to: CGPoint(x: 5.5, y: 18), control: CGPoint(x: 5.5, y: 19.5))
            path.addLine(to: CGPoint(x: 5.5, y: 13.3))
            path.addCurve(to: CGPoint(x: 4, y: 11.5), control1: CGPoint(x: 4.6, y: 13.1), control2: CGPoint(x: 4, y: 12.5))
            path.move(to: CGPoint(x: 9.5, y: 10))
            path.addLine(to: CGPoint(x: 10.5, y: 11.5))
            path.move(to: CGPoint(x: 13.5, y: 10))
            path.addLine(to: CGPoint(x: 14.5, y: 11.5))
        case .round:
            path.addEllipse(in: CGRect(x: 5, y: 6.5, width: 14, height: 14))
            path.move(to: CGPoint(x: 12, y: 6.5))
            path.addLine(to: CGPoint(x: 12, y: 4))
            path.move(to: CGPoint(x: 9, y: 7.5))
            path.addQuadCurve(to: CGPoint(x: 15, y: 7.5), control: CGPoint(x: 12, y: 5.6))
        case .long:
            path.move(to: CGPoint(x: 6.5, y: 17.5))
            path.addCurve(to: CGPoint(x: 18.8, y: 5.2), control1: CGPoint(x: 3.8, y: 14.8), control2: CGPoint(x: 5, y: 9.5))
            path.addCurve(to: CGPoint(x: 17.7, y: 14.8), control1: CGPoint(x: 20.3, y: 6.8), control2: CGPoint(x: 20.4, y: 11.2))
            path.addCurve(to: CGPoint(x: 6.5, y: 17.5), control1: CGPoint(x: 14.5, y: 20.2), control2: CGPoint(x: 9.2, y: 22.9))
            path.addEllipse(in: CGRect(x: 9, y: 10, width: 1.7, height: 1.7))
            path.addEllipse(in: CGRect(x: 12, y: 8, width: 1.7, height: 1.7))
            path.addEllipse(in: CGRect(x: 11.5, y: 12, width: 1.7, height: 1.7))
            path.addEllipse(in: CGRect(x: 15, y: 10, width: 1.7, height: 1.7))
        case .dish:
            path.addEllipse(in: CGRect(x: 4.5, y: 4.5, width: 15, height: 15))
            path.addEllipse(in: CGRect(x: 8.5, y: 8.5, width: 7, height: 7))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}
