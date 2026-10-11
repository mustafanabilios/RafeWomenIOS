//
//  RafeHomeTheme.swift
//  RafeWomen
//
//  Design tokens for the Home screen v2. Light values follow the Home
//  redesign brief; dark values are tuned equivalents that keep the same
//  hierarchy, since the app already supports dark mode. Display type
//  uses the system serif face (New York) — no font files are bundled.
//

import SwiftUI
import UIKit

private extension UIColor {
    convenience init(hex: String) {
        var sanitized = hex
        if sanitized.hasPrefix("#") { sanitized.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: sanitized).scanHexInt64(&value)
        let red = CGFloat((value >> 16) & 0xFF) / 255.0
        let green = CGFloat((value >> 8) & 0xFF) / 255.0
        let blue = CGFloat(value & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue, alpha: 1.0)
    }
}

enum HomeTheme {
    private static func adaptive(light: String, dark: String) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }

    /// Page background (#F9F5F0 in light mode).
    static let background = adaptive(light: "#F9F5F0", dark: "#171015")

    /// Elevated card surface (#FFFFFF in light mode).
    static let card = adaptive(light: "#FFFFFF", dark: "#2A1B24")

    /// Primary text and icons (#2B1722 in light mode).
    static let ink = adaptive(light: "#2B1722", dark: "#F6EEF2")

    /// Muted supporting text (#7A6B73 in light mode).
    static let muted = adaptive(light: "#7A6B73", dark: "#C9B2BD")

    /// Coral accent for progress, selection and the add button.
    static let accent = adaptive(light: "#E4605B", dark: "#F2807E")

    /// Deep coral for text and icons sitting on blush surfaces.
    static let accentDeep = adaptive(light: "#B23F3B", dark: "#E98C88")

    /// Soft blush wash behind pills and tinted chips.
    static let blush = adaptive(light: "#F8D9D4", dark: "#42262E")

    /// Unfilled track of the progress ring.
    static let ringTrack = adaptive(light: "#F7E6E2", dark: "#3B2A35")

    /// Warm neutral chip background.
    static let chip = adaptive(light: "#F6F1EB", dark: "#33232C")

    /// Unfilled track of the macro progress bars.
    static let barTrack = adaptive(light: "#F1ECE6", dark: "#3B2A35")

    /// Protein accent (plum).
    static let protein = adaptive(light: "#A8456B", dark: "#D980A6")

    /// Carbohydrate accent (amber).
    static let carbs = adaptive(light: "#D99A2B", dark: "#E8B45C")

    /// Fat accent (green).
    static let fat = adaptive(light: "#5E8C70", dark: "#8FB8A0")

    /// Screen-side padding; leading/trailing so Arabic RTL mirrors.
    static let screenPadding: CGFloat = 20

    /// Corner radius of the main summary card.
    static let summaryCardCornerRadius: CGFloat = 28

    /// Corner radius of meal row cards.
    static let mealRowCornerRadius: CGFloat = 22

    // MARK: - Add meal (v2) tokens

    /// Text and icons on blush surfaces; deep enough for 4.5:1 contrast.
    static let accentText = adaptive(light: "#9C3431", dark: "#F09A96")

    /// Primary action fill: the coral darkened 20% toward black, so a
    /// white label passes 4.5:1 on it (≈5.1:1).
    static let primaryButtonFill = adaptive(light: "#B64D48", dark: "#B64D48")

    /// Hairline border of unselected suggestion chips and the input card.
    static let chipBorder = adaptive(light: "#EDE3DB", dark: "#463039")
}

extension Font {
    /// Serif display type on a Dynamic Type text style, so sizes scale.
    static func homeSerif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}
