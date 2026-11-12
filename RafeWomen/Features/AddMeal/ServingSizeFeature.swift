import SwiftUI
import UIKit

// MARK: - Pure math

enum ServingMath {
    static let steps: [Double] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
    static let min: Double = 0.25
    static let max: Double = 2.0

    static func snap(_ value: Double) -> Double {
        guard value.isFinite else { return 1.0 }
        let clamped = Swift.max(min, Swift.min(max, value))
        let i = Int(((clamped - min) / 0.25).rounded())
        return steps[Swift.max(0, Swift.min(steps.count - 1, i))]
    }

    static func index(_ multiplier: Double) -> Int {
        guard multiplier.isFinite else { return 3 }
        return steps.enumerated().min {
            abs($0.element - multiplier) < abs($1.element - multiplier)
        }?.offset ?? 3
    }

    static func fraction(_ multiplier: Double) -> String {
        ["¼", "½", "¾", "1", "1¼", "1½", "1¾", "2"][index(multiplier)]
    }

    static func scaled(_ base: Int, _ multiplier: Double) -> Int {
        Int((Double(base) * multiplier).rounded())
    }

    static func base(fromEdited edited: Int, _ multiplier: Double) -> Int {
        Int((Double(edited) / multiplier).rounded())
    }

    static func t(_ multiplier: Double) -> Double {
        (multiplier - min) / (max - min)
    }
}

// MARK: - Serving size card

struct ServingSizeCard: View {
    @Binding var multiplier: Double
    let baseKcal: Int
    var referenceDescription = "The photo showed a full plate — tell Rafe what yours was."
    var referenceKcalLabel = "in the photo"
    var referenceKind = "photo"
    var showsEntranceSweep = true
    var reduceMotionOverride: Bool? = nil
    var onEntranceChange: (Bool) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionReduced: Bool { reduceMotionOverride ?? reduceMotion }
    @State private var pop = false
    @State private var notchPulse = false
    @State private var lastIndex = 3

    var body: some View {
        ZStack {
            tintMint.opacity(clamp01((1 - multiplier) * 1.4))
            tintButter.opacity(clamp01((multiplier - 1) * 1.1))
            content
        }
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeOat))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .animation(motionReduced ? nil : .spring(response: 0.4, dampingFraction: 0.85), value: multiplier)
        .onAppear {
            lastIndex = ServingMath.index(multiplier)
            guard showsEntranceSweep, !motionReduced, abs(multiplier - 1) < 0.001 else { return }
            onEntranceChange(true)
            let target = multiplier
            multiplier = ServingMath.min
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) {
                    multiplier = target
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                    onEntranceChange(false)
                }
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SERVING SIZE")
                .font(.rafeSans(9.5, .bold))
                .tracking(2.2)
                .foregroundStyle(Color.rafeStroke)

            HStack(spacing: 10) {
                bowl.scaleEffect(0.86 + multiplier * 0.14)
                Text("How much did you actually eat?")
                    .font(.rafeSerif(20, .bold))
                    .foregroundStyle(Color.rafeInk)
                    .lineLimit(2)
            }

            Text(referenceDescription)
                .font(.rafeSerif(12, .semibold).italic())
                .foregroundStyle(Color.rafeStroke)

            slider.padding(.top, 26)
            deltaRow.padding(.top, 14)
            Text(mood)
                .font(.rafeSerif(11.5, .semibold).italic())
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 8)
                .animation(motionReduced ? nil : .easeOut(duration: 0.25), value: mood)
        }
        .padding(18)
    }

    // MARK: Slider

    private var slider: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let inset: CGFloat = 16
            let usableWidth = Swift.max(1, width - inset * 2)
            let center = inset + usableWidth / 2
            let markerX = { (index: Int) in inset + usableWidth * CGFloat(index) / 7 }
            let thumbX = inset + usableWidth * CGFloat(ServingMath.t(multiplier))
            let fillWidth = Swift.max(12, usableWidth * CGFloat(ServingMath.t(multiplier)))

            ZStack(alignment: .leading) {
                Capsule().fill(Color.rafeHairline)
                    .frame(width: usableWidth, height: 12)
                    .position(x: center, y: 6)
                Capsule()
                    .fill(LinearGradient(colors: [Color.rafeMint, Color.rafeButter],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: fillWidth, height: 12)
                    .position(x: inset + fillWidth / 2, y: 6)

                ForEach(0..<8, id: \.self) { index in
                    Circle()
                        .fill(ServingMath.steps[index] <= multiplier + 0.001 ? Color.rafeMint : Color.rafeLinen)
                        .frame(width: 5, height: 5)
                        .overlay(Circle().strokeBorder(Color.rafeHairline, lineWidth: 1))
                        .position(x: markerX(index), y: 6)
                }

                Capsule().fill(Color.rafeStroke.opacity(0.5))
                    .frame(width: 2, height: 22)
                    .position(x: markerX(3), y: 6)
                notchRing.position(x: markerX(3), y: 6)
                thumb.position(x: thumbX, y: 6)
                bubble.position(x: thumbX, y: -22)
                labelsRow(width: usableWidth).position(x: center, y: 40)
            }
            .frame(height: 52)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in set(fromX: value.location.x, width: width, inset: inset, usableWidth: usableWidth) }
            )
        }
        .frame(height: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Serving size")
        .accessibilityValue("\(ServingMath.fraction(multiplier)) of the reference serving")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(to: ServingMath.index(multiplier) + 1)
            case .decrement: step(to: ServingMath.index(multiplier) - 1)
            @unknown default: break
            }
        }
    }

    private var thumb: some View {
        Circle().fill(Color.rafeLinen)
            .frame(width: 34, height: 34)
            .overlay(Circle().strokeBorder(Color.rafeMint, lineWidth: 2.5))
            .overlay(Circle().fill(Color.rafeMint).frame(width: 12, height: 12))
            .shadow(color: Color.rafeInk.opacity(0.18), radius: 8, y: 4)
    }

    private var bubble: some View {
        Text(ServingMath.fraction(multiplier))
            .font(.rafeSerif(13, .bold))
            .foregroundStyle(Color.rafeLinen)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.rafeInk))
            .scaleEffect(pop ? 1.16 : 1)
            .shadow(color: Color.rafeInk.opacity(0.22), radius: 8, y: 4)
    }

    private var notchRing: some View {
        Circle().strokeBorder(Color.rafeButter, lineWidth: 2)
            .frame(width: 26, height: 26)
            .opacity(notchPulse ? 0 : 0.9)
            .scaleEffect(notchPulse ? 1.5 : 0.5)
    }

    private func labelsRow(width: CGFloat) -> some View {
        ZStack {
            ForEach(0..<8, id: \.self) { index in
                Text(["¼", "½", "¾", "1", "1¼", "1½", "1¾", "2"][index])
                    .font(.rafeSans(10, index == ServingMath.index(multiplier) ? .bold : .semibold))
                    .foregroundStyle(index == ServingMath.index(multiplier) ? Color.rafeMint : Color.rafeStroke)
                    .scaleEffect(index == ServingMath.index(multiplier) ? 1.15 : 1)
                    .position(x: width * CGFloat(index) / 7, y: 8)
            }
        }
        .frame(width: width, height: 16)
    }

    private var bowl: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 24
            var path = Path()
            path.addArc(center: CGPoint(x: 12 * scale, y: 11 * scale), radius: 8 * scale,
                        startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            path.move(to: CGPoint(x: 9 * scale, y: 11 * scale))
            path.addLine(to: CGPoint(x: 9 * scale, y: 9.5 * scale))
            path.move(to: CGPoint(x: 12 * scale, y: 11 * scale))
            path.addLine(to: CGPoint(x: 12 * scale, y: 8.5 * scale))
            path.move(to: CGPoint(x: 15 * scale, y: 11 * scale))
            path.addLine(to: CGPoint(x: 15 * scale, y: 9.5 * scale))
            path.move(to: CGPoint(x: 8 * scale, y: 20 * scale))
            path.addLine(to: CGPoint(x: 16 * scale, y: 20 * scale))
            context.stroke(path, with: .color(Color.rafeMint),
                           style: StrokeStyle(lineWidth: 1.7 * scale, lineCap: .round))
        }
        .frame(width: 30, height: 30)
    }

    private var tintMint: some View {
        RadialGradient(colors: [Color.rafeMint.opacity(0.16), .clear],
                       center: .init(x: 0.2, y: 0), startRadius: 0, endRadius: 320)
    }

    private var tintButter: some View {
        RadialGradient(colors: [Color.rafeButter.opacity(0.22), .clear],
                       center: .init(x: 0.8, y: 0), startRadius: 0, endRadius: 320)
    }

    // MARK: Delta and mood

    private var deltaRow: some View {
        HStack(spacing: 6) {
            Text("1 serving = \(baseKcal) kcal")
                .font(.rafeSans(12, .semibold))
                .foregroundStyle(Color.rafeStroke)
            if abs(multiplier - 1) > 0.001 {
                Text("→")
                    .font(.rafeSans(12, .bold))
                    .foregroundStyle(Color.rafeMint)
                Text("\(ServingMath.fraction(multiplier)) serving =")
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Text("\(ServingMath.scaled(baseKcal, multiplier))")
                    .font(.rafeSerif(15, .bold))
                    .foregroundStyle(Color.rafeMint)
                    .contentTransition(.numericText(value: Double(ServingMath.scaled(baseKcal, multiplier))))
                Text("kcal")
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(Color.rafeStroke)
            } else {
                Text("— exactly what you had.")
                    .font(.rafeSerif(12, .semibold).italic())
                    .foregroundStyle(Color.rafeStroke)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.88)
        .animation(motionReduced ? nil : .easeOut(duration: 0.2), value: multiplier)
    }

    private var mood: String {
        switch multiplier {
        case 1:
            return referenceKind == "photo"
                ? "Exactly the photographed plate — nothing adjusted."
                : "Exactly the reference serving — nothing adjusted."
        case ..<1:
            let reference = referenceKind == "photo" ? "the photo" : referenceKind
            return "A lighter plate than \(reference) — \(ServingMath.fraction(multiplier)) of it. Honoured, never judged."
        default:
            let reference = referenceKind == "photo" ? "the photo" : referenceKind
            return "A fuller plate than \(reference) — \(ServingMath.fraction(multiplier)) of it. Thank you for telling Rafe."
        }
    }

    // MARK: Interaction

    private func set(fromX x: CGFloat, width: CGFloat, inset: CGFloat, usableWidth: CGFloat) {
        let position = Swift.max(0, Swift.min(1, (x - inset) / usableWidth))
        let value = ServingMath.min + Double(position) * (ServingMath.max - ServingMath.min)
        step(to: ServingMath.index(ServingMath.snap(value)))
    }

    private func step(to index: Int) {
        let clamped = Swift.max(0, Swift.min(7, index))
        let value = ServingMath.steps[clamped]
        guard abs(value - multiplier) > 0.001 else { return }

        onEntranceChange(false)
        let crossedReference = (lastIndex < 3 && clamped >= 3) || (lastIndex > 3 && clamped <= 3)
        lastIndex = clamped
        withAnimation(motionReduced ? nil : .spring(response: 0.4, dampingFraction: 0.85)) {
            multiplier = value
            if !motionReduced { pop = true }
        }
        UISelectionFeedbackGenerator().selectionChanged()

        guard !motionReduced else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pop = false }
        }
        if crossedReference {
            notchPulse = false
            withAnimation(.easeOut(duration: 0.7)) { notchPulse = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { notchPulse = false }
        }
    }

    private func clamp01(_ value: Double) -> Double { Swift.max(0, Swift.min(0.9, value)) }
}

private struct ServingSizeCardPreview: View {
    @State private var multiplier: Double
    let baseKcal: Int
    let scheme: ColorScheme
    let reduceMotion: Bool

    init(multiplier: Double, baseKcal: Int = 1250, scheme: ColorScheme, reduceMotion: Bool = false) {
        _multiplier = State(initialValue: multiplier)
        self.baseKcal = baseKcal
        self.scheme = scheme
        self.reduceMotion = reduceMotion
    }

    var body: some View {
        ServingSizeCard(
            multiplier: $multiplier,
            baseKcal: baseKcal,
            showsEntranceSweep: false,
            reduceMotionOverride: reduceMotion
        )
        .padding(20)
        .background(Color.rafeLinen)
        .environment(\.colorScheme, scheme)
    }
}

#Preview("One · Light") { ServingSizeCardPreview(multiplier: 1, baseKcal: 1250, scheme: .light) }
#Preview("Three Quarters · Light") { ServingSizeCardPreview(multiplier: 0.75, baseKcal: 1250, scheme: .light) }
#Preview("Double · Light") { ServingSizeCardPreview(multiplier: 2, baseKcal: 1250, scheme: .light) }
#Preview("One and Three Quarters · Light") { ServingSizeCardPreview(multiplier: 1.75, baseKcal: 1250, scheme: .light) }
#Preview("One · Dark") { ServingSizeCardPreview(multiplier: 1, baseKcal: 1250, scheme: .dark) }
#Preview("Three Quarters · Dark") { ServingSizeCardPreview(multiplier: 0.75, baseKcal: 1250, scheme: .dark) }
#Preview("Double · Dark") { ServingSizeCardPreview(multiplier: 2, baseKcal: 1250, scheme: .dark) }
#Preview("One and Three Quarters · Dark") { ServingSizeCardPreview(multiplier: 1.75, baseKcal: 1250, scheme: .dark) }
#Preview("Reduce Motion") { ServingSizeCardPreview(multiplier: 1, baseKcal: 1250, scheme: .light, reduceMotion: true) }
