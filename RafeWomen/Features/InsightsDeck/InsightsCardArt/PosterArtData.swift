//
//  PosterArtData.swift
//  RafeWomen
//
//  Deterministic points and counts ported from the generators in
//  docs/InsightsDeck/Design/InsightsDeck.dc.html (lines 1266, 1305-1340).
//

import Foundation
import SwiftUI

struct PosterStar: Equatable {
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let delay: TimeInterval
    let duration: TimeInterval
}

struct PosterGardenFlower: Equatable {
    let index: Int
    let x: CGFloat
    let y: CGFloat
    let scale: CGFloat
    let defaultColour: PosterFlowerColour
    let swayDelay: TimeInterval
}

enum PosterFlowerColour: Equatable {
    case petal
    case butter
    case aqua
    case mint
    case periwinkle

    var color: Color {
        switch self {
        case .petal: InsightsDeckPalette.gardenPetal
        case .butter: InsightsDeckPalette.gardenMoon
        case .aqua: InsightsDeckPalette.macrosAqua
        case .mint: InsightsDeckPalette.mintGlow
        case .periwinkle: InsightsDeckPalette.gardenPeriwinkle
        }
    }
}

struct PosterFirefly: Equatable {
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let delay: TimeInterval
}

struct PosterSeed: Equatable {
    let x: CGFloat
    let y: CGFloat
    let radiusX: CGFloat
    let radiusY: CGFloat
    let colour: PosterSeedColour
    let delay: TimeInterval
}

enum PosterSeedColour: Equatable {
    case moss
    case butter
    case periwinkle
    case white

    var color: Color {
        switch self {
        case .moss: InsightsDeckPalette.macrosMoss
        case .butter: InsightsDeckPalette.macrosButter
        case .periwinkle: InsightsDeckPalette.macrosPeriwinkle
        case .white: InsightsDeckPalette.posterWhite
        }
    }
}

struct PosterRisingPetal: Equatable {
    let x: CGFloat
    let y: CGFloat
    let colour: PosterPetalColour
    let delay: TimeInterval
    let duration: TimeInterval
}

struct PosterPetalMark: Equatable {
    let x: CGFloat
    let y: CGFloat
    let rotation: Double
}

enum PosterPetalColour: Equatable {
    case white
    case blush
    case butter

    var color: Color {
        switch self {
        case .white: InsightsDeckPalette.posterWhite
        case .blush: InsightsDeckPalette.weightHillOne
        case .butter: InsightsDeckPalette.summaryButter
        }
    }
}

enum PosterOrbitDotKind: Equatable {
    case past
    case future
    case today
    case completed
    case pending
}

enum PosterPhaseColour: Equatable {
    case menstrual
    case follicular
    case midCycle
    case luteal
    case aqua

    var color: Color {
        switch self {
        case .menstrual: InsightsDeckPalette.phaseMenstrual
        case .follicular: InsightsDeckPalette.phaseFollicular
        case .midCycle: InsightsDeckPalette.phaseMidCycle
        case .luteal: InsightsDeckPalette.phaseLuteal
        case .aqua: InsightsDeckPalette.rhythmAqua
        }
    }
}

struct PosterOrbitDot: Equatable {
    let x: CGFloat
    let y: CGFloat
    let day: Int
    let radius: CGFloat
    let kind: PosterOrbitDotKind
    let colour: PosterPhaseColour
}

enum PosterArtData {
    static let gardenStars: [PosterStar] = [
        PosterStar(x: 40, y: 70, radius: 1.3, delay: 0, duration: 3.4),
        PosterStar(x: 92, y: 130, radius: 1, delay: 0.8, duration: 3.4),
        PosterStar(x: 150, y: 58, radius: 1.4, delay: 1.6, duration: 3.4),
        PosterStar(x: 22, y: 180, radius: 1, delay: 2.2, duration: 3.4),
        PosterStar(x: 130, y: 190, radius: 1.2, delay: 1.1, duration: 3.4),
        PosterStar(x: 300, y: 190, radius: 1.1, delay: 0.3, duration: 3.4)
    ]

    static let summaryPetals: [PosterPetalMark] = (0..<5).map { index in
        let degrees = Double(index) * 72
        let radians = degrees * .pi / 180
        return PosterPetalMark(
            x: CGFloat(6 * sin(radians)),
            y: CGFloat(-6 * cos(radians)),
            rotation: degrees
        )
    }

    static let gardenPetals: [PosterPetalMark] = (0..<5).map { index in
        let degrees = Double(index) * 72
        let radians = degrees * .pi / 180
        return PosterPetalMark(
            x: CGFloat(5.2 * sin(radians)),
            y: CGFloat(-5.2 * cos(radians)),
            rotation: degrees
        )
    }

    static func rnd(_ n: Double) -> Double {
        guard n.isFinite else { return 0 }
        let angle = n * 91.7 + 17.3
        guard angle.isFinite else { return 0 }
        let value = sin(angle) * 43_758.5453
        guard value.isFinite else { return 0 }
        let fractional = value - floor(value)
        return fractional.isFinite ? min(max(fractional, 0), 1) : 0
    }

    static func rnd(_ n: Int) -> Double { rnd(Double(n)) }

    static let rhythmStars: [PosterStar] = (0..<26).map { index in
        let base = index * 3
        return PosterStar(
            x: CGFloat(jsRound(rnd(base + 1) * 380 - 40)),
            y: CGFloat(jsRound(rnd(base + 2) * 480 + 10)),
            radius: CGFloat(decimal(rnd(base + 3) * 1.2 + 0.7, places: 2)),
            delay: decimal(rnd(index + 40) * 3, places: 2),
            duration: decimal(2.6 + rnd(index + 70) * 2.4, places: 2)
        )
    }

    static let gardenFlowers: [PosterGardenFlower] = {
        let table: [(CGFloat, CGFloat, CGFloat, PosterFlowerColour)] = [
            (10, 420, 0.9, .petal), (48, 455, 1.15, .butter), (82, 402, 0.8, .aqua),
            (118, 470, 1.3, .petal), (150, 418, 0.95, .mint), (186, 486, 1.25, .butter),
            (214, 432, 1.0, .periwinkle), (246, 468, 1.2, .petal), (280, 414, 0.85, .aqua),
            (300, 484, 1.15, .butter), (34, 500, 1.3, .mint), (100, 440, 0.7, .periwinkle),
            (168, 452, 0.75, .aqua), (262, 438, 0.7, .mint)
        ]
        return table.enumerated().map { index, row in
            PosterGardenFlower(
                index: index,
                x: row.0,
                y: row.1,
                scale: row.2,
                defaultColour: row.3,
                swayDelay: decimal((Double(index) * 0.37).truncatingRemainder(dividingBy: 3), places: 2)
            )
        }
    }()

    static let gardenFireflies: [PosterFirefly] = (0..<9).map { index in
        PosterFirefly(
            x: CGFloat(jsRound(rnd(index + 200) * 340 - 20)),
            y: CGFloat(jsRound(300 + rnd(index + 300) * 130)),
            radius: CGFloat(decimal(1.2 + rnd(index + 400) * 1.4, places: 2)),
            delay: decimal(rnd(index + 500) * 3, places: 2)
        )
    }

    static let macroSeeds: [PosterSeed] = (0..<12).map { index in
        let colour: PosterSeedColour
        switch index % 4 {
        case 0: colour = .moss
        case 1: colour = .butter
        case 2: colour = .periwinkle
        default: colour = .white
        }
        return PosterSeed(
            x: CGFloat(jsRound(rnd(index + 600) * 330 - 10)),
            y: CGFloat(jsRound(40 + rnd(index + 700) * 470)),
            radiusX: CGFloat(decimal(2.5 + rnd(index + 800) * 3, places: 1)),
            radiusY: CGFloat(decimal(4 + rnd(index + 900) * 4, places: 1)),
            colour: colour,
            delay: decimal(rnd(index + 950) * 4, places: 2)
        )
    }

    static let weightPetals: [PosterRisingPetal] = (0..<9).map { index in
        let colour: PosterPetalColour
        switch index % 3 {
        case 0: colour = .white
        case 1: colour = .blush
        default: colour = .butter
        }
        return PosterRisingPetal(
            x: CGFloat(jsRound(90 + rnd(index + 1100) * 150)),
            y: CGFloat(jsRound(300 + rnd(index + 1200) * 200)),
            colour: colour,
            delay: decimal(Double(index) * 0.8, places: 1),
            duration: decimal(6 + rnd(index + 1300) * 3, places: 1)
        )
    }

    static func gardenFlowerCount(tendedDays: Int) -> Int {
        min(max(tendedDays, 3), 14)
    }

    static func gardenScale(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return 1 }
        return min(max(value, 0.5), 1.5)
    }

    static func macroOrbScale(index: Int, scales: [Double]) -> CGFloat {
        guard scales.indices.contains(index), scales[index].isFinite else { return 1 }
        return CGFloat(min(max(scales[index], 0.85), 1.15))
    }

    static func gardenColour(for flowerIndex: Int, newestFirst colours: [Color]) -> Color? {
        guard flowerIndex >= 0, !colours.isEmpty else { return nil }
        let sourceIndex = colours.count - 1 - flowerIndex
        guard colours.indices.contains(sourceIndex) else { return nil }
        return colours[sourceIndex]
    }

    static func rhythmDots(style: RhythmCardArtStyle, weekdayMarker: Int) -> [PosterOrbitDot] {
        switch style {
        case .cycle(let states):
            let count = states.isEmpty ? 28 : min(max(states.count, 1), 60)
            return (0..<count).map { index in
                let day = index + 1
                let state: RhythmCycleDotState? = states.indices.contains(index) ? states[index] : nil
                let kind: PosterOrbitDotKind
                if let state {
                    switch state {
                    case .today: kind = .today
                    case .future: kind = .future
                    case .passed, .period: kind = .past
                    }
                } else {
                    kind = .pending
                }
                return orbitDot(day: day, count: count, kind: kind, colour: phaseColour(day: day))
            }
        case .pregnancy(let week):
            let selected = week.map { min(max($0, 1), 40) }
            return (1...40).map { day in
                let kind: PosterOrbitDotKind
                if let selected {
                    kind = day == selected ? .today : (day < selected ? .completed : .pending)
                } else {
                    kind = .pending
                }
                return orbitDot(day: day, count: 40, kind: kind, colour: .aqua)
            }
        case .nursing, .normal:
            let marker = min(max(weekdayMarker, 0), 27)
            return (1...28).map { day in
                let kind: PosterOrbitDotKind = day - 1 == marker ? .today : .pending
                return orbitDot(day: day, count: 28, kind: kind, colour: .aqua)
            }
        }
    }

    static func weekdayMarker(now: Date, calendar: Calendar) -> Int {
        let weekday = min(max(calendar.component(.weekday, from: now), 1), 7)
        return (weekday - 1) * 28 / 7
    }

    static func phaseColour(day: Int) -> PosterPhaseColour {
        switch day {
        case 1...5: .menstrual
        case 6...13: .follicular
        case 14...16: .midCycle
        default: .luteal
        }
    }

    private static func orbitDot(day: Int, count: Int, kind: PosterOrbitDotKind, colour: PosterPhaseColour) -> PosterOrbitDot {
        let safeCount = min(max(count, 1), 60)
        let halfStep = 0.5
        let angle = (-90 + (Double(day) - halfStep) * 360 / Double(safeCount)) * .pi / 180
        let x = 150 + 100 * cos(angle)
        let y = 250 + 100 * sin(angle)
        let radius: CGFloat
        switch kind {
        case .today: radius = 0
        case .past, .completed: radius = 4.6
        case .future, .pending: radius = 3.8
        }
        return PosterOrbitDot(
            x: CGFloat(x.isFinite ? x : 150),
            y: CGFloat(y.isFinite ? y : 250),
            day: day,
            radius: radius,
            kind: kind,
            colour: colour
        )
    }

    private static func jsRound(_ value: Double) -> Int {
        guard value.isFinite, abs(value) < Double(Int.max) / 2 else { return 0 }
        return Int(floor(value + 0.5))
    }

    private static func decimal(_ value: Double, places: Int) -> Double {
        guard value.isFinite, (0...6).contains(places) else { return 0 }
        let factor = pow(10, Double(places))
        guard factor.isFinite, factor > 0 else { return 0 }
        let rounded = (value * factor).rounded(.toNearestOrAwayFromZero) / factor
        return rounded.isFinite ? rounded : 0
    }
}
