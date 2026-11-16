//
//  BarcodeRateLimiter.swift
//  RafeWomen
//
//  Client-side politeness for the lookup sources: a token bucket for
//  Open Food Facts (its limits are per IP and over-use leads to a ban),
//  a per-source circuit breaker honoring Retry-After, and jittered
//  exponential backoff for transient retries.
//

import Foundation

enum BarcodeSourceRateClass: Sendable, Hashable {
    case openFoodFacts
    case usda

    /// Breaker open-duration for repeated failures.
    var breakerCooldown: Duration {
        switch self {
        case .openFoodFacts: return .seconds(30)
        case .usda: return .seconds(60 * 60) // USDA 429 blocks the key 1h.
        }
    }
}

/// Thrown by `acquire` when a source is currently unavailable.
struct BarcodeSourceUnavailable: Error, Sendable {
    let source: BarcodeSourceRateClass
    let retryAfter: Duration?
}

actor BarcodeRateLimiter {

    // Token bucket configuration for OFF: 12 req/min with burst 3.
    private let bucketCapacity: Double = 3
    private let refillPerSecond: Double = 12.0 / 60.0
    private var tokens = 3.0
    private var lastRefill = Date()

    // Circuit breakers per source.
    private struct Breaker {
        var failureCount = 0
        var openedAt: Date?
        var retryAfter: Date?
        var isOpen: Bool {
            (openedAt.map { Date() < $0.addingTimeInterval(30) } ?? false)
                || (retryAfter.map { Date() < $0 } ?? false)
        }
    }
    private var breakers: [BarcodeSourceRateClass: Breaker] = [:]
    private var breakerCooldowns: [BarcodeSourceRateClass: TimeInterval] = [
        .openFoodFacts: 30,
        .usda: 3600,
    ]

    // MARK: - Acquire

    /// Waits for a token, bounded, then verifies the breaker is closed.
    func acquire(_ source: BarcodeSourceRateClass) async throws {
        guard await isAvailable(source) else {
            throw BarcodeSourceUnavailable(source: source, retryAfter: nil)
        }
        if source == .openFoodFacts {
            try await acquireToken()
        }
    }

    private func isAvailable(_ source: BarcodeSourceRateClass) async -> Bool {
        guard var breaker = breakers[source] else { return true }
        if breaker.isOpen {
            return false
        }
        breaker.openedAt = nil
        breaker.retryAfter = nil
        breakers[source] = breaker
        return true
    }

    private func acquireToken() async throws {
        // Never make a scan wait longer than about two seconds: past that
        // the user is better served by the "try again" card.
        let deadline = Date().addingTimeInterval(2)
        while true {
            refill()
            if tokens >= 1 {
                tokens -= 1
                return
            }
            if Date() >= deadline {
                throw BarcodeSourceUnavailable(source: .openFoodFacts, retryAfter: nil)
            }
            let wait = max(0.1, (1 - tokens) / refillPerSecond)
            try await Task.sleep(for: .seconds(min(wait, 1)))
        }
    }

    private func refill() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastRefill)
        tokens = min(bucketCapacity, tokens + elapsed * refillPerSecond)
        lastRefill = now
    }

    // MARK: - Result recording

    func recordResult(
        _ source: BarcodeSourceRateClass,
        statusCode: Int?,
        retryAfterSeconds: Double?
    ) {
        switch statusCode {
        case .some(200...299):
            breakers[source] = Breaker()
        case .some(503) where source == .openFoodFacts, .some(429):
            var breaker = breakers[source] ?? Breaker()
            breaker.failureCount += 1
            if let retryAfterSeconds {
                breaker.retryAfter = Date().addingTimeInterval(retryAfterSeconds)
            }
            if breaker.failureCount >= 3 {
                breaker.openedAt = Date()
                breaker.failureCount = 0
            }
            breakers[source] = breaker
        case .none:
            // Timeouts and transport errors also feed the breaker.
            var breaker = breakers[source] ?? Breaker()
            breaker.failureCount += 1
            if breaker.failureCount >= 3 {
                breaker.openedAt = Date()
                breaker.failureCount = 0
            }
            breakers[source] = breaker
        default:
            break
        }
    }

    // MARK: - Backoff

    /// Jittered exponential backoff for transient retries.
    nonisolated static func backoffDelay(forAttempt attempt: Int) -> Duration {
        let base = pow(2.0, Double(attempt)) // 1s, 2s, 4s…
        let jitter = Double.random(in: 0...0.5)
        return .seconds(min(base + jitter, 5))
    }
}
