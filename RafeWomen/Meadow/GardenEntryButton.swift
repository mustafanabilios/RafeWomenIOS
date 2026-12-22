import SwiftUI

/// The Garden ribbon: first row of the meadow card.
/// Free -> paywall gate. Pro -> straight into the sixty-day history.
struct GardenEntryButton: View {
    let isPro: Bool
    let lastSevenKcal: [Int]          // oldest -> today, 7 values
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var pulse = false
    @State private var pressed = false

    var body: some View {
        Button {
            RafeFeedback.haptic(.selection)
            onTap()
        } label: {
            HStack(spacing: 11) {
                iconTile
                textBlock
                Spacer(minLength: 6)
                if typeSize < .accessibility1 { miniArc }
                if isPro { arrowDisc } else { lockChip }
            }
            .padding(.leading, 11)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.rafeRaise)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(LinearGradient(colors: [Color.rafeMint.opacity(0.09), .clear],
                                                 startPoint: .leading, endPoint: .trailing))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.rafeHairline, lineWidth: 1)
                    )
            )
            .scaleEffect(pressed ? 0.985 : 1)
        }
        .buttonStyle(.rafePress)
        .onLongPressGesture(minimumDuration: 0, maximumDistance: 40, perform: {},
                            onPressingChanged: { down in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) { pressed = down }
        })
        .onAppear(perform: startPulse)
        .onChange(of: isPro) { _, _ in startPulse() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Garden, last 60 days"))
        .accessibilityHint(isPro
            ? Text("Opens your full history")
            : Text("Pro feature. Opens subscription options"))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: pieces

    private var iconTile: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(Color.rafeMint.opacity(0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.rafeMint.opacity(0.22), lineWidth: 1)
            )
            .frame(width: 38, height: 38)
            .overlay(
                GardenGlyph()
                    .stroke(Color.rafeMint, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                    .frame(width: 20, height: 20)
            )
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Text("Garden")
                    .font(.rafeSerif(16.5, .semibold))
                    .foregroundStyle(Color.rafeInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text("60 DAYS").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.rafeSans(8.5, .bold)).tracking(0.8)
                    .foregroundStyle(Color.rafeMint)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(Color.rafeMint.opacity(0.12)))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .fixedSize(horizontal: true, vertical: false)
            Text("your whole meadow, bloom by bloom")
                .font(.rafeSans(11, .medium))
                .foregroundStyle(Color.rafeStroke)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .layoutPriority(1)
    }

    /// seven tiny stems: the last seven days at a glance
    private var miniArc: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<7, id: \.self) { i in
                let k = i < lastSevenKcal.count ? lastSevenKcal[i] : 0
                Capsule()
                    .fill(Color.rafeMint.opacity(k > 0 ? 0.7 : 0.35))
                    .frame(width: 4, height: barHeight(k))
            }
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }

    private func barHeight(_ kcal: Int) -> CGFloat {
        CGFloat(min(20, max(4, Double(kcal) / 2000.0 * 20.0)))
    }

    private var arrowDisc: some View {
        ZStack {
            if !reduce {
                Circle()
                    .strokeBorder(Color.rafeBerry.opacity(pulse ? 0 : 0.5), lineWidth: 1.5)
                    .scaleEffect(pulse ? 1.55 : 1)
            }
            Circle().fill(Color.rafeMint)
            ArrowGlyph()
                .stroke(Color.rafeOnAccent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                .frame(width: 15, height: 15)
                .offset(x: pressed ? 2 : 0)
        }
        .frame(width: 32, height: 32)
    }

    private var lockChip: some View {
        HStack(spacing: 5) {
            LockGlyph()
                .stroke(Color.rafeOnPetal, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: 10, height: 10)
            Text("PRO").lineLimit(1).minimumScaleFactor(0.8)
                .font(.rafeSans(9, .bold)).tracking(1.2)
                .foregroundStyle(Color.rafeOnPetal)
        }
        .padding(.horizontal, 11)
        .frame(height: 27)
        .background(Capsule().fill(Color.rafeBerry.opacity(0.42)))
        .overlay(Capsule().strokeBorder(Color.rafeBerry.opacity(0.6), lineWidth: 1))
    }

    private func startPulse() {
        pulse = false
        guard isPro, !reduce else { return }
        withAnimation(.easeOut(duration: 3.4).repeatForever(autoreverses: false)) {
            pulse = true
        }
    }
}

// MARK: - monoline glyphs (24-grid)

struct GardenGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * s, y: r.minY + y * s)
        }
        var path = Path()
        path.move(to: p(5, 20)); path.addLine(to: p(5, 12))
        path.addArc(center: p(12, 12), radius: 7 * s,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: p(19, 20))
        path.move(to: p(12, 20)); path.addLine(to: p(12, 14))
        path.move(to: p(12, 15))
        path.addCurve(to: p(7.8, 11.4), control1: p(9.4, 15), control2: p(7.9, 13.6))
        path.addCurve(to: p(12, 15), control1: p(10.2, 11.6), control2: p(11.8, 13))
        path.move(to: p(12, 13.6))
        path.addCurve(to: p(16.2, 10), control1: p(14.6, 13.6), control2: p(16.1, 12.2))
        path.addCurve(to: p(12, 13.6), control1: p(13.8, 10.2), control2: p(12.2, 11.6))
        return path
    }
}

private struct ArrowGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * s, y: r.minY + y * s)
        }
        var path = Path()
        path.move(to: p(5, 12)); path.addLine(to: p(18, 12))
        path.move(to: p(13, 7)); path.addLine(to: p(18, 12)); path.addLine(to: p(13, 17))
        return path
    }
}

struct LockGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * s, y: r.minY + y * s)
        }
        var path = Path()
        path.addRoundedRect(in: CGRect(x: p(6, 11).x, y: p(6, 11).y, width: 12 * s, height: 8 * s),
                            cornerSize: CGSize(width: 2 * s, height: 2 * s))
        path.move(to: p(9, 11)); path.addLine(to: p(9, 8.5))
        path.addCurve(to: p(15, 8.5), control1: p(9, 5), control2: p(15, 5))
        path.addLine(to: p(15, 11))
        return path
    }
}

#Preview("Ribbon · Pro") {
    GardenEntryButton(isPro: true, lastSevenKcal: [420, 0, 1180, 760, 1441, 980, 466]) { }
        .padding(16)
        .background(Color.rafeLinen)
}
#Preview("Ribbon · Free") {
    GardenEntryButton(isPro: false, lastSevenKcal: [420, 0, 1180, 760, 1441, 980, 466]) { }
        .padding(16)
        .background(Color.rafeLinen)
        .preferredColorScheme(.dark)
}
