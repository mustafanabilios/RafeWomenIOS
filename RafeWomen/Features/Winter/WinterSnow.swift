//
//  WinterSnow.swift
//  RafeWomen
//
//  The few pieces the winter touch is made of: a still field of flakes that
//  can fall into place once, and a small cap of snow for flowers and plants.
//  Motion lasts a few seconds and then stops for good, so nothing keeps the
//  screen busy while she scrolls.
//

import SwiftUI
import UIKit

// MARK: - Flakes

struct SnowFlake: Sendable {
    /// Resting position, 0...1 across and down the layer.
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let opacity: Double
    /// Sideways sway while falling, in points.
    let drift: CGFloat
    /// When this flake starts falling, 0...1 of the fall's first half.
    let delay: Double
}

enum SnowField {
    /// The same flakes every time for a given seed, so the settled snow
    /// never jumps between launches.
    static func flakes(
        count: Int,
        seed: UInt64,
        xRange: ClosedRange<CGFloat> = 0.02...0.98,
        yRange: ClosedRange<CGFloat> = 0.04...0.96,
        radii: [CGFloat] = [1.1, 1.4, 1.7, 1.7, 2.1, 2.6, 3.1]
    ) -> [SnowFlake] {
        var state = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(UInt64(1) << 53)
        }
        func value(in range: ClosedRange<CGFloat>) -> CGFloat {
            range.lowerBound + CGFloat(next()) * (range.upperBound - range.lowerBound)
        }
        return (0..<max(count, 0)).map { _ in
            let x = value(in: xRange)
            let y = value(in: yRange)
            let radius = radii[min(Int(next() * Double(radii.count)), radii.count - 1)]
            return SnowFlake(
                x: x,
                y: y,
                radius: radius,
                opacity: 0.72 + next() * 0.28,
                drift: CGFloat(next() * 2 - 1) * 9,
                delay: next()
            )
        }
    }
}

/// Snow that falls into place for a few seconds when `play` turns on, then
/// holds still. Under Reduce Motion, Low Power Mode or a scroll it simply
/// shows the settled snow.
struct SnowfallLayer: View {
    let flakes: [SnowFlake]
    var play: Bool
    /// Soft shadow under each flake, for light grounds where white alone
    /// would vanish.
    var shadowed: Bool = false
    /// How far a flake falls, as a share of the layer's height.
    var fallDistance: CGFloat = 0.22
    var duration: Double = 3

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.rafeIsScrolling) private var isScrolling

    @State private var startDate: Date?
    @State private var isFalling = false

    private var canMove: Bool {
        !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        Group {
            if isFalling || (play && startDate == nil && canMove) {
                TimelineView(.animation) { timeline in
                    canvas(elapsed: startDate.map { timeline.date.timeIntervalSince($0) } ?? 0)
                }
            } else {
                canvas(elapsed: .infinity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: play) {
            guard play, canMove else {
                isFalling = false
                startDate = .distantPast
                return
            }
            startDate = .now
            isFalling = true
            try? await Task.sleep(for: .seconds(duration))
            isFalling = false
        }
        .onChange(of: isScrolling) { _, scrolling in
            // Give every frame to the scroll: the snow lands at once.
            if scrolling, isFalling { isFalling = false }
        }
    }

    private func canvas(elapsed: Double) -> some View {
        Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            if shadowed {
                context.addFilter(.shadow(
                    color: Color(red: 0.22, green: 0.34, blue: 0.40).opacity(0.42),
                    radius: 1.4,
                    x: 0,
                    y: 0.6
                ))
            }
            let fall = fallDistance * size.height
            for flake in flakes {
                let state = Self.state(of: flake, elapsed: elapsed, duration: duration)
                guard state.opacity > 0.01 else { continue }
                let lift = (1 - state.progress)
                let x = flake.x * size.width + flake.drift * CGFloat(sin(Double(lift) * 3.2))
                let y = flake.y * size.height - fall * lift
                let r = flake.radius
                context.fill(
                    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(.white.opacity(state.opacity))
                )
            }
        }
    }

    /// Where a flake is in its fall: 0 at the top, 1 at rest, easing out so
    /// the snow slows as it settles.
    private static func state(of flake: SnowFlake, elapsed: Double, duration: Double) -> (progress: CGFloat, opacity: Double) {
        guard elapsed.isFinite else { return (1, flake.opacity) }
        let start = flake.delay * duration * 0.35
        let span = max(duration - start, 0.2)
        let t = min(max((elapsed - start) / span, 0), 1)
        let eased = 1 - pow(1 - t, 2.4)
        let fadeIn = min(t * 5, 1)
        return (CGFloat(eased), flake.opacity * fadeIn)
    }
}

// MARK: - Caps

/// A small cap of snow: a soft dome with a gently uneven lower edge, drawn
/// into `rect` (its top edge is the top of the snow).
struct SnowCapShape: Shape {
    func path(in rect: CGRect) -> Path {
        let l = rect.minX
        let r = rect.maxX
        let top = rect.minY
        let w = rect.width
        let h = rect.height
        let b = top + h
        let cx = rect.midX
        var path = Path()
        path.move(to: CGPoint(x: l, y: b - h * 0.25))
        path.addCurve(
            to: CGPoint(x: cx, y: top),
            control1: CGPoint(x: l, y: top + h * 0.10),
            control2: CGPoint(x: l + w * 0.25, y: top - h * 0.15)
        )
        path.addCurve(
            to: CGPoint(x: r, y: b - h * 0.25),
            control1: CGPoint(x: r - w * 0.25, y: top - h * 0.15),
            control2: CGPoint(x: r, y: top + h * 0.10)
        )
        path.addCurve(
            to: CGPoint(x: r - w * 0.35, y: b),
            control1: CGPoint(x: r - w * 0.10, y: b + h * 0.10),
            control2: CGPoint(x: r - w * 0.25, y: b - h * 0.05)
        )
        path.addCurve(
            to: CGPoint(x: cx - w * 0.15, y: b),
            control1: CGPoint(x: r - w * 0.45, y: b + h * 0.25),
            control2: CGPoint(x: cx - w * 0.05, y: b + h * 0.05)
        )
        path.addCurve(
            to: CGPoint(x: l, y: b - h * 0.25),
            control1: CGPoint(x: l + w * 0.25, y: b - h * 0.10),
            control2: CGPoint(x: l + w * 0.15, y: b + h * 0.20)
        )
        path.closeSubpath()
        return path
    }
}

enum SnowPaint {
    /// A cap of snow `width` wide whose top sits at `top`, centred on
    /// `centerX`, with a faint shade under it so it reads on light grounds.
    static func cap(
        _ context: inout GraphicsContext,
        centerX: CGFloat,
        top: CGFloat,
        width: CGFloat,
        shade: Color?
    ) {
        guard width > 0.5 else { return }
        let rect = CGRect(x: centerX - width / 2, y: top, width: width, height: width * 0.34)
        let shape = SnowCapShape().path(in: rect)
        if let shade {
            context.fill(shape.offsetBy(dx: 0, dy: max(width * 0.05, 0.6)), with: .color(shade))
        }
        context.fill(shape, with: .color(.white))
    }
}
