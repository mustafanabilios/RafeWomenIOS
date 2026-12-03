//
//  MealStemView.swift
//  RafeWomen
//
//  What grew in a meal. A logged meal is a stem: its items hang on it as
//  leaves, sized by their calories, and the total opens as a flower at the
//  end. Everything is derived from ONE animated value, `t` (seconds into the
//  opening film), so opening, folding and any interruption in between use the
//  same math and never fight each other. SwiftUI interpolates `t`; the view
//  only reads it.
//
//  Timeline (opening, seconds):
//    0.00–0.60  the plot's height opens (ease out)
//    0.04–0.74  the stem draws down; the bud leads it
//    0.06+0.1·i leaf i rides down the stem from the sprout, turns, grows (0.62 s)
//    +0.40      its name settles; its calories count up
//    0.74       the bud opens: 5 petals, 0.05 s apart; the total counts
//    1.19–1.60  macros and the source note fade in
//  Folding plays the same film backwards, about twice as fast.
//

import SwiftUI

// MARK: - Easing

enum StemEase {
    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    static func out(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    static func inOut(_ x: Double) -> Double {
        x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }
    /// Ease out with a small overshoot — leaves and petals settle with a spring.
    static func overshoot(_ x: Double) -> Double {
        let c1 = 1.5
        let c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }
}

// MARK: - Layout

/// Where everything sits at a given moment. Pure, so it can be unit tested.
struct StemLayout: Equatable {
    static let duration: Double = 1.7
    static let bloomStart: Double = 0.74
    static let stemX: CGFloat = 29
    static let glyphTop: CGFloat = 13
    static let glyphBase: CGFloat = 35
    static let nodeSpacing: CGFloat = 46
    static let labelLeading: CGFloat = 70
    static let trailingInset: CGFloat = 15
    static let bloomRadius: CGFloat = 17

    let leafCount: Int
    /// Height of the collapsed row the stem hangs from.
    let rowHeight: CGFloat
    /// Lines of text under the total: macros plus the source note.
    let noteLines: Int

    var firstLabelTop: CGFloat { rowHeight + 7 }

    func nodeY(_ index: Int) -> CGFloat {
        firstLabelTop + 9 + CGFloat(index) * Self.nodeSpacing
    }

    var bloomY: CGFloat {
        leafCount > 0 ? nodeY(leafCount - 1) + 72 : rowHeight + 53
    }

    var openHeight: CGFloat {
        bloomY + 17 + CGFloat(noteLines) * 16 + 2 + 16
    }

    /// The plot's height at time `t`.
    func height(at t: Double) -> CGFloat {
        let progress = StemEase.out(StemEase.clamp(t / 0.6))
        return rowHeight + (openHeight - rowHeight) * CGFloat(progress)
    }

    /// Leaves arrive one after another; many items tighten the gap so the
    /// whole film still fits in `duration`.
    var leafStagger: Double { min(0.1, 0.5 / Double(max(leafCount - 1, 1))) }

    func leafStart(_ index: Int) -> Double { 0.06 + leafStagger * Double(index) }

    /// A gentle sway so the stem reads as grown, not ruled.
    static func stemPosition(atY y: CGFloat) -> CGFloat {
        stemX + 1.6 * CGFloat(sin(Double(y) / 19))
    }
}

// MARK: - View

struct MealStemView: View, Animatable {
    /// Seconds into the opening film; 0 is the folded row.
    var t: Double
    let leaves: [MealBreakdownLeaf]
    let totalCalories: Int
    let proteinGrams: Int
    let carbohydrateGrams: Int
    let fatGrams: Int
    let note: StemSourceNote
    let rowHeight: CGFloat

    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    private var layout: StemLayout {
        StemLayout(
            leafCount: leaves.count,
            rowHeight: rowHeight,
            noteLines: note == .noBreakdown ? 3 : 2
        )
    }

    /// The leaf length scales with calories, against the biggest real item.
    private var maxWeight: Double {
        let real = leaves.filter { !$0.isAdjustment }.map { Double(abs($0.calories)) }
        return max(1, real.max() ?? Double(leaves.map { abs($0.calories) }.max() ?? 1))
    }

    private func leafLength(_ leaf: MealBreakdownLeaf) -> CGFloat {
        let share = min(1, Double(abs(leaf.calories)) / maxWeight)
        return CGFloat(12 + 26 * pow(share, 0.8))
    }

    /// Deepest green for the biggest item, lighter for the smaller ones.
    private func leafOpacity(_ index: Int) -> Double {
        let real = leaves.enumerated().filter { !$0.element.isAdjustment }
        let ranked = real.sorted { $0.element.calories > $1.element.calories }
        let rank = ranked.firstIndex { $0.offset == index } ?? 0
        return [1.0, 0.78, 0.58, 0.42][min(rank, 3)]
    }

    var body: some View {
        let layout = self.layout
        let height = layout.height(at: t)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                drawStem(context, layout)
                drawJoints(context, layout)
                drawLeaves(context, layout)
                drawBloom(context, layout)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ForEach(Array(leaves.enumerated()), id: \.element.id) { index, leaf in
                leafLabel(leaf, index: index, layout: layout)
            }
            totalBlock(layout)
            noteBlock(layout)
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    private func drawStem(_ context: GraphicsContext, _ layout: StemLayout) {
        let tipProgress = StemEase.inOut(StemEase.clamp((t - 0.04) / 0.7))
        let tipY = StemLayout.glyphTop + (layout.bloomY - StemLayout.glyphTop) * CGFloat(tipProgress)
        let endY = max(tipY, StemLayout.glyphBase)
        let gaps = jointGaps(layout)

        var path = Path()
        var pen: CGPoint?
        var y = StemLayout.glyphTop
        while y < endY {
            let next = min(y + 3, endY)
            let mid = (y + next) / 2
            let inGap = gaps.contains { abs(mid - $0.center) < $0.half }
            if inGap {
                pen = nil
            } else {
                let from = CGPoint(x: StemLayout.stemPosition(atY: y), y: y)
                let to = CGPoint(x: StemLayout.stemPosition(atY: next), y: next)
                if pen == nil { path.move(to: from) }
                path.addLine(to: to)
                pen = to
            }
            y = next
        }
        context.stroke(
            path,
            with: .color(Theme.accent),
            style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
        )

        // The bud leads the stem down and opens where it ends.
        let budOpacity = 1 - StemEase.clamp((t - StemLayout.bloomStart) / 0.15)
        if budOpacity > 0.01 {
            let center = CGPoint(x: StemLayout.stemPosition(atY: tipY), y: tipY - 2)
            let rect = CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)
            context.fill(Path(ellipseIn: rect), with: .color(Theme.petal.opacity(budOpacity)))
        }
    }

    private struct JointGap {
        let center: CGFloat
        let half: CGFloat
        let scale: Double
        let isEquals: Bool
    }

    /// The "+" between leaves and the "=" before the bloom. They cut a gap in
    /// the stem, so the equation reads on the stem itself.
    private func jointGaps(_ layout: StemLayout) -> [JointGap] {
        var result: [JointGap] = []
        let count = leaves.count
        if count > 1 {
            for k in 0..<(count - 1) {
                let mid = (layout.nodeY(k) + layout.nodeY(k + 1)) / 2
                let p = StemEase.overshoot(StemEase.clamp((t - (layout.leafStart(k + 1) + 0.2)) / 0.25))
                result.append(JointGap(center: mid, half: 7.5 * CGFloat(max(0, p)), scale: max(0, p), isEquals: false))
            }
        }
        if count > 0 {
            let mid = (layout.nodeY(count - 1) + layout.bloomY - StemLayout.bloomRadius) / 2
            let p = StemEase.overshoot(StemEase.clamp((t - (StemLayout.bloomStart - 0.1)) / 0.25))
            result.append(JointGap(center: mid, half: 7.5 * CGFloat(max(0, p)), scale: max(0, p), isEquals: true))
        }
        return result
    }

    private func drawJoints(_ context: GraphicsContext, _ layout: StemLayout) {
        for joint in jointGaps(layout) where joint.scale > 0.02 {
            var c = context
            c.translateBy(x: StemLayout.stemPosition(atY: joint.center), y: joint.center)
            c.scaleBy(x: CGFloat(joint.scale), y: CGFloat(joint.scale))
            var mark = Path()
            if joint.isEquals {
                mark.move(to: CGPoint(x: -3.2, y: -1.7)); mark.addLine(to: CGPoint(x: 3.2, y: -1.7))
                mark.move(to: CGPoint(x: -3.2, y: 1.7)); mark.addLine(to: CGPoint(x: 3.2, y: 1.7))
            } else {
                mark.move(to: CGPoint(x: -3, y: 0)); mark.addLine(to: CGPoint(x: 3, y: 0))
                mark.move(to: CGPoint(x: 0, y: -3)); mark.addLine(to: CGPoint(x: 0, y: 3))
            }
            c.stroke(mark, with: .color(Color.rafeBerry),
                     style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
    }

    private func leafPath(length: CGFloat) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addCurve(
            to: CGPoint(x: length, y: 0),
            control1: CGPoint(x: 0.2 * length, y: -0.24 * length),
            control2: CGPoint(x: 0.7 * length, y: -0.26 * length)
        )
        p.addCurve(
            to: .zero,
            control1: CGPoint(x: 0.7 * length, y: 0.26 * length),
            control2: CGPoint(x: 0.2 * length, y: 0.24 * length)
        )
        p.closeSubpath()
        return p
    }

    private static let nodeRotations: [Double] = [-28, -36, -24, -34, -30]

    private func drawLeaves(_ context: GraphicsContext, _ layout: StemLayout) {
        let count = leaves.count
        guard count > 0 else { return }
        let glyphStep: CGFloat = count > 1 ? min(4.8, 15 / CGFloat(count - 1)) : 0

        for (index, leaf) in leaves.enumerated() {
            let start = layout.leafStart(index)
            let travel = StemEase.clamp((t - start) / 0.62)
            let glyphY = (StemLayout.glyphBase - 3) - CGFloat(index) * glyphStep
            let y = glyphY + (layout.nodeY(index) - glyphY) * CGFloat(StemEase.out(travel))
            let x = StemLayout.stemPosition(atY: y)

            let side: Double = index % 2 == 0 ? -1 : 1
            let flip = StemEase.out(StemEase.clamp(travel * 1.6))
            let sx = side + (1 - side) * flip

            let length = leafLength(leaf)
            let glyphScale = 7 / Double(length)
            let grow = StemEase.overshoot(StemEase.clamp((t - start) / 0.5))
            let scale = glyphScale + (1 - glyphScale) * grow

            let nodeRotation = Self.nodeRotations[index % Self.nodeRotations.count]
            let rotation = -38 + (nodeRotation + 38) * StemEase.overshoot(travel)

            var c = context
            c.translateBy(x: x, y: y)
            c.scaleBy(x: CGFloat(sx * scale), y: CGFloat(scale))
            c.rotate(by: .degrees(rotation))

            let blade = leafPath(length: length)
            if leaf.isAdjustment {
                c.stroke(
                    blade,
                    with: .color(Color.rafeSub),
                    style: StrokeStyle(lineWidth: 1.2, lineJoin: .round, dash: [3, 2])
                )
            } else {
                c.fill(blade, with: .color(Theme.accent.opacity(leafOpacity(index))))
                var rib = Path()
                rib.move(to: .zero)
                rib.addLine(to: CGPoint(x: 0.85 * length, y: 0))
                c.stroke(
                    rib,
                    with: .color(Color.rafeOnBrand.opacity(0.4)),
                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round)
                )
            }
        }
    }

    private func drawBloom(_ context: GraphicsContext, _ layout: StemLayout) {
        let spin = StemEase.out(StemEase.clamp((t - StemLayout.bloomStart) / 0.8))
        let center = CGPoint(x: StemLayout.stemPosition(atY: layout.bloomY), y: layout.bloomY)

        for petal in 0..<5 {
            let open = StemEase.overshoot(
                StemEase.clamp((t - StemLayout.bloomStart - Double(petal) * 0.05) / 0.5)
            )
            guard open > 0.01 else { continue }
            var c = context
            c.translateBy(x: center.x, y: center.y)
            c.rotate(by: .degrees(Double(petal) * 72 - 35 * (1 - spin)))
            c.translateBy(x: 0, y: -9.5)
            c.scaleBy(x: CGFloat(open), y: CGFloat(open))
            let ellipse = Path(ellipseIn: CGRect(x: -5.6, y: -9.5, width: 11.2, height: 19))
            c.fill(ellipse, with: .color(Theme.petal))
            c.stroke(ellipse, with: .color(Color.rafeBerry.opacity(0.35)), lineWidth: 0.8)
        }

        let core = StemEase.overshoot(StemEase.clamp((t - StemLayout.bloomStart - 0.02) / 0.4))
        if core > 0.01 {
            var c = context
            c.translateBy(x: center.x, y: center.y)
            c.scaleBy(x: CGFloat(core), y: CGFloat(core))
            c.fill(Path(ellipseIn: CGRect(x: -4.6, y: -4.6, width: 9.2, height: 9.2)),
                   with: .color(Theme.butter))
        }
    }

    // MARK: Text

    private func leafLabel(_ leaf: MealBreakdownLeaf, index: Int, layout: StemLayout) -> some View {
        let start = layout.leafStart(index)
        let appear = StemEase.out(StemEase.clamp((t - start - 0.4) / 0.35))
        let counted = StemEase.out(StemEase.clamp((t - start - 0.42) / 0.6))
        let shown = Int((Double(abs(leaf.calories)) * counted).rounded())
        let kcalText = leaf.isAdjustment ? "\(leaf.calories < 0 ? "−" : "+")\(shown)" : "\(shown)"

        return VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if leaf.isAdjustment {
                    Text("Your adjustment")
                        .font(.system(size: 13, weight: .regular).italic())
                        .foregroundStyle(Color.rafeSub)
                        .lineLimit(1)
                } else {
                    Text(leaf.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                        .lineLimit(1)
                }
                StemLeader()
                    .frame(height: 2)
                    .frame(maxWidth: .infinity)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                Text(kcalText)
                    .font(.themeSerif(size: 15, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .monospacedDigit()
            }
            if let portion = leaf.portion {
                Text(portion)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .lineLimit(1)
            } else if leaf.isAdjustment {
                Text("you changed the total")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
        }
        .padding(.leading, StemLayout.labelLeading)
        .padding(.trailing, StemLayout.trailingInset)
        .offset(x: CGFloat((1 - appear) * -8), y: layout.firstLabelTop + CGFloat(index) * StemLayout.nodeSpacing)
        .opacity(appear)
    }

    private func totalBlock(_ layout: StemLayout) -> some View {
        let appear = StemEase.out(StemEase.clamp((t - StemLayout.bloomStart - 0.1) / 0.35))
        let counted = StemEase.out(StemEase.clamp((t - StemLayout.bloomStart - 0.05) / 0.7))
        let shown = Int((Double(totalCalories) * counted).rounded())
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(shown)")
                .font(.themeSerif(size: 34, weight: .bold))
                .foregroundStyle(Theme.accent)
                .monospacedDigit()
            Text("kcal")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.rafeSub)
        }
        .padding(.leading, StemLayout.labelLeading)
        .offset(y: layout.bloomY - 22)
        .opacity(appear)
    }

    private func noteBlock(_ layout: StemLayout) -> some View {
        let appear = StemEase.out(StemEase.clamp((t - StemLayout.bloomStart - 0.45) / 0.4))
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(proteinGrams) g protein · \(carbohydrateGrams) g carbs · \(fatGrams) g fat")
            Text(note.line)
        }
        .font(.themeSerif(size: 11.5, weight: .medium).italic())
        .foregroundStyle(Color.rafeSub)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, StemLayout.labelLeading)
        .padding(.trailing, StemLayout.trailingInset)
        .offset(y: layout.bloomY + 17)
        .opacity(appear)
    }
}

/// The dotted line that leads from a name to its calories, like a menu.
private struct StemLeader: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0, y: proxy.size.height / 2))
                path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height / 2))
            }
            .stroke(
                Color.rafeSub.opacity(0.45),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.1, 4])
            )
        }
    }
}
