//
//  InsightsDeckPalette.swift
//  RafeWomen
//
//  The ONE file allowed to carry fixed colours for the Insights Deck
//  (docs/InsightsDeck/RULES.md, C.2). Fixed poster values below are traced
//  to docs/InsightsDeck/Design/InsightsDeck.dc.html.
//

import SwiftUI

enum InsightsDeckPalette {

    // MARK: - Night surfaces and inks

    /// Night Pine — the deck's page surface.
    static let nightPine = Color(hex: 0x0F1F1C)
    /// Deep Moss — the sheet and the first raised surface.
    static let deepMoss = Color(hex: 0x182B27)
    /// Cream — display ink on the night. (Theme.onScrim's role.)
    static let cream = Color(hex: 0xF2EEE6)
    /// Soft Sage — supporting ink on the night. (Theme.aquaMist's role.)
    static let softSage = Color(hex: 0xA9BDB5)
    /// Mint Glow — the one highlight the deck is allowed. (Theme.aquaMist.)
    static let mintGlow = Color(hex: 0x8FD6BA)
    /// Pine — deep ink for the light posters. (Theme.textPrimary role.)
    static let pine = Color(hex: 0x1F3A34)
    static let posterWhite = Color(hex: 0xFFFFFF)

    // MARK: - Theme-following chrome
    //
    // The page, the sheet and their inks follow the app's selected theme and the
    // light or dark appearance, exactly like Home. The fixed names above stay for
    // things that must not change with the theme: poster art, the Pro lock
    // overlay and ink that sits on a fixed pastel fill.

    /// The deck's page surface. (Night Pine in Meadow Linen dark.)
    static var page: Color { Theme.background }
    /// The sheet and the first raised surface. (Deep Moss in Meadow Linen dark.)
    static var raised: Color { Theme.surface }
    /// Display ink on the page and sheet. (Cream in Meadow Linen dark.)
    static var ink: Color { Theme.textPrimary }
    /// Supporting ink on the page and sheet. (Soft Sage in Meadow Linen dark.)
    static var inkSoft: Color { Theme.textSecondary }
    /// The one highlight the deck is allowed. (Mint Glow in Meadow Linen dark.)
    static var highlight: Color { Theme.accent }

    // MARK: - Night posters take the theme's hue
    //
    // Garden and Rhythm are night skies. They stay night in every appearance, but
    // wear the selected theme's hue. Meadow Linen keeps its exact poster colours.

    private static var themeIsMeadow: Bool { ThemeStore.shared.selectedThemeID == .meadowLinen }

    private static func themeNight(_ token: ThemeColorToken) -> Color {
        ThemeStore.palette(ThemeStore.shared.selectedThemeID, dark: true).color(for: token)
    }

    /// The night poster's darkest colour: the theme's own dark background.
    static var posterNight: Color {
        themeIsMeadow ? nightPine : themeNight(.background)
    }

    /// A Meadow night colour, re-expressed in the theme's dark background and accent.
    /// How far `hex` sits between Night Pine and Mint Glow decides the mix.
    private static func nightTint(_ hex: UInt) -> Color {
        guard !themeIsMeadow else { return Color(hex: hex) }
        let low = 0x1F, high = 0xD6
        let green = Int((hex >> 8) & 0xFF)
        let fraction = min(1, max(0, Double(green - low) / Double(high - low)))
        return themeNight(.background).mix(with: themeNight(.accent), by: fraction)
    }

    // MARK: - Intro and locked-page surfaces from Design/InsightsDeck.dc.html

    static let introTint = nightPine.opacity(0.56)
    static let introVignetteEdge = nightPine.opacity(0.82)
    static let lockScrim = nightPine.opacity(0.46)
    static let lockCardGlass = cream.opacity(0.10)
    static let lockCardStroke = cream.opacity(0.24)
    static let lockMaskOpaque = Color(hex: 0x000000)
    static let lockBody = Color(hex: 0xD5DDD8)
    static let lockButtonInk = nightPine
    static let lockButtonShadow = mintGlow.opacity(0.4)

    // MARK: - Poster gradients from Design/InsightsDeck.dc.html cfg.bg

    static let summaryGradientTop = Color(hex: 0xF8E5AE)
    static let summaryButter = Color(hex: 0xF2D78C)
    static let summaryGradientMid = Color(hex: 0xEDB99B)
    static let summaryPetal = Color(hex: 0xE8A3AE)

    static var gardenGradientTop: Color { nightTint(0x1D4A40) }
    static var gardenGradientMid: Color { nightTint(0x12302B) }
    static var gardenDeep: Color { nightTint(0x16382F) }
    static var gardenHillNear: Color { nightTint(0x1B463B) }
    static var gardenHillFar: Color { nightTint(0x215244) }
    static var gardenFrontHill: Color { nightTint(0x2A6252) }
    static var gardenStem: Color { nightTint(0x5FAF97) }
    static let gardenMoon = Color(hex: 0xF2D78C)
    static let gardenPetal = Color(hex: 0xE8A3AE)
    static let gardenPeriwinkle = Color(hex: 0xA9B7E8)
    static let gardenOverGoal = Color(hex: 0xC96B5B)

    static let macrosGradientTop = Color(hex: 0xD5EBEC)
    static let macrosGradientMid = Color(hex: 0xB9DDE2)
    static let macrosPeriwinkle = Color(hex: 0xA9B7E8)
    static let macrosAqua = Color(hex: 0x9DD4DB)
    static let macrosMoss = Color(hex: 0x2F6B5A)
    static let macrosButter = Color(hex: 0xF2D78C)

    static let weightGradientTop = Color(hex: 0xF7DDE0)
    static let weightGradientMid = Color(hex: 0xF1B9C1)
    static let weightPetal = Color(hex: 0xE8A3AE)
    static let weightButter = Color(hex: 0xF2D78C)
    static let weightSun = Color(hex: 0xF7E2A0)
    static let weightHillOne = Color(hex: 0xF6D3D6)
    static let weightHillTwo = Color(hex: 0xF8E4E4)
    static let weightPath = Color(hex: 0xFFF7EC)

    static var rhythmGradientTop: Color { nightTint(0x164140) }
    static var rhythmGradientMid: Color { nightTint(0x10302F) }
    static var rhythmDeep: Color { nightTint(0x12302F) }
    static let rhythmAqua = Color(hex: 0x9DD4DB)

    // MARK: - SVG-specific poster details from Design/InsightsDeck.dc.html

    static let summaryHalo = Color(hex: 0xFFF3CF)
    static let summaryCentre = Color(hex: 0xFFFBEA)
    static let summaryMedallion = Color(hex: 0xFFF6DD)

    static let gardenStar = Color(hex: 0xF2EEE6)
    static let gardenNightInk = Color(hex: 0x0F1F1C)

    static let phaseMenstrual = Color(hex: 0xE8A3AE)
    static let phaseFollicular = Color(hex: 0xF2D78C)
    static let phaseMidCycle = Color(hex: 0x9DD4DB)
    static let phaseLuteal = Color(hex: 0xA9B7E8)

    // MARK: - Poster gradients and compatibility helper

    /// Exact SVG poster stops from cfg.bg, top to bottom.
    static func posterGradient(for card: InsightsCardID) -> Gradient {
        let stops: [Gradient.Stop]
        switch card {
        case .summary:
            stops = [
                .init(color: summaryGradientTop, location: 0),
                .init(color: summaryButter, location: 0.42),
                .init(color: summaryGradientMid, location: 0.74),
                .init(color: summaryPetal, location: 1)
            ]
        case .garden:
            stops = [
                .init(color: gardenGradientTop, location: 0),
                .init(color: gardenGradientMid, location: 0.55),
                .init(color: posterNight, location: 1)
            ]
        case .macros:
            stops = [
                .init(color: macrosGradientTop, location: 0),
                .init(color: macrosGradientMid, location: 0.55),
                .init(color: macrosPeriwinkle, location: 1)
            ]
        case .weight:
            stops = [
                .init(color: weightGradientTop, location: 0),
                .init(color: weightGradientMid, location: 0.55),
                .init(color: weightPetal, location: 1)
            ]
        case .rhythm:
            stops = [
                .init(color: rhythmGradientTop, location: 0),
                .init(color: rhythmGradientMid, location: 0.48),
                .init(color: posterNight, location: 1)
            ]
        }
        return Gradient(stops: stops)
    }

    /// Legacy colour list retained for the distant-card and intro placeholders.
    static func gradient(for card: InsightsCardID) -> [Color] {
        posterGradient(for: card).stops.map(\.color)
    }

    /// The ink that sits on the poster.
    static func ink(for card: InsightsCardID) -> Color {
        switch card {
        case .summary, .macros, .weight: pine
        case .garden, .rhythm: cream
        }
    }

    /// The inverse ink used by the closed-face arrow circle.
    static func inverseInk(for card: InsightsCardID) -> Color {
        switch card {
        case .summary, .macros, .weight: cream
        case .garden, .rhythm: posterNight
        }
    }

    /// Shared bottom-face scrim stops: location and alpha, top to bottom.
    static let faceScrimStops: [(location: CGFloat, alpha: Double)] = [
        (0, 0),
        (0.30, 0.28),
        (0.60, 0.66),
        (0.82, 0.86),
        (1, 0.92)
    ]

    /// Fixed closed-face scrim colours from Design/InsightsDeck.dc.html.
    static func faceScrimColour(for card: InsightsCardID) -> Color {
        switch card {
        case .summary, .weight: summaryPetal
        case .garden, .rhythm: posterNight
        case .macros: macrosPeriwinkle
        }
    }

    /// Fixed sheet tints from Design/InsightsDeck.dc.html.
    static func sheetTint(for card: InsightsCardID) -> Color {
        switch card {
        case .summary: summaryButter.opacity(0.14)
        case .garden: highlight.opacity(0.12)
        case .macros: macrosPeriwinkle.opacity(0.16)
        case .weight: weightPetal.opacity(0.14)
        case .rhythm: rhythmAqua.opacity(0.14)
        }
    }
}
