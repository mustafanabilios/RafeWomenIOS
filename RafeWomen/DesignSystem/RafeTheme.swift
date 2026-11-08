//
//  RafeTheme.swift
//  RafeWomen
//
//  Semantic color tokens shared by the app. The selected palette lives in
//  ThemeStore, so changing it updates every screen without rebuilding assets.
//

import SwiftUI
import UIKit

enum Theme {
    static var background: Color { ThemeStore.shared.color(for: .background) }
    static var surface: Color { ThemeStore.shared.color(for: .surface) }
    static var surfaceInset: Color { ThemeStore.shared.color(for: .surfaceInset) }

    static var textPrimary: Color { ThemeStore.shared.color(for: .textPrimary) }
    static var textSecondary: Color { ThemeStore.shared.color(for: .textSecondary) }

    static var accent: Color { ThemeStore.shared.color(for: .accent) }
    static var primaryFill: Color { ThemeStore.shared.color(for: .primaryFill) }
    static var onPrimary: Color { ThemeStore.shared.color(for: .onPrimary) }

    static var petal: Color { ThemeStore.shared.color(for: .petal) }
    static var onPetal: Color { ThemeStore.shared.color(for: .onPetal) }
    static var brandPressed: Color { ThemeStore.shared.color(for: .brandPressed) }
    static var brandTint: Color { ThemeStore.shared.color(for: .brandTint) }
    static var accentWarm: Color { ThemeStore.shared.color(for: .accentWarm) }
    static var accentRose: Color { ThemeStore.shared.color(for: .accentRose) }
    static var highlight: Color { ThemeStore.shared.color(for: .highlight) }
    static var hero: Color { ThemeStore.shared.color(for: .hero) }
    static var heroText: Color { ThemeStore.shared.color(for: .heroText) }
    static var pendant: Color { ThemeStore.shared.color(for: .pendant) }
    static var locket: Color { ThemeStore.shared.color(for: .locket) }

    static var butter: Color { ThemeStore.shared.color(for: .butter) }
    static var aquaMist: Color { ThemeStore.shared.color(for: .aquaMist) }
    static var periwinkle: Color { ThemeStore.shared.color(for: .periwinkle) }
    static var onSupport: Color { ThemeStore.shared.color(for: .onSupport) }
    static var protein: Color { ThemeStore.shared.color(for: .protein) }
    static var carbs: Color { ThemeStore.shared.color(for: .carbs) }
    static var fat: Color { ThemeStore.shared.color(for: .fat) }
    static var fibre: Color { ThemeStore.shared.color(for: .fibre) }
    static var coralClay: Color { ThemeStore.shared.color(for: .coralClay) }

    static var berryAlert: Color { ThemeStore.shared.color(for: .berryAlert) }
    static var error: Color { ThemeStore.shared.color(for: .error) }
    static var onBerry: Color { ThemeStore.shared.color(for: .onBerry) }

    static var track: Color { ThemeStore.shared.color(for: .track) }
    static var trackEdge: Color { ThemeStore.shared.color(for: .trackEdge) }
    static var hairline: Color { ThemeStore.shared.color(for: .hairline) }
    static var shadow: Color { ThemeStore.shared.color(for: .shadow) }
    static var scrim: Color { ThemeStore.shared.color(for: .scrim) }
    static var onScrim: Color { ThemeStore.shared.color(for: .onScrim) }

    static var ringGradientLight: [Color] { [accent, aquaMist] }
    static var ringGradientDark: [Color] { [accent, aquaMist] }
    static var overGoal: Color { ThemeStore.shared.color(for: .overGoal) }
    static var ringGradientOverGoal: [Color] { [overGoal, accentWarm] }
    static let addButtonGlassTint: Color? = nil

    static let screenPadding: CGFloat = 20
    static var summaryCardCornerRadius: CGFloat { ThemeStore.shared.shapes.cardRadius }
    static var mealRowCornerRadius: CGFloat { ThemeStore.shared.shapes.cardRadius }

    // MARK: - Meadow visual-lock palette

    static var meadowLinen: Color { background }
    static var meadowOat: Color { surface }
    static var meadowSurface: Color { surfaceInset }
    static var meadowMint: Color { accent }
    static var meadowMintSoft: Color { accent.opacity(0.12) }
    static var meadowButter: Color { butter }
    static var meadowBerry: Color { petal }
    static var meadowLilac: Color { periwinkle }
    static var meadowInk: Color { textPrimary }
    static var meadowSub: Color { textSecondary }
    static var meadowTrack: Color { track }
}

/// User-selectable interface brightness, applied at the root and persisted.
enum AppearanceOption: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Font {
    /// Serif display style when large; small titles use the theme's sans face.
    static func homeSerif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .themeSerif(style, weight: weight)
    }
}
