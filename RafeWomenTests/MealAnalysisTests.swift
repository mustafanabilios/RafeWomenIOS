//
//  MealAnalysisTests.swift
//  RafeWomen
//
//  How a meal is asked about, and what she gets when nobody answers.
//

import Foundation
import Testing
@testable import RafeWomen

private struct Silent: Error {}

private actor Asked {
    private(set) var names: [String] = []
    func note(_ name: String) { names.append(name) }
}

extension OneAtATime {
@Suite(.serialized)
struct MealAnalysisTests {

    init() { AIConsent.granted = true }

    // MARK: Asking

    @Test func aQuickAnswerAsksOnlyOne() async throws {
        let asked = Asked()
        let answer = try await HedgedRace.run(["a", "b"], headStart: 5, deadline: 20) { name in
            await asked.note(name)
            return name
        }
        #expect(answer == "a")
        #expect(await asked.names == ["a"])
    }

    @Test func aSilentOneIsOvertaken() async throws {
        let started = Date()
        let answer = try await HedgedRace.run(["slow", "quick"], headStart: 0.1, deadline: 20) { name in
            if name == "slow" { try await Task.sleep(for: .seconds(15)) }
            return name
        }
        #expect(answer == "quick")
        #expect(Date().timeIntervalSince(started) < 8)
    }

    @Test func aRefusalMovesOnAtOnce() async throws {
        let started = Date()
        let answer = try await HedgedRace.run(["no", "yes"], headStart: 15, deadline: 30) { name in
            if name == "no" { throw Silent() }
            return name
        }
        #expect(answer == "yes")
        #expect(Date().timeIntervalSince(started) < 8)
    }

    @Test func whenNobodyAnswersEveryReasonIsKept() async {
        do {
            _ = try await HedgedRace.run(["a", "b"], headStart: 5, deadline: 20) { (_: String) -> String in
                throw Silent()
            }
            Issue.record("it should have failed")
        } catch let failure as HedgedRaceFailure {
            #expect(failure.errors.count == 2)
            #expect(!failure.ranOutOfTime)
        } catch {
            Issue.record("another error: \(error)")
        }
    }

    @Test func theDeadlineHolds() async {
        do {
            _ = try await HedgedRace.run(["a"], headStart: 5, deadline: 0.2) { (_: String) -> String in
                try await Task.sleep(for: .seconds(15))
                return "late"
            }
            Issue.record("it should have run out of time")
        } catch {
            #expect((error as? HedgedRaceFailure)?.ranOutOfTime == true)
        }
    }

    // MARK: Reading the answer

    @Test func everyFoodKeepsItsOwnNumbers() {
        let foods = GeminiAIService.foods(from: [
            ["n": "salmon", "q": "150 g", "k": 312, "p": 30, "c": 0, "f": 20.2],
            ["n": "rice", "q": "0.5 cup", "k": 0, "p": 2, "c": 22, "f": 0],
            ["n": " ", "q": "1", "k": 50, "p": 1, "c": 1, "f": 1],
        ])
        #expect(foods.count == 2)
        #expect(foods[0].carbohydrateGrams == 0)
        #expect(foods[0].fatGrams == 20)
        #expect(foods[1].portionDescription == "½ cup")
        // No calories given: counted from its parts.
        #expect(foods[1].calories == 96)
    }

    // MARK: When nobody answers

    private struct Broken: AIService {
        var isBusyHour: Bool { false }
        let error: any Error
        func analyzeMealText(_ text: String) async throws -> MealAnalysisResult { throw error }
        func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult { throw error }
        func prepareForAnalysis() {}
    }

    @Test func unknownFoodNeverGetsAnInventedNumber() async {
        let pipeline = AnalysisPipeline(modelService: Broken(error: URLError(.notConnectedToInternet)))
        do {
            _ = try await pipeline.analyzeMealText("zorblax fritters \(UUID().uuidString)",
                                                   options: AnalysisOptions(countsTowardWeeklyLimit: false))
            Issue.record("it should have said so")
        } catch {
            #expect((error as? AnalysisUnavailable)?.reason == .offline)
        }
    }

    @Test func knownFoodComesBackAsAGuessAndSaysSo() async throws {
        let pipeline = AnalysisPipeline(modelService: Broken(error: URLError(.timedOut)))
        let result = try await pipeline.analyzeMealText("150 g white rice with zorblax",
                                                        options: AnalysisOptions(countsTowardWeeklyLimit: false))
        #expect(result.isRoughGuess == true)
        #expect(result.items.first?.name == "white rice")
        #expect(MealDraft(analysis: result, source: .text).isRoughGuess)
    }

    @Test func theReasonIsTheMostTellingOne() {
        func failure(_ status: Int) -> any Error {
            GeminiAIService.GeminiHTTPFailure(message: "", modelName: "m", httpStatus: status,
                                              latencyMilliseconds: 1, rawBody: "")
        }
        #expect(AnalysisUnavailable(HedgedRaceFailure(errors: [failure(403), failure(403)])).reason == .refused)
        #expect(AnalysisUnavailable(HedgedRaceFailure(errors: [failure(404), failure(503)])).reason == .busy)
        #expect(AnalysisUnavailable(HedgedRaceFailure(errors: [failure(200)])).reason == .unreadable)
        #expect(AnalysisUnavailable(HedgedRaceFailure(errors: [], ranOutOfTime: true)).reason == .slow)
        #expect(AnalysisUnavailable(URLError(.notConnectedToInternet)).reason == .offline)
    }
}
}
