//
//  RafeColors.swift
//  RafeWomen
//
//  Semantic color tokens for the Rafe design system.
//  Every token adapts between light and dark mode so views never
//  hardcode raw colors themselves.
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

/// The Rafe Women palette. Light values follow the brand brief
/// (warm ivory, deep plum, coral, muted sage); dark values are tuned
/// equivalents that keep the same hierarchy and calm mood.
enum RafeColor {
    private static func adaptive(light: String, dark: String) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }

    /// Warm ivory page background (#F8F4F0 in light mode).
    static let background = adaptive(light: "#F8F4F0", dark: "#1B1016")

    /// White elevated card surface (#FFFFFF in light mode).
    static let surface = adaptive(light: "#FFFFFF", dark: "#2A1B24")

    /// Soft neutral border (#E7E0DC in light mode).
    static let border = adaptive(light: "#E7E0DC", dark: "#3B2A35")

    /// Deep plum primary text (#321526 in light mode).
    static let textPrimary = adaptive(light: "#321526", dark: "#F6EEF2")

    /// Muted secondary text derived from the plum family.
    static let textSecondary = adaptive(light: "#77606B", dark: "#C9B2BD")

    /// Coral primary action (#E96563 in light mode).
    static let coral = adaptive(light: "#E96563", dark: "#F2807E")

    /// Soft coral wash for tinted icon chips and highlights.
    static let coralSoft = adaptive(light: "#FCEAE9", dark: "#42262E")

    /// Muted sage contextual accent (#B7C3B0 in light mode).
    static let sage = adaptive(light: "#B7C3B0", dark: "#9CAE94")

    /// Soft sage wash for calm, contextual surfaces.
    static let sageSoft = adaptive(light: "#EFF3EC", dark: "#273129")

    /// Soft plum wash used for warm informational accents.
    static let plumSoft = adaptive(light: "#F3EAF4", dark: "#3A2740")
}
