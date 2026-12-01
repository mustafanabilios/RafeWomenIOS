//
//  PosterMotion.swift
//  RafeWomen
//
//  Pure motion curves transcribed from the CSS keyframes in
//  docs/InsightsDeck/Design/InsightsDeck.dc.html (lines 27-51).
//

import CoreGraphics
import Foundation

enum PosterMotion {
    struct RiseFrame: Equatable {
        let offsetY: CGFloat
        let rotation: Double
        let opacity: Double
    }

    struct PulseFrame: Equatable {
        let scale: CGFloat
        let opacity: Double
    }

    static func phase(time: TimeInterval, delay: TimeInterval = 0, duration: TimeInterval) -> Double {
        guard time.isFinite, delay.isFinite, duration.isFinite, duration > 0 else { return 0 }
        let shifted = time - delay
        guard shifted.isFinite else { return 0 }
        let remainder = shifted.truncatingRemainder(dividingBy: duration)
        guard remainder.isFinite else { return 0 }
        let wrapped = remainder < 0 ? remainder + duration : remainder
        return clamp01(wrapped / duration)
    }

    static func breatheScale(time: TimeInterval, delay: TimeInterval = 0) -> CGFloat {
        CGFloat(1 + 0.07 * pingPong(time: time, delay: delay, duration: 6))
    }

    static func floatY(time: TimeInterval, delay: TimeInterval = 0) -> CGFloat {
        CGFloat(-9 * pingPong(time: time, delay: delay, duration: 6))
    }

    static func drift1(time: TimeInterval) -> CGSize {
        let value = pingPong(time: time, duration: 9)
        return CGSize(width: CGFloat(9 * value), height: CGFloat(-12 * value))
    }

    static func drift2(time: TimeInterval) -> CGSize {
        let value = pingPong(time: time, duration: 11)
        return CGSize(width: CGFloat(-11 * value), height: CGFloat(8 * value))
    }

    static func drift3(time: TimeInterval) -> CGSize {
        let value = pingPong(time: time, duration: 10)
        return CGSize(width: CGFloat(6 * value), height: CGFloat(13 * value))
    }

    static func swayDegrees(time: TimeInterval, delay: TimeInterval = 0) -> Double {
        -3.5 + 7 * pingPong(time: time, delay: delay, duration: 5.5)
    }

    static func spinDegrees(time: TimeInterval, duration: TimeInterval = 70, reversed: Bool = false) -> Double {
        let angle = 360 * phase(time: time, duration: duration)
        return reversed ? -angle : angle
    }

    static func twinkleOpacity(time: TimeInterval, delay: TimeInterval = 0, duration: TimeInterval = 3.4) -> Double {
        0.2 + 0.8 * pingPong(time: time, delay: delay, duration: duration)
    }

    static func riseFrame(time: TimeInterval, delay: TimeInterval = 0, duration: TimeInterval = 7) -> RiseFrame {
        let progress = phase(time: time, delay: delay, duration: duration)
        let eased = cubicBezier(progress, x1: 0.42, y1: 0, x2: 1, y2: 1)
        let opacity: Double
        if progress <= 0.15 {
            let segment = progress / 0.15
            opacity = 0.95 * cubicBezier(segment, x1: 0.42, y1: 0, x2: 1, y2: 1)
        } else {
            let segment = (progress - 0.15) / 0.85
            opacity = 0.95 * (1 - cubicBezier(segment, x1: 0.42, y1: 0, x2: 1, y2: 1))
        }
        return RiseFrame(
            offsetY: CGFloat(-130 * eased),
            rotation: 60 * eased,
            opacity: clamp01(opacity)
        )
    }

    static func pulseFrame(time: TimeInterval, delay: TimeInterval = 0) -> PulseFrame {
        let progress = phase(time: time, delay: delay, duration: 2.4)
        let eased = cubicBezier(progress, x1: 0, y1: 0, x2: 0.58, y2: 1)
        return PulseFrame(
            scale: CGFloat(0.7 + (2.4 - 0.7) * eased),
            opacity: clamp01(0.8 * (1 - eased))
        )
    }

    private static func pingPong(
        time: TimeInterval,
        delay: TimeInterval = 0,
        duration: TimeInterval
    ) -> Double {
        let value = phase(time: time, delay: delay, duration: duration)
        if value <= 0.5 {
            return cubicBezier(value * 2, x1: 0.42, y1: 0, x2: 0.58, y2: 1)
        }
        return 1 - cubicBezier((value - 0.5) * 2, x1: 0.42, y1: 0, x2: 0.58, y2: 1)
    }

    private static func cubicBezier(_ x: Double, x1: Double, y1: Double, x2: Double, y2: Double) -> Double {
        guard x.isFinite, x1.isFinite, y1.isFinite, x2.isFinite, y2.isFinite else { return 0 }
        let target = clamp01(x)
        var low = 0.0
        var high = 1.0
        var t = target
        for _ in 0..<16 {
            let currentX = cubic(t, 0, x1, x2, 1)
            let error = currentX - target
            if abs(error) < 0.000_001 { break }
            if error < 0 { low = t } else { high = t }
            let derivative = cubicDerivative(t, 0, x1, x2, 1)
            let candidate = derivative > 0.000_001 ? t - error / derivative : .nan
            t = candidate.isFinite && candidate > low && candidate < high ? candidate : (low + high) / 2
        }
        return clamp01(cubic(t, 0, y1, y2, 1))
    }

    private static func cubic(_ t: Double, _ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double) -> Double {
        let inverse = 1 - t
        return inverse * inverse * inverse * p0
            + 3 * inverse * inverse * t * p1
            + 3 * inverse * t * t * p2
            + t * t * t * p3
    }

    private static func cubicDerivative(_ t: Double, _ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double) -> Double {
        let inverse = 1 - t
        return 3 * inverse * inverse * (p1 - p0)
            + 6 * inverse * t * (p2 - p1)
            + 3 * t * t * (p3 - p2)
    }

    private static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}
