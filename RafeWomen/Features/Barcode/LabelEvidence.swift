//
//  LabelEvidence.swift
//  RafeWomen
//
//  Several looks at the same label, kept together. One look misses a line or
//  reads an 8 as a 3; the next one doesn't. What two looks agree on, and what
//  adds up, is believed. Pure, so it is tested without a camera.
//

import Foundation

struct LabelEvidence {
    enum Field: String, CaseIterable, Identifiable {
        case kcal, protein, carbs, fat

        var id: String { rawValue }

        func value(in label: ParsedNutritionLabel) -> Double? {
            switch self {
            case .kcal: label.kcal
            case .protein: label.protein
            case .carbs: label.carbs
            case .fat: label.fat
            }
        }
    }

    /// Everything looked at, readable or not.
    private(set) var looks = 0
    /// The last few looks that found something.
    private var readings: [ParsedNutritionLabel] = []
    private static let kept = 14

    mutating func add(_ reading: ParsedNutritionLabel) {
        looks += 1
        guard !reading.isEmpty else { return }
        readings.append(reading)
        if readings.count > Self.kept { readings.removeFirst() }
    }

    var hasNumbers: Bool { !readings.isEmpty }

    // MARK: - What is shown while she aims

    /// The amount most looks agree the numbers are for.
    private var amount: (basis: ParsedNutritionLabel.Basis, isGuessed: Bool) {
        let sure = readings.filter { !$0.isBasisGuessed }
        let counted = sure.isEmpty ? readings : sure
        let hundred = counted.filter { $0.basis == .per100g }.count
        return (hundred * 2 >= counted.count ? .per100g : .perServing, sure.isEmpty)
    }

    /// Looks that count the same amount: a serving's fat never joins 100 g's.
    private var comparable: [ParsedNutritionLabel] {
        let (basis, isGuessed) = amount
        return readings.filter { $0.basis == basis && ($0.isBasisGuessed == isGuessed || $0.basis == .per100g) }
    }

    /// The value read most often as printed; the newest wins a tie.
    private func read(_ field: Field) -> (value: Double, times: Int)? {
        var times: [Double: (count: Int, last: Int)] = [:]
        for (index, label) in comparable.enumerated() where !label.lowConfidence.contains(field.rawValue) {
            guard let value = field.value(in: label) else { continue }
            times[value, default: (0, 0)].count += 1
            times[value]?.last = index
        }
        return times.max { ($0.value.count, $0.value.last) < ($1.value.count, $1.value.last) }
            .map { ($0.key, $0.value.count) }
    }

    /// For the little line under the frame.
    func seen(_ field: Field) -> Double? { read(field)?.value }

    private var servingGrams: Double? {
        var times: [Double: Int] = [:]
        for grams in readings.compactMap(\.servingGrams) { times[grams, default: 0] += 1 }
        return times.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key
    }

    /// What still has to come into the picture.
    var missing: [Field] { Field.allCases.filter { seen($0) == nil } }
    var needsServing: Bool { missing.isEmpty && amount.basis == .perServing && servingGrams == nil }

    // MARK: - What is believed

    /// Good enough to show without being asked: two looks agree and the sum
    /// closes. A number worked out from the calories waits for a few more
    /// looks, in case the line itself comes into view.
    var settled: ParsedNutritionLabel? {
        guard let best, best.isComplete else { return nil }
        let times = Field.allCases.map { read($0)?.times ?? 0 }.min() ?? 0
        if best.addsUp, !best.isBasisGuessed, times >= 2 { return best }
        guard looks >= 12 else { return nil }
        let same = comparable.filter { label in
            Field.allCases.allSatisfy { abs(($0.value(in: label) ?? -1) - ($0.value(in: best) ?? -2)) < 0.05 }
        }.count
        return same >= 4 || (best.addsUp && times >= 2) ? best : nil
    }

    /// All looks together, or the best single one.
    var best: ParsedNutritionLabel? {
        guard !readings.isEmpty else { return nil }
        let grams = servingGrams
        // At equal worth the newest look wins.
        var candidates = readings.map { label in
            var label = label
            if label.servingGrams == nil { label.servingGrams = grams }
            return (label: label, worth: Self.worth(label))
        }
        if missing.isEmpty, let sample = comparable.last {
            var joined = sample
            joined.kcal = seen(.kcal)
            joined.protein = seen(.protein)
            joined.carbs = seen(.carbs)
            joined.fat = seen(.fat)
            joined.fiber = sample.fiber ?? comparable.compactMap(\.fiber).last
            joined.isBasisGuessed = amount.isGuessed
            joined.servingGrams = sample.servingGrams ?? grams
            joined.lowConfidence = []
            joined.workedOut = nil
            joined.addsUp = NutritionLabelParser.addsUp(joined)
            // Numbers that two looks share beat any single look. Numbers put
            // together from looks that never agreed are the last resort.
            let times = Field.allCases.map { read($0)?.times ?? 0 }.min() ?? 0
            candidates.append((joined, Self.worth(joined) + (times >= 2 ? 2 : -2)))
        }
        return candidates.enumerated().max { ($0.element.worth, $0.offset) < ($1.element.worth, $1.offset) }?.element.label
    }

    private static func worth(_ label: ParsedNutritionLabel) -> Int {
        var worth = 10 * Field.allCases.filter { $0.value(in: label) != nil }.count
        if label.addsUp { worth += 25 }
        if label.isComplete { worth += 5 }
        if label.isBasisGuessed { worth -= 3 }
        return worth - 4 * label.lowConfidence.count
    }
}
