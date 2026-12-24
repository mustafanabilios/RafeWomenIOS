//
//  RafeUnfoldLeaves.swift
//  RafeWomen
//
//  Opening the iPhone Duo opens the garden: a vine climbs the fold and
//  leaves unroll to both sides, then let go. It lasts a second and a half,
//  never blocks a tap, and doesn't play with Reduce Motion on.
//

import SwiftUI

struct RafeUnfoldLeaves: View {
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt: Date?

    static let duration: Double = 1.6

    var body: some View {
        ZStack {
            if let startedAt {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSince(startedAt)
                    Canvas { context, size in
                        Self.draw(in: &context, size: size, time: time)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: stage) { old, new in
            guard Self.plays(from: old, to: new), !reduceMotion else { return }
            startedAt = .now
        }
        .task(id: startedAt) {
            guard startedAt != nil else { return }
            try? await Task.sleep(for: .seconds(Self.duration))
            guard !Task.isCancelled else { return }
            startedAt = nil
        }
    }

    /// Only a phone that was closed and is now open. Not the first look at
    /// the window, and not an iPad turning on its side.
    nonisolated static func plays(from old: RafeStage, to new: RafeStage) -> Bool {
        old.window.width > 0 && !old.isBook && new.isBook && new.systemColumn != nil
    }

    // MARK: Drawing

    private static let leafCount = 13

    private static func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let fold = size.width / 2
        let leaving = ease((time - 1.0) / 0.55)

        // The vine, from the ground up.
        let climb = ease(time / 0.6)
        var vine = Path()
        let ground = size.height * 1.02
        let top = ground - size.height * 0.98 * climb
        vine.move(to: CGPoint(x: fold, y: ground))
        var y = ground
        while y > top {
            let next = max(y - 24, top)
            let sway = sin(Double(next) / 58) * 3
            vine.addLine(to: CGPoint(x: fold + CGFloat(sway), y: next))
            y = next
        }
        context.stroke(
            vine,
            with: .color(Color.rafeBrand.opacity(0.5 * (1 - leaving))),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        )

        let colors: [Color] = [.rafeBrand, .rafeAccent, .rafeMint, .rafeButter]
        for index in 0..<leafCount {
            let born = 0.10 + Double(index) * 0.045
            let grown = overshoot((time - born) / 0.5)
            guard grown > 0 else { continue }

            let side: CGFloat = index.isMultiple(of: 2) ? 1 : -1
            let height = size.height * (0.95 - 0.068 * CGFloat(index))
            let length = (34 + CGFloat((index * 7) % 4) * 9) * CGFloat(grown)
            let drift = CGFloat(leaving) * (18 + CGFloat(index % 3) * 10)
            let lift = -18.0 - Double((index * 5) % 4) * 7

            var leaf = context
            leaf.opacity = (1 - leaving) * 0.85
            leaf.translateBy(x: fold + side * (2 + drift), y: height + drift * 0.6)
            leaf.rotate(by: .degrees(Double(side) * (lift + leaving * 34)))
            leaf.fill(
                Self.leaf(length: side * length, width: length * 0.36),
                with: .color(colors[index % colors.count])
            )
        }
    }

    /// A leaf growing sideways from the origin. A negative length grows left.
    private static func leaf(length: CGFloat, width: CGFloat) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addQuadCurve(
            to: CGPoint(x: length, y: 0),
            control: CGPoint(x: length * 0.45, y: -width)
        )
        path.addQuadCurve(
            to: .zero,
            control: CGPoint(x: length * 0.55, y: width * 0.7)
        )
        path.closeSubpath()
        return path
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Rises a little past 1 and comes back, like a leaf springing open.
    private static func overshoot(_ value: Double) -> Double {
        guard value > 0 else { return 0 }
        guard value < 1 else { return 1 }
        let t = value - 1
        return 1 + 2.2 * t * t * t + 1.2 * t * t
    }
}
