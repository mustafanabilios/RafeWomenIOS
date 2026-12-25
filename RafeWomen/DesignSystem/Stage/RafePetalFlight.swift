//
//  RafePetalFlight.swift
//  RafeWomen
//
//  With two pages she saves a meal on one side and her plant is on the
//  other. A petal slips out from under the sheet, crosses the fold and
//  lands on the plant: the meal has reached her day. A little over a
//  second, never blocks a tap, and doesn't play with Reduce Motion on.
//

import SwiftUI

struct RafePetalFlight: View {
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flight: Flight?

    struct Flight: Equatable {
        let startedAt: Date
        let from: CGPoint
        let to: CGPoint
    }

    static let duration: Double = 1.5
    private static let travel: Double = 0.95

    var body: some View {
        ZStack {
            if let flight {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSince(flight.startedAt)
                    Canvas { context, _ in
                        Self.draw(in: &context, flight: flight, time: time)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: MealGlimpse.shared.landings) { _, _ in take(off: .now) }
        .task(id: flight) {
            guard flight != nil else { return }
            try? await Task.sleep(for: .seconds(Self.duration))
            guard !Task.isCancelled else { return }
            flight = nil
        }
    }

    private func take(off now: Date) {
        guard stage.isBook, !reduceMotion, let plant = MealGlimpse.shared.visiblePlant else { return }
        flight = Flight(
            startedAt: now,
            from: CGPoint(x: stage.window.width / 2 + 60, y: stage.window.height * 0.82),
            to: plant
        )
    }

    // MARK: Drawing

    /// A soft arc: up from the Save button's side, then down onto the plant.
    nonisolated static func position(at progress: Double, from: CGPoint, to: CGPoint) -> CGPoint {
        let t = CGFloat(min(max(progress, 0), 1))
        let bend = CGPoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 90)
        let a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
        return CGPoint(x: a * from.x + b * bend.x + c * to.x, y: a * from.y + b * bend.y + c * to.y)
    }

    private static func draw(in context: inout GraphicsContext, flight: Flight, time: Double) {
        let raw = min(max(time / travel, 0), 1)
        let progress = raw * raw * (3 - 2 * raw)

        if raw < 1 {
            let here = position(at: progress, from: flight.from, to: flight.to)
            var petal = context
            petal.opacity = min(raw * 6, 1)
            petal.translateBy(x: here.x, y: here.y)
            // It turns over as it falls, like a real one.
            petal.rotate(by: .degrees(-70 + 250 * progress))
            let turn = CGFloat(0.55 + 0.45 * abs(cos(progress * .pi * 2.4)))
            petal.fill(shape(length: 24, width: 15 * turn), with: .color(.rafeAccent))
        } else {
            // Pollen, where it touched down.
            let after = min((time - travel) / 0.5, 1)
            var pollen = context
            pollen.opacity = 1 - after
            for index in 0..<7 {
                let angle = Double(index) / 7 * 2 * .pi
                let reach = CGFloat(8 + 22 * after)
                let spot = CGPoint(
                    x: flight.to.x + CGFloat(cos(angle)) * reach,
                    y: flight.to.y + CGFloat(sin(angle)) * reach
                )
                let dot = CGRect(x: spot.x - 2.2, y: spot.y - 2.2, width: 4.4, height: 4.4)
                pollen.fill(Path(ellipseIn: dot), with: .color(.rafeButter))
            }
        }
    }

    private static func shape(length: CGFloat, width: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: -length / 2, y: 0))
        path.addQuadCurve(to: CGPoint(x: length / 2, y: 0), control: CGPoint(x: 0, y: -width))
        path.addQuadCurve(to: CGPoint(x: -length / 2, y: 0), control: CGPoint(x: 0, y: width))
        path.closeSubpath()
        return path
    }
}
