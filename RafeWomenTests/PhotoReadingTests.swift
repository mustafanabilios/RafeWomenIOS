//
//  PhotoReadingTests.swift
//  RafeWomen
//
//  A photo is read while the answer is still being written.
//

import Foundation
import Testing
import UIKit
@testable import RafeWomen

private struct Lost: Error {}

private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var lists: [[String]] = []

    func note(_ foods: [FoodItem]) { lock.withLock { lists.append(foods.map(\.name)) } }
    var all: [[String]] { lock.withLock { lists } }
}

private actor Turns {
    private(set) var names: [String] = []
    func note(_ name: String) { names.append(name) }
}

extension OneAtATime {
@Suite(.serialized)
struct PhotoReadingTests {

    /// She has agreed, and has all of this week's free photos left.
    init() {
        AIConsent.granted = true
        UserDefaults.standard.removeObject(forKey: "rafe.analysis.weekly-model-successes.v1")
    }

    // MARK: Half an answer

    @Test func onlyWholeFoodsAreTaken() {
        let half = #"{"items": [{"n": "rice", "q": "1 cup", "k": 200, "p": 4, "c": 44, "f": 0}, {"n": "sal"#
        #expect(FoodsInProgress.entries(in: half).count == 1)
        #expect(FoodsInProgress.entries(in: half + #"mon", "q": "150 g", "k": 310"#).count == 1)
        #expect(FoodsInProgress.entries(in: half + #"mon", "k": 310}"#).count == 2)
    }

    @Test func bracesInsideANameAreJustLetters() {
        let odd = #"{"items": [{"n": "a \"big\" {plate} ]", "k": 10}, {"n": "tea", "k": 2}], "name": "x"}"#
        let entries = FoodsInProgress.entries(in: odd)
        #expect(entries.count == 2)
        #expect(entries.first?["n"] as? String == "a \"big\" {plate} ]")
    }

    @Test func nothingBeforeTheListStarts() {
        #expect(FoodsInProgress.entries(in: "").isEmpty)
        #expect(FoodsInProgress.entries(in: #"{"name": "lunch", "items""#).isEmpty)
        #expect(FoodsInProgress.entries(in: #"{"items": []}"#).isEmpty)
    }

    private func piece(_ text: String, finish: String? = nil) throws -> Data {
        var candidate: [String: Any] = ["content": ["parts": [["text": text]]]]
        if let finish { candidate["finishReason"] = finish }
        return try JSONSerialization.data(withJSONObject: ["candidates": [candidate]])
    }

    @Test func aReplyInPiecesHandsOnEachFoodOnce() throws {
        var reply = StreamedReply()
        let nothing = reply.take(try piece(#"{"items":[{"n":"rice","q":"1 cup","k":200,"#))
        #expect(nothing == nil)
        let first = reply.take(try piece(#""p":4,"c":44,"f":0}"#))
        #expect(first?.map(\.name) == ["rice"])
        #expect(first?.first?.calories == 200)
        let second = reply.take(try piece(#",{"n":"salmon","q":"150 g","k":310,"p":30,"c":0,"f":20}"#))
        #expect(second?.count == 2)
        // The end of the text closes a brace, but brings no new food.
        let nothingNew = reply.take(try piece(#"],"name":"lunch","note":"","conf":0.8}"#, finish: "STOP"))
        #expect(nothingNew == nil)
        #expect(reply.text.hasSuffix("}"))
        let whole = try JSONSerialization.jsonObject(with: reply.whole) as? [String: Any]
        let candidate = (whole?["candidates"] as? [[String: Any]])?.first
        #expect(candidate?["finishReason"] as? String == "STOP")
    }

    @Test func onlyTheOneWhoSpokeFirstIsHeard() {
        let heard = Heard()
        let floor = ReadingFloor { heard.note($0) }
        let one = UUID(), two = UUID()
        func food(_ name: String) -> FoodItem {
            FoodItem(name: name, calories: 1, proteinGrams: 0, carbohydrateGrams: 0, fatGrams: 0)
        }
        #expect(!floor.isTaken)
        floor.say([food("rice")], as: one)
        floor.say([food("chicken")], as: two)
        #expect(floor.isTaken)
        #expect(heard.all == [["rice"]])
        floor.leave(two)
        #expect(floor.isTaken)
        floor.leave(one)
        floor.say([food("chicken")], as: two)
        #expect(heard.all == [["rice"], ["chicken"]])
    }

    // MARK: Asking

    @Test func whoIsAlreadyTalkingGetsMoreTime() async throws {
        let turns = Turns()
        let answer = try await HedgedRace.run(
            ["talking", "next"], headStart: 2, deadline: 30, isUnderway: { true }
        ) { name in
            await turns.note(name)
            try await Task.sleep(for: .seconds(name == "talking" ? 2.6 : 0))
            return name
        }
        #expect(answer == "talking")
        #expect(await turns.names == ["talking"])
    }

    @Test func whoStopsTalkingIsOvertaken() async throws {
        let answer = try await HedgedRace.run(
            ["stuck", "next"], headStart: 0.1, deadline: 20, isUnderway: { true }
        ) { name in
            if name == "stuck" { try await Task.sleep(for: .seconds(15)) }
            return name
        }
        #expect(answer == "next")
    }

    @Test func noFoodIsAnAnswerSoNobodyElseIsAsked() async {
        let turns = Turns()
        do {
            _ = try await HedgedRace.run(
                ["a", "b"], headStart: 5, deadline: 20, isFinal: { $0 is NoFoodFound }
            ) { (name: String) -> String in
                await turns.note(name)
                throw NoFoodFound()
            }
            Issue.record("it should have said there is no food")
        } catch {
            #expect(error is NoFoodFound)
        }
        #expect(await turns.names == ["a"])
    }

    // MARK: Through the app

    private struct Reader: AIService {
        var isBusyHour: Bool { false }
        var foods: [FoodItem] = []
        func analyzeMealText(_ text: String) async throws -> MealAnalysisResult { throw NoFoodFound() }
        func analyzeMealImage(_ imageData: Data) async throws -> MealAnalysisResult { throw Lost() }
        func analyzeMealImage(_ imageData: Data, onFoods: @escaping FoodsSoFar) async throws -> MealAnalysisResult {
            guard !foods.isEmpty else { throw NoFoodFound() }
            for count in 1...foods.count { onFoods(Array(foods.prefix(count))) }
            return MealAnalysisResult(
                title: "Lunch", calories: 510, proteinGrams: 34, carbohydrateGrams: 44, fatGrams: 20,
                summary: "", status: .analyzed, items: foods, confidence: 0.2, isModelGenerated: false
            )
        }
        func prepareForAnalysis() {}
    }

    /// Another picture every time, so no answer is remembered from the last run.
    private func picture(_ width: CGFloat = 3000, _ height: CGFloat = 4000) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: width, height: height)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(hue: .random(in: 0...1), saturation: 0.7, brightness: 0.8, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return try #require(image.jpegData(compressionQuality: 0.8))
    }

    @Test func theFoodsReachThePageOneAfterTheOther() async throws {
        let heard = Heard()
        let rice = FoodItem(name: "rice", calories: 200, proteinGrams: 4, carbohydrateGrams: 44, fatGrams: 0)
        let salmon = FoodItem(name: "salmon", calories: 310, proteinGrams: 30, carbohydrateGrams: 0, fatGrams: 20)
        let pipeline = AnalysisPipeline(modelService: Reader(foods: [rice, salmon]))
        let result = try await pipeline.analyzeMealImage(try picture(), onFoods: { heard.note($0) })
        #expect(heard.all == [["rice"], ["rice", "salmon"]])
        #expect(result.calories == 510)
    }

    @Test func aPhotoWithoutFoodSaysSo() async throws {
        do {
            _ = try await AnalysisPipeline(modelService: Reader()).analyzeMealImage(try picture())
            Issue.record("it should have said there is no food")
        } catch {
            #expect((error as? NoFoodFound)?.isPhoto == true, "it said: \(error)")
        }
    }

    @Test func wordsThatAreNoFoodAreNotCalledAPhoto() async {
        do {
            _ = try await AnalysisPipeline(modelService: Reader()).analyzeMealText(
                "qwrtz \(UUID().uuidString)", options: AnalysisOptions(countsTowardWeeklyLimit: false)
            )
            Issue.record("it should have said there is no food")
        } catch {
            #expect((error as? NoFoodFound)?.isPhoto == false, "it said: \(error)")
        }
    }

    @Test func aBigPhotoIsMadeSmallAndKeepsItsShape() throws {
        let small = try #require(MealImageNormalizer.normalize(try picture()))
        let image = try #require(UIImage(data: small))
        #expect(max(image.size.width, image.size.height) * image.scale == 768)
        #expect(abs(image.size.width / image.size.height - 0.75) < 0.01)
        #expect(small.count <= 300_000)
    }
}
}
