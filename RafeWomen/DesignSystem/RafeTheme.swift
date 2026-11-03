//
//  RafeTheme.swift
//  RafeWomen
//
//  The single source of truth for color in Rafe — the "Pine & Petal"
//  palette. Every token is backed by an asset-catalog color set under
//  Theme/ with light and dark variants, so both modes are covered by
//  the catalog itself and views never hardcode colors.
//

import SwiftUI
import UIKit

/// The Pine & Petal semantic palette. Each member loads the matching
/// asset-catalog color set (Theme/<Name>.colorset).
enum Theme {

    private static func catalog(_ name: String) -> Color {
        Color(name, bundle: .main)
    }

    // MARK: - Surfaces

    /// App background — Linen / Night Pine.
    static let background = catalog("Background")

    /// Cards, rows, list cells — Oat / Deep Moss.
    static let surface = catalog("Surface")

    /// Neutral circles and chips sitting on a card — Linen / Night Pine.
    static let surfaceInset = catalog("SurfaceInset")

    // MARK: - Text

    /// Headings and body — Pine / Cream.
    static let textPrimary = catalog("TextPrimary")

    /// Secondary text — Pine Mist / Soft Sage.
    static let textSecondary = catalog("TextSecondary")

    // MARK: - Brand and actions

    /// Brand accent — selected tab icon and text, ring, links, check
    /// icons, focus borders. Loads the canonical AccentColor asset (the
    /// duplicate Theme/Accent colorset was removed).
    static let accent = catalog("AccentColor")

    /// Solid main button fill — Moss / Mint Glow.
    static let primaryFill = catalog("PrimaryFill")

    /// Label or icon on primaryFill — White / Night Pine.
    static let onPrimary = catalog("OnPrimary")

    // MARK: - Highlight (fill only)

    /// Highlight fill — Petal. Never text or icon color on light
    /// backgrounds; content on it is always `onPetal`.
    static let petal = catalog("Petal")

    /// The fixed content color on Petal, in both modes (Pine).
    static let onPetal = catalog("OnPetal")

    // MARK: - Support colors

    /// Carbohydrates.
    static let butter = catalog("Butter")

    /// Fibre, water, ring end.
    static let aquaMist = catalog("AquaMist")

    /// Fat.
    static let periwinkle = catalog("Periwinkle")

    /// Text or icons on Butter / AquaMist / Periwinkle fills.
    static let onSupport = catalog("OnSupport")

    /// Protein — Moss / Mint Glow.
    static let protein = catalog("Protein")

    /// Over-goal ring, icons, large text only.
    static let coralClay = catalog("CoralClay")

    // MARK: - Errors

    /// System and form errors only — never calories or macros.
    /// Adaptive: #B3365A light, #E56C90 dark.
    static let berryAlert = catalog("BerryAlert")

    /// Content on a berryAlert fill.
    static let onBerry = catalog("OnBerry")

    // MARK: - Structure

    /// Ring and macro-bar tracks.
    static let track = catalog("Track")

    /// 1pt outline on fills over a track. Clear in dark mode, so it
    /// can be applied unconditionally.
    static let trackEdge = catalog("TrackEdge")

    /// Dividers and card borders.
    static let hairline = catalog("Hairline")

    /// Card shadows — Pine at 10% in light, none in dark.
    static let shadow = catalog("Shadow")

    // MARK: - Functional scrims

    /// Dark translucent scrim over live camera output. Added as a token
    /// so the no-literal rule holds where a scrim is functional, not
    /// brand styling.
    static let scrim = catalog("Scrim")

    /// Content on the scrim.
    static let onScrim = catalog("OnScrim")

    // MARK: - Tunables

    /// Within-goal calorie ring gradient in light — Moss -> Aqua Mist,
    /// mapped to the filled arc only.
    static let ringGradientLight: [Color] = [accent, aquaMist]

    /// Dark-mode calorie ring gradient — Mint Glow -> Aqua Mist,
    /// exposed here so the very close range can be tuned in one place.
    static let ringGradientDark: [Color] = [accent, aquaMist]

    /// Over-goal ring gradient — Petal -> Coral Clay in both modes.
    static let ringGradientOverGoal: [Color] = [petal, coralClay]

    /// Tint for the floating add buttons' system glass. Nil = untinted
    /// system glass; set a color here to try a light tint later.
    static let addButtonGlassTint: Color? = nil

    // MARK: - Layout

    /// Screen-side padding; leading/trailing so Arabic RTL mirrors.
    static let screenPadding: CGFloat = 20

    /// Corner radius of the main summary card.
    static let summaryCardCornerRadius: CGFloat = 28

    /// Corner radius of meal row cards.
    static let mealRowCornerRadius: CGFloat = 22

    // MARK: - Meadow visual-lock palette

    static let meadowLinen = meadowAdaptiveColor(light: 0xF6F1EA, dark: 0x14201B)
    static let meadowOat = meadowAdaptiveColor(light: 0xEBE2D6, dark: 0x1C2B25)
    static let meadowSurface = meadowAdaptiveColor(light: 0xF1EAE1, dark: 0x22332B)
    static let meadowMint = meadowAdaptiveColor(light: 0x2F6B5A, dark: 0x7FB8A4)
    static let meadowMintSoft = Color(uiColor: UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark
        return meadowRGB(dark ? 0x7FB8A4 : 0x2F6B5A, alpha: dark ? 0.14 : 0.12)
    })
    static let meadowButter = Color(uiColor: meadowRGB(0xF2D78C))
    static let meadowBerry = Color(uiColor: meadowRGB(0xE8A3AE))
    static let meadowLilac = Color(uiColor: meadowRGB(0xB9BFE8))
    static let meadowInk = meadowAdaptiveColor(light: 0x1F3A34, dark: 0xEAF2EC)
    static let meadowSub = meadowAdaptiveColor(light: 0x506259, dark: 0x9FB4A8)
    static let meadowTrack = meadowAdaptiveColor(light: 0xD8CDBD, dark: 0x33463C)

    private static func meadowAdaptiveColor(light: UInt, dark: UInt) -> Color {
        Color(uiColor: UIColor { traits in
            meadowRGB(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func meadowRGB(_ hex: UInt, alpha: CGFloat = 1) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// User-selectable appearance applied at the root with
/// `.preferredColorScheme` and stored in UserDefaults.
enum AppearanceOption: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension Font {
    /// Serif display type on a Dynamic Type text style, so sizes scale.
    static func homeSerif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}
