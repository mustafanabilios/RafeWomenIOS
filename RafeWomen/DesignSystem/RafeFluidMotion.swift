//
//  RafeFluidMotion.swift
//  RafeWomen
//
//  How things move between two places. The rules, borrowed from the apps
//  that feel fluid:
//
//  • Nothing is cut. A page, a marker or a sheet travels from where it was.
//  • Every touch answers at once, by a few points, on every button.
//  • Springs, not fixed curves, for anything a finger can interrupt: a
//    spring picks up from the current position and speed.
//  • Only transforms and opacity move (scale, offset), so the phone never
//    has to lay a screen out again mid-motion.
//
//  Everything stands still under Reduce Motion.
//

import SwiftUI

// MARK: - Press

/// Press feedback for every plain button. It shrinks by a few points rather
/// than by a percentage, so a small icon and a full-width card both feel
/// like the same finger pressed them.
struct RafePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .rafePressed(configuration.isPressed)
    }
}

extension ButtonStyle where Self == RafePressStyle {
    static var rafePress: RafePressStyle { RafePressStyle() }
}

private struct RafePressEffect: ViewModifier {
    let isPressed: Bool
    let dims: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shrinks = isPressed && !reduceMotion
        content
            .visualEffect { effect, proxy in
                effect.scaleEffect(shrinks ? Self.scale(for: proxy.size) : 1)
            }
            .opacity(isPressed && dims ? 0.86 : 1)
            // Down fast, back with a little life.
            .animation(
                isPressed
                    ? Animation.spring(response: 0.16, dampingFraction: 0.9)
                    : Animation.spring(response: 0.34, dampingFraction: 0.62),
                value: isPressed
            )
    }

    nonisolated static func scale(for size: CGSize) -> CGFloat {
        let side = max(size.width, size.height, 1)
        return min(max(1 - 7 / side, 0.88), 0.985)
    }
}

extension View {
    /// `dims: false` for Liquid Glass, which must stay fully opaque to
    /// render as glass.
    func rafePressed(_ isPressed: Bool, dims: Bool = true) -> some View {
        modifier(RafePressEffect(isPressed: isPressed, dims: dims))
    }
}

// MARK: - Arriving on a tab

/// 0 = just set off, 1 = in place.
private struct RafeSettling {
    var settled = 1.0
}

/// The page a tab opens settles into place instead of being swapped in.
/// Runs on the finished page as one layer; the page itself is not redrawn.
private struct RafeTabArrival: ViewModifier {
    let isActive: Bool
    @State private var arrivals = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: RafeSettling(), trigger: arrivals) { page, value in
                page
                    .scaleEffect(0.982 + 0.018 * value.settled)
                    .opacity(0.25 + 0.75 * value.settled)
            } keyframes: { _ in
                KeyframeTrack(\.settled) {
                    MoveKeyframe(0.0)
                    SpringKeyframe(1.0, duration: 0.34, spring: .smooth(duration: 0.3))
                    // Ends on exactly 1, so the page is not left as a layer.
                    LinearKeyframe(1.0, duration: 0.03)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .onChange(of: isActive) { _, active in
                guard active, !reduceMotion else { return }
                // The tab itself switches with animations off; this doesn't.
                withTransaction(Transaction()) { arrivals += 1 }
            }
    }
}

// MARK: - Moving between days

/// Home's cards slide in from the side of the day she picked: an earlier
/// day from one side, a later day from the other.
private struct RafeDaySlide: ViewModifier {
    let day: Int
    @State private var slides = 0
    @State private var direction: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let distance = 26 * direction
        content
            .keyframeAnimator(initialValue: RafeSettling(), trigger: slides) { cards, value in
                cards
                    .offset(x: distance * (1 - value.settled))
                    .opacity(0.2 + 0.8 * value.settled)
            } keyframes: { _ in
                KeyframeTrack(\.settled) {
                    MoveKeyframe(0.0)
                    SpringKeyframe(1.0, duration: 0.42, spring: .smooth(duration: 0.36))
                    LinearKeyframe(1.0, duration: 0.03)
                }
            }
            .onChange(of: day) { old, new in
                guard !reduceMotion else { return }
                direction = new > old ? 1 : -1
                slides += 1
            }
    }
}

extension View {
    func rafeTabArrival(isActive: Bool) -> some View {
        modifier(RafeTabArrival(isActive: isActive))
    }

    func rafeDaySlide(day: Int) -> some View {
        modifier(RafeDaySlide(day: day))
    }
}

// MARK: - Growing from the Add button

/// Add meal grows out of the + button and folds back into it. The switch
/// lives in Diagnostics, to compare with the ordinary sheet.
enum RafeSheetGrowth {
    static let key = "rafe.motion.addMealGrows"
    static let addMealID = "rafe.addMeal"
}

extension View {
    /// Marks the button a sheet grows from.
    @ViewBuilder
    func rafeGrowthSource(in namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedTransitionSource(id: RafeSheetGrowth.addMealID, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            }
        } else {
            self
        }
    }

    /// Put on the sheet's content.
    @ViewBuilder
    func rafeGrows(from namespace: Namespace.ID, enabled: Bool) -> some View {
        if enabled {
            navigationTransition(.zoom(sourceID: RafeSheetGrowth.addMealID, in: namespace))
        } else {
            self
        }
    }
}

// MARK: - Covered by a sheet

private struct RafeIsCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while Add meal or Talk covers the page.
    var rafeIsCovered: Bool {
        get { self[RafeIsCoveredKey.self] }
        set { self[RafeIsCoveredKey.self] = newValue }
    }
}

/// Holds a value still while a sheet covers the page, then lets it move just
/// after the sheet starts to leave. A meal logged in Add meal then fills the
/// ring in front of her, not behind the sheet.
struct RafeLandingValue<Value: Equatable, Content: View>: View {
    let value: Value
    let animation: Animation?
    @ViewBuilder let content: (Value) -> Content

    @Environment(\.rafeIsCovered) private var isCovered
    @State private var shown: Value?

    var body: some View {
        content(shown ?? value)
            .onAppear { if shown == nil { shown = value } }
            .onChange(of: value) { _, new in
                guard !isCovered else { return }
                withAnimation(animation) { shown = new }
            }
            .task(id: isCovered) {
                guard !isCovered else { return }
                try? await Task.sleep(for: .milliseconds(320))
                guard !Task.isCancelled, shown != value else { return }
                withAnimation(animation) { shown = value }
            }
    }
}
