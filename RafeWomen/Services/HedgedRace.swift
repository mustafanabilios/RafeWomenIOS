//
//  HedgedRace.swift
//  RafeWomen
//
//  Asks one after the other without waiting in line: the first is asked
//  alone, and when it stays silent for a moment the next is asked as well.
//  The first good answer wins and the rest are let go. On a good line it
//  costs one request; on a bad one she doesn't pay for every timeout in turn.
//

import Foundation

/// Nobody answered. Every reason, in the order they came.
struct HedgedRaceFailure: Error {
    let errors: [any Error]
    var ranOutOfTime = false
}

private enum HedgedEvent<Output: Sendable>: Sendable {
    case answer(Output)
    case failure(any Error)
    /// The runner that started as number `turn` has had its head start.
    case silence(turn: Int)
    case timeUp
}

enum HedgedRace {
    /// - Parameters:
    ///   - isUnderway: true once a runner is already saying something. It gets one
    ///     head start more to finish before the next is asked.
    ///   - isFinal: a failure that is an answer in itself; nobody else is asked.
    static func run<Candidate: Sendable, Output: Sendable>(
        _ candidates: [Candidate],
        headStart: TimeInterval,
        deadline: TimeInterval,
        isUnderway: @escaping @Sendable () -> Bool = { false },
        isFinal: @escaping @Sendable (any Error) -> Bool = { _ in false },
        work: @escaping @Sendable (Candidate) async throws -> Output
    ) async throws -> Output {
        try await withThrowingTaskGroup(of: HedgedEvent<Output>.self) { group in
            group.addTask {
                try await Task.sleep(for: .seconds(deadline))
                return .timeUp
            }
            var next = 0
            var running = 0
            var errors: [any Error] = []
            var startsNext = true
            var waitedOnceMoreFor: Int?

            while true {
                if startsNext, next < candidates.count {
                    let candidate = candidates[next]
                    let turn = next
                    next += 1
                    running += 1
                    group.addTask {
                        do {
                            return .answer(try await work(candidate))
                        } catch {
                            return .failure(error)
                        }
                    }
                    if next < candidates.count {
                        group.addTask {
                            try await Task.sleep(for: .seconds(headStart))
                            return .silence(turn: turn)
                        }
                    }
                }
                startsNext = false

                guard running > 0, let event = try await group.next() else { break }
                switch event {
                case .answer(let output):
                    group.cancelAll()
                    return output
                case .failure(let error):
                    if isFinal(error) {
                        group.cancelAll()
                        throw error
                    }
                    running -= 1
                    errors.append(error)
                    startsNext = true
                case .silence(let turn):
                    // Only the newest one's silence counts.
                    guard turn == next - 1 else { continue }
                    if isUnderway(), waitedOnceMoreFor != turn {
                        waitedOnceMoreFor = turn
                        group.addTask {
                            try await Task.sleep(for: .seconds(headStart))
                            return .silence(turn: turn)
                        }
                    } else {
                        startsNext = true
                    }
                case .timeUp:
                    group.cancelAll()
                    throw HedgedRaceFailure(errors: errors, ranOutOfTime: true)
                }
            }
            group.cancelAll()
            try Task.checkCancellation()
            throw HedgedRaceFailure(errors: errors)
        }
    }
}
