import SwiftUI
import Observation
import UIKit

enum ThemeColorToken: String, CaseIterable, Hashable {
    case background, surface, surfaceInset
    case textPrimary, textSecondary
    case accent, primaryFill, onPrimary
    case petal, onPetal
    case brandPressed, brandTint, accentWarm, accentRose, highlight
    case hero, heroText, pendant, locket
    case butter, aquaMist, periwinkle, onSupport, protein, carbs, fat, fibre, coralClay
    case berryAlert, onBerry, error, overGoal
    case track, trackEdge, hairline, shadow, scrim, onScrim
}

struct ThemeColorPair {
    let light: UInt
    let dark: UInt
    let lightAlpha: CGFloat
    let darkAlpha: CGFloat

    init(_ light: UInt, _ dark: UInt, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
        self.light = light
        self.dark = dark
        self.lightAlpha = lightAlpha
        self.darkAlpha = darkAlpha
    }

    func color(for scheme: ColorScheme) -> Color {
        let hex = scheme == .dark ? dark : light
        let alpha = scheme == .dark ? darkAlpha : lightAlpha
        return Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct ThemeFonts {
    let serifFontName: String
    let serifItalicFontName: String
    let sansFontName: String
    let minSerif: CGFloat
    let minSerifWeight: Font.Weight
}

struct ThemeSwatch: Identifiable {
    let name: String
    let color: ThemeColorPair
    var id: String { name }
}

struct ThemePalette {
    let name: String
    let fonts: ThemeFonts
    let colors: [ThemeColorToken: ThemeColorPair]
    let namedSwatches: [ThemeSwatch]?
    let heroNeedsEdgeInDark: Bool

    init(
        name: String,
        serifFontName: String,
        serifItalicFontName: String? = nil,
        sansFontName: String,
        minSerif: CGFloat = 0,
        minSerifWeight: Font.Weight = .regular,
        namedSwatches: [ThemeSwatch]? = nil,
        heroNeedsEdgeInDark: Bool = false,
        colors: [ThemeColorToken: ThemeColorPair]
    ) {
        self.name = name
        self.fonts = ThemeFonts(
            serifFontName: serifFontName,
            serifItalicFontName: serifItalicFontName ?? serifFontName,
            sansFontName: sansFontName,
            minSerif: minSerif,
            minSerifWeight: minSerifWeight
        )
        self.colors = colors
        self.namedSwatches = namedSwatches
        self.heroNeedsEdgeInDark = heroNeedsEdgeInDark
    }

    func color(for token: ThemeColorToken, scheme: ColorScheme) -> Color {
        colors[token, default: ThemeColorPair(0xF6F1EA, 0x0F1F1C)].color(for: scheme)
    }

    var swatches: [ThemeColorToken] { [.background, .surface, .accent, .petal] }
    var serifFontName: String { fonts.serifFontName }
    var serifItalicFontName: String { fonts.serifItalicFontName }
    var sansFontName: String { fonts.sansFontName }
}

enum GaugeStyle: String {
    case ring
    case necklace
    case arch
    case moon
}

struct ThemeShapes {
    let cardRadius: CGFloat
    let usesArchTiles: Bool
    let gauge: GaugeStyle
}

struct ResolvedThemePalette {
    let palette: ThemePalette
    let dark: Bool
    let heroNeedsEdge: Bool

    func uiColor(for token: ThemeColorToken) -> UIColor {
        let pair = palette.colors[token] ?? ThemeColorPair(0xF6F1EA, 0x0F1F1C)
        let hex = dark ? pair.dark : pair.light
        let alpha = dark ? pair.darkAlpha : pair.lightAlpha
        return UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    func color(for token: ThemeColorToken) -> Color {
        Color(uiColor: uiColor(for: token))
    }
}

enum RafeThemeID: String, CaseIterable, Identifiable {
    case meadowLinen
    case pearlPeony
    case lavenderDusk
    case ivoryOnyx
    case velvetVerdigris

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meadowLinen: "Meadow Linen"
        case .pearlPeony: "Pearl & Peony"
        case .lavenderDusk: "Lavender Dusk"
        case .ivoryOnyx: "Ivory & Onyx"
        case .velvetVerdigris: "Velvet & Verdigris"
        }
    }

    var subtitle: String {
        switch self {
        case .meadowLinen: "Warm, familiar, and rooted in the meadow."
        case .pearlPeony: "A soft pearl canvas with a peony in bloom."
        case .lavenderDusk: "A quiet violet evening, still taking shape."
        case .ivoryOnyx: "Porcelain, onyx, and a rose held in balance."
        case .velvetVerdigris: "Silk, claret, and verdigris in quiet balance."
        }
    }

    func isUnlocked(verifiedPurchase: Bool = false, levelUnlocks: Set<String>? = nil) -> Bool {
        if self == .meadowLinen { return true }
        if self == .lavenderDusk { return false }
        guard PlanConfig.premiumThemesRequirePro else { return true }
        let unlocked = levelUnlocks ?? LevelThemePreferences.earnedThemeIDs()
        return verifiedPurchase || unlocked.contains(rawValue)
    }

    var lockedWhisper: String? {
        switch self {
        case .lavenderDusk: "A lavender evening is still taking root."
        case .pearlPeony: "Pearl & Peony opens at Level 4."
        case .ivoryOnyx: "Ivory & Onyx opens at Level 5."
        case .velvetVerdigris: "Velvet & Verdigris opens at Level 7."
        case .meadowLinen: nil
        }
    }

    var palette: ThemePalette {
        switch self {
        case .meadowLinen: Self.meadowPalette
        case .pearlPeony: Self.pearlPalette
        case .lavenderDusk: Self.lavenderPalette
        case .ivoryOnyx: Self.ivoryPalette
        case .velvetVerdigris: Self.velvetPalette
        }
    }

    var shapes: ThemeShapes {
        switch self {
        case .meadowLinen: ThemeShapes(cardRadius: 22, usesArchTiles: false, gauge: .ring)
        case .pearlPeony: ThemeShapes(cardRadius: 22, usesArchTiles: false, gauge: .necklace)
        case .lavenderDusk: ThemeShapes(cardRadius: 22, usesArchTiles: false, gauge: .ring)
        case .ivoryOnyx: ThemeShapes(cardRadius: 24, usesArchTiles: false, gauge: .moon)
        case .velvetVerdigris: ThemeShapes(cardRadius: 26, usesArchTiles: true, gauge: .arch)
        }
    }

    private static let meadowPalette = ThemePalette(
        name: "Meadow Linen",
        serifFontName: "PlayfairDisplay-Regular",
        sansFontName: "Inter-Regular",
        minSerif: 0,
        colors: [
            .background: ThemeColorPair(0xF6F1EA, 0x0F1F1C),
            .surface: ThemeColorPair(0xEBE2D6, 0x1B2B27),
            .surfaceInset: ThemeColorPair(0xF1EAE1, 0x22332E),
            .textPrimary: ThemeColorPair(0x1F3A34, 0xF2EEE6),
            .textSecondary: ThemeColorPair(0x506259, 0xA9BDB5),
            .accent: ThemeColorPair(0x2F6B5A, 0x8FD6BA),
            .accentWarm: ThemeColorPair(0xC47A56, 0xE2A47E),
            .overGoal: ThemeColorPair(0xB86B49, 0xE5A17C),
            .primaryFill: ThemeColorPair(0x2F6B5A, 0x8FD6BA),
            .onPrimary: ThemeColorPair(0xFFFFFF, 0x0F1F1C),
            .petal: ThemeColorPair(0xE8A3AE, 0xE8A3AE),
            .onPetal: ThemeColorPair(0x1F3A34, 0x1F3A34),
            .butter: ThemeColorPair(0xF2D78C, 0xF2D78C),
            .aquaMist: ThemeColorPair(0x9DD4DB, 0x9DD4DB),
            .periwinkle: ThemeColorPair(0xA9B7E8, 0xA9B7E8),
            .onSupport: ThemeColorPair(0x1F3A34, 0x1F3A34),
            .protein: ThemeColorPair(0x2F6B5A, 0x8FD6BA),
            .coralClay: ThemeColorPair(0xC96B5B, 0xC96B5B),
            .berryAlert: ThemeColorPair(0xB3365A, 0xE56C90),
            .onBerry: ThemeColorPair(0xFFFFFF, 0x0F1F1C),
            .track: ThemeColorPair(0xCBBFAC, 0x33463C),
            .trackEdge: ThemeColorPair(0xFFFFFF, 0xFFFFFF, darkAlpha: 0),
            .hairline: ThemeColorPair(0xD8CDBD, 0x33463C),
            .shadow: ThemeColorPair(0x1F3A34, 0x1F3A34, lightAlpha: 0.10, darkAlpha: 0),
            .scrim: ThemeColorPair(0x0F1F1C, 0x0F1F1C, lightAlpha: 0.52, darkAlpha: 0.66),
            .onScrim: ThemeColorPair(0xFFFFFF, 0xFFFFFF)
        ]
    )

    private static let pearlPalette = ThemePalette(
        name: "Pearl & Peony",
        serifFontName: "CormorantGaramond-Regular",
        serifItalicFontName: "CormorantGaramond-Italic",
        sansFontName: "Jost-Regular",
        minSerif: 30,
        heroNeedsEdgeInDark: true,
        colors: [
            .background: ThemeColorPair(0xFFF8F7, 0x211720),
            .surface: ThemeColorPair(0xF6EAEC, 0x30232D),
            .surfaceInset: ThemeColorPair(0xFFFCFB, 0x392A35),
            .textPrimary: ThemeColorPair(0x432A35, 0xF8EEF1),
            .textSecondary: ThemeColorPair(0x806672, 0xCFB8C2),
            .accent: ThemeColorPair(0xAF5E78, 0xE3A0B5),
            .accentWarm: ThemeColorPair(0xD29668, 0xE8B889),
            .overGoal: ThemeColorPair(0xB96C55, 0xE6A08A),
            .primaryFill: ThemeColorPair(0xAF5E78, 0xD78BA2),
            .onPrimary: ThemeColorPair(0xFFFFFF, 0x321F29),
            .petal: ThemeColorPair(0xE8A3AE, 0xE8A3AE),
            .onPetal: ThemeColorPair(0x4C2A38, 0x4C2A38),
            .butter: ThemeColorPair(0xF0D796, 0xF0D796),
            .aquaMist: ThemeColorPair(0x9ECFCA, 0x9ECFCA),
            .periwinkle: ThemeColorPair(0xBDB6E0, 0xBDB6E0),
            .onSupport: ThemeColorPair(0x49313C, 0x49313C),
            .protein: ThemeColorPair(0xA95776, 0xE3A0B5),
            .coralClay: ThemeColorPair(0xC97665, 0xE18D86),
            .berryAlert: ThemeColorPair(0xB54868, 0xF08DAA),
            .onBerry: ThemeColorPair(0xFFFFFF, 0x321F29),
            .track: ThemeColorPair(0xE2CDD4, 0x56404C),
            .trackEdge: ThemeColorPair(0xFFFFFF, 0xFFFFFF, darkAlpha: 0),
            .hairline: ThemeColorPair(0xE8D9DD, 0x44323D),
            .shadow: ThemeColorPair(0x432A35, 0x432A35, lightAlpha: 0.10, darkAlpha: 0),
            .scrim: ThemeColorPair(0x211720, 0x211720, lightAlpha: 0.52, darkAlpha: 0.66),
            .onScrim: ThemeColorPair(0xFFFFFF, 0xFFFFFF)
        ]
    )

    private static let lavenderPalette = ThemePalette(
        name: "Lavender Dusk",
        serifFontName: "CormorantGaramond-Regular",
        serifItalicFontName: "CormorantGaramond-Italic",
        sansFontName: "Jost-Regular",
        colors: [
            .background: ThemeColorPair(0xF5F2FA, 0x211D2B),
            .surface: ThemeColorPair(0xEAE5F3, 0x302B3B),
            .surfaceInset: ThemeColorPair(0xFAF8FC, 0x393344),
            .textPrimary: ThemeColorPair(0x342A43, 0xF2EDF7),
            .textSecondary: ThemeColorPair(0x665D76, 0xB9ADC9),
            .accent: ThemeColorPair(0x75658F, 0xC0ADD9),
            .accentWarm: ThemeColorPair(0xB88B67, 0xD7AD87),
            .overGoal: ThemeColorPair(0xA87555, 0xD0A07B),
            .primaryFill: ThemeColorPair(0x75658F, 0xB19BCB),
            .onPrimary: ThemeColorPair(0xFFFFFF, 0x261F30),
            .petal: ThemeColorPair(0xD6C4E8, 0xD6C4E8),
            .onPetal: ThemeColorPair(0x342A43, 0x342A43),
            .butter: ThemeColorPair(0xE9D59B, 0xE9D59B),
            .aquaMist: ThemeColorPair(0xA9D0CF, 0xA9D0CF),
            .periwinkle: ThemeColorPair(0xB8B8E5, 0xB8B8E5),
            .onSupport: ThemeColorPair(0x342A43, 0x342A43),
            .protein: ThemeColorPair(0x75658F, 0xC0ADD9),
            .coralClay: ThemeColorPair(0xC97874, 0xE49A9A),
            .berryAlert: ThemeColorPair(0xA94465, 0xF08DAA),
            .onBerry: ThemeColorPair(0xFFFFFF, 0x261F30),
            .track: ThemeColorPair(0xD7CFE1, 0x4A4356),
            .trackEdge: ThemeColorPair(0xFFFFFF, 0xFFFFFF, darkAlpha: 0),
            .hairline: ThemeColorPair(0xDFD8E9, 0x484152),
            .shadow: ThemeColorPair(0x342A43, 0x342A43, lightAlpha: 0.10, darkAlpha: 0),
            .scrim: ThemeColorPair(0x211D2B, 0x211D2B, lightAlpha: 0.52, darkAlpha: 0.66),
            .onScrim: ThemeColorPair(0xFFFFFF, 0xFFFFFF)
        ]
    )

    private static let ivoryPalette = ThemePalette(
        name: "Ivory & Onyx",
        serifFontName: "PlayfairDisplay-Regular",
        sansFontName: "DMSans-9ptRegular",
        minSerif: 30,
        minSerifWeight: .medium,
        namedSwatches: [
            ThemeSwatch(name: "Porcelain", color: ThemeColorPair(0xFBF8F4, 0xFBF8F4)),
            ThemeSwatch(name: "Onyx", color: ThemeColorPair(0x151113, 0x151113)),
            ThemeSwatch(name: "Rose Deep", color: ThemeColorPair(0x9A6670, 0xE3B6BD))
        ],
        heroNeedsEdgeInDark: true,
        colors: [
            .background: ThemeColorPair(0xFBF8F4, 0x151113),
            .surface: ThemeColorPair(0xF3EDEA, 0x211A1D),
            .surfaceInset: ThemeColorPair(0xFBF8F4, 0x2E2729),
            .textPrimary: ThemeColorPair(0x151113, 0xFBF8F4),
            .textSecondary: ThemeColorPair(0x5E5457, 0xBDB1B3),
            .accent: ThemeColorPair(0x151113, 0xFBF8F4),
            .primaryFill: ThemeColorPair(0x151113, 0xFBF8F4),
            .onPrimary: ThemeColorPair(0xFBF8F4, 0x151113),
            .petal: ThemeColorPair(0x9A6670, 0xE3B6BD),
            .onPetal: ThemeColorPair(0xFBF8F4, 0x151113),
            .brandPressed: ThemeColorPair(0x2E2729, 0xE8DFDD),
            .brandTint: ThemeColorPair(0xE8DFDD, 0x2E2729),
            .accentWarm: ThemeColorPair(0xB77B4B, 0xD6A57A),
            .overGoal: ThemeColorPair(0xA96F45, 0xD3A17A),
            .accentRose: ThemeColorPair(0x9A6670, 0xE3B6BD),
            .highlight: ThemeColorPair(0xEBCFCF, 0xEBCFCF),
            .hero: ThemeColorPair(0x151113, 0x2C2427),
            .heroText: ThemeColorPair(0xFBF8F4, 0xFBF8F4),
            .pendant: ThemeColorPair(0xC9BEBF, 0xC9BEBF),
            .locket: ThemeColorPair(0x5E5457, 0xBDB1B3),
            .butter: ThemeColorPair(0x5E5457, 0xC9BEBF),
            .aquaMist: ThemeColorPair(0x9A6670, 0xE3B6BD),
            .periwinkle: ThemeColorPair(0x7F7477, 0x9A8E91),
            .onSupport: ThemeColorPair(0xFBF8F4, 0x151113),
            .protein: ThemeColorPair(0x151113, 0xFBF8F4),
            .carbs: ThemeColorPair(0x5E5457, 0xC9BEBF),
            .fat: ThemeColorPair(0x7F7477, 0x9A8E91),
            .fibre: ThemeColorPair(0x9A6670, 0xE3B6BD),
            .coralClay: ThemeColorPair(0x9A6670, 0xE3B6BD),
            .berryAlert: ThemeColorPair(0xB3261E, 0xFF8A80),
            .onBerry: ThemeColorPair(0xFBF8F4, 0x151113),
            .error: ThemeColorPair(0xB3261E, 0xFF8A80),
            .track: ThemeColorPair(0xE8DFDD, 0x463D40),
            .trackEdge: ThemeColorPair(0xFFFFFF, 0xFFFFFF, darkAlpha: 0),
            .hairline: ThemeColorPair(0xE8DFDD, 0x463D40),
            .shadow: ThemeColorPair(0x151113, 0x151113, lightAlpha: 0.10, darkAlpha: 0),
            .scrim: ThemeColorPair(0x151113, 0x151113, lightAlpha: 0.52, darkAlpha: 0.66),
            .onScrim: ThemeColorPair(0xFBF8F4, 0xFBF8F4)
        ]
    )

    private static let velvetPalette = ThemePalette(
        name: "Velvet & Verdigris",
        serifFontName: "BodoniModa-Regular",
        serifItalicFontName: "BodoniModa-Italic",
        sansFontName: "HankenGrotesk-Regular",
        minSerif: 28,
        namedSwatches: [
            ThemeSwatch(name: "Silk", color: ThemeColorPair(0xFAF1EC, 0x1C060E)),
            ThemeSwatch(name: "Claret", color: ThemeColorPair(0x7D1F40, 0xE8A3B3)),
            ThemeSwatch(name: "Verdigris", color: ThemeColorPair(0x2F7A66, 0x7DB6A4))
        ],
        heroNeedsEdgeInDark: true,
        colors: [
            .background: ThemeColorPair(0xFAF1EC, 0x1C060E),
            .surface: ThemeColorPair(0xF3E3DF, 0x2B0D18),
            .surfaceInset: ThemeColorPair(0xFBF1F4, 0x3E0F1D),
            .textPrimary: ThemeColorPair(0x2B0A15, 0xF7EBE4),
            .textSecondary: ThemeColorPair(0x6E3F4D, 0xC9A4AE),
            .accent: ThemeColorPair(0x7D1F40, 0xE8A3B3),
            .primaryFill: ThemeColorPair(0x7D1F40, 0xE8A3B3),
            .onPrimary: ThemeColorPair(0xF2DEC0, 0x2B0D18),
            .petal: ThemeColorPair(0xE8A3B3, 0xE8A3B3),
            .onPetal: ThemeColorPair(0x2B0A15, 0x2B0A15),
            .brandPressed: ThemeColorPair(0x5A1228, 0xD793A7),
            .brandTint: ThemeColorPair(0xF4DEE5, 0xE8A3B3, darkAlpha: 0.16),
            .accentWarm: ThemeColorPair(0xE2B86B, 0xE2B86B),
            .overGoal: ThemeColorPair(0xB9783F, 0xE2B86B),
            .accentRose: ThemeColorPair(0xE8A3B3, 0xE8A3B3),
            .highlight: ThemeColorPair(0xE8A3B3, 0xE8A3B3, darkAlpha: 0.22),
            .hero: ThemeColorPair(0x5A122B, 0x7D1F40),
            .heroText: ThemeColorPair(0xF2DEC0, 0xF2DEC0),
            .pendant: ThemeColorPair(0xF2DEC0, 0xF2DEC0),
            .locket: ThemeColorPair(0xE2B86B, 0xE2B86B),
            .butter: ThemeColorPair(0x9C6A0E, 0xE2B86B),
            .aquaMist: ThemeColorPair(0x648226, 0xCFE0A5),
            .periwinkle: ThemeColorPair(0x8556A0, 0xB99AC8),
            .onSupport: ThemeColorPair(0x2B0A15, 0x2B0D18),
            .protein: ThemeColorPair(0x2F7A66, 0x7DB6A4),
            .carbs: ThemeColorPair(0x9C6A0E, 0xE2B86B),
            .fat: ThemeColorPair(0x8556A0, 0xB99AC8),
            .fibre: ThemeColorPair(0x648226, 0xCFE0A5),
            .coralClay: ThemeColorPair(0xE8A3B3, 0xE8A3B3),
            .berryAlert: ThemeColorPair(0xB3261E, 0xFF8A80),
            .onBerry: ThemeColorPair(0xFFFFFF, 0x1C060E),
            .error: ThemeColorPair(0xB3261E, 0xFF8A80),
            .track: ThemeColorPair(0xE6DCCD, 0x5A1228),
            .trackEdge: ThemeColorPair(0xFFFFFF, 0xFFFFFF, darkAlpha: 0),
            .hairline: ThemeColorPair(0xE6DCCD, 0x5A1228),
            .shadow: ThemeColorPair(0x2B0A15, 0x1C060E, lightAlpha: 0.10, darkAlpha: 0),
            .scrim: ThemeColorPair(0x2B0A15, 0x1C060E, lightAlpha: 0.52, darkAlpha: 0.66),
            .onScrim: ThemeColorPair(0xFFFFFF, 0xFFFFFF)
        ]
    )
}

@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    private var purchaseObserver: NSObjectProtocol?
    private var earnedObserver: NSObjectProtocol?
    private(set) var selectedThemeID: RafeThemeID
    var activeWhisper: String?
    @ObservationIgnored private var colorCache: [ThemeColorToken: Color] = [:]
    @ObservationIgnored private var colorCacheThemeID: RafeThemeID?

    private init() {
        let storedID = LevelThemePreferences.selectedTheme()
        let levelUnlocks = LevelThemePreferences.earnedThemeIDs()
        if let storedID,
           storedID.isUnlocked(verifiedPurchase: ThemeOwnershipSnapshot.shared.owns(storedID), levelUnlocks: levelUnlocks) {
            selectedThemeID = storedID
        } else {
            selectedThemeID = .meadowLinen
        }
        purchaseObserver = NotificationCenter.default.addObserver(
            forName: .rafeThemePurchasesChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.restoreValidSelection()
        }
        earnedObserver = NotificationCenter.default.addObserver(
            forName: .rafeEarnedThemesChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.restoreValidSelection()
        }
        Task { @MainActor in _ = ThemePurchaseStore.shared }
    }

    deinit {
        if let purchaseObserver { NotificationCenter.default.removeObserver(purchaseObserver) }
        if let earnedObserver { NotificationCenter.default.removeObserver(earnedObserver) }
    }

    var selectedTheme: ThemePalette { selectedThemeID.palette }
    var selectedThemeTitle: String { selectedThemeID.title }
    var fonts: ThemeFonts { selectedTheme.fonts }
    var shapes: ThemeShapes { selectedThemeID.shapes }

    static func palette(_ themeID: RafeThemeID, dark: Bool) -> ResolvedThemePalette {
        let palette = themeID.palette
        return ResolvedThemePalette(
            palette: palette,
            dark: dark,
            heroNeedsEdge: dark && palette.heroNeedsEdgeInDark
        )
    }

    func canUse(_ themeID: RafeThemeID, levelUnlocks: Set<String>? = nil) -> Bool {
        themeID.isUnlocked(
            verifiedPurchase: ThemeOwnershipSnapshot.shared.owns(themeID),
            levelUnlocks: levelUnlocks
        )
    }

    func select(_ themeID: RafeThemeID) {
        guard canUse(themeID) else {
            activeWhisper = themeID.lockedWhisper
            return
        }
        if selectedThemeID == themeID {
            LevelThemePreferences.persistSelection(themeID)
            activeWhisper = nil
            return
        }
        selectedThemeID = themeID
        LevelThemePreferences.persistSelection(themeID)
        activeWhisper = nil
    }

    private func restoreValidSelection() {
        let levelUnlocks = LevelThemePreferences.earnedThemeIDs()
        if let storedID = LevelThemePreferences.selectedTheme(), 
           storedID.isUnlocked(verifiedPurchase: ThemeOwnershipSnapshot.shared.owns(storedID), levelUnlocks: levelUnlocks) {
            selectedThemeID = storedID
            activeWhisper = nil
        } else if !selectedThemeID.isUnlocked(
            verifiedPurchase: ThemeOwnershipSnapshot.shared.owns(selectedThemeID),
            levelUnlocks: levelUnlocks
        ) {
            selectedThemeID = .meadowLinen
            LevelThemePreferences.persistSelection(.meadowLinen)
        }
    }

    func dismissWhisper() {
        activeWhisper = nil
    }

    func color(for token: ThemeColorToken) -> Color {
        let selectedThemeID = self.selectedThemeID
        guard Thread.isMainThread else {
            return Color(uiColor: UIColor { traits in
                Self.palette(selectedThemeID, dark: traits.userInterfaceStyle == .dark)
                    .uiColor(for: token)
            })
        }
        if colorCacheThemeID != selectedThemeID {
            colorCache.removeAll(keepingCapacity: true)
            colorCacheThemeID = selectedThemeID
        }
        if let cached = colorCache[token] { return cached }
        let color = Color(uiColor: UIColor { traits in
            Self.palette(selectedThemeID, dark: traits.userInterfaceStyle == .dark)
                .uiColor(for: token)
        })
        colorCache[token] = color
        return color
    }

    var serifFontName: String { selectedTheme.fonts.serifFontName }
    var serifItalicFontName: String { selectedTheme.fonts.serifItalicFontName }
    var sansFontName: String { selectedTheme.fonts.sansFontName }
}

extension Font {
    static func themeSans(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom(ThemeStore.shared.sansFontName, size: size, relativeTo: .body).weight(weight)
    }

    static func themeSans(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .custom(ThemeStore.shared.sansFontName, size: style.basePointSize, relativeTo: style).weight(weight)
    }

    static func themeSerif(size: CGFloat, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let fonts = ThemeStore.shared.fonts
        guard size >= fonts.minSerif else {
            let sans = themeSans(size: size, weight: .semibold)
            return italic ? sans.italic() : sans
        }
        let name = italic ? fonts.serifItalicFontName : fonts.serifFontName
        let serifWeight = clampedSerifWeight(weight, minimum: fonts.minSerifWeight)
        let font = Font.custom(name, size: size, relativeTo: size >= 34 ? .largeTitle : .title).weight(serifWeight)
        return italic && fonts.serifItalicFontName == fonts.serifFontName ? font.italic() : font
    }

    static func themeSerif(_ style: Font.TextStyle, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let fonts = ThemeStore.shared.fonts
        let size = style.basePointSize
        guard size >= fonts.minSerif else {
            let sans = Font.custom(fonts.sansFontName, size: size, relativeTo: style).weight(.semibold)
            return italic ? sans.italic() : sans
        }
        let name = italic ? fonts.serifItalicFontName : fonts.serifFontName
        let serifWeight = clampedSerifWeight(weight, minimum: fonts.minSerifWeight)
        let font = Font.custom(name, size: size, relativeTo: style).weight(serifWeight)
        return italic && fonts.serifItalicFontName == fonts.serifFontName ? font.italic() : font
    }

    private static func clampedSerifWeight(_ weight: Font.Weight, minimum: Font.Weight) -> Font.Weight {
        guard minimum == Font.Weight.medium else { return weight }
        switch weight {
        case .ultraLight, .thin, .light, .regular:
            return .medium
        default:
            return weight
        }
    }
}

private extension Font.TextStyle {
    var basePointSize: CGFloat {
        switch self {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .subheadline: 15
        case .body: 17
        case .callout: 16
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }
}
