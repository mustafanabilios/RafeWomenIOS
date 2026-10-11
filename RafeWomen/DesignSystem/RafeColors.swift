//
//  RafeColors.swift
//  RafeWomen
//
//  Legacy token names over the Pine & Petal catalog palette. Kept as
//  thin aliases because one domain descriptor (LifeStage) still names
//  them; every value resolves to a Theme catalog color, so there is no
//  hex anywhere.
//

import SwiftUI

enum RafeColor {
    /// App background — Theme.background (Linen / Night Pine).
    static let background = Theme.background

    /// Card surface — Theme.surface (Oat / Deep Moss).
    static let surface = Theme.surface

    /// Hairline borders and dividers — Theme.hairline.
    static let border = Theme.hairline

    /// Primary text — Theme.textPrimary.
    static let textPrimary = Theme.textPrimary

    /// Secondary text — Theme.textSecondary.
    static let textSecondary = Theme.textSecondary

    /// Brand accent — Theme.accent (Moss / Mint Glow).
    static let coral = Theme.accent

    /// Highlight fill — Theme.petal (content on it must be onPetal).
    static let coralSoft = Theme.petal

    /// Brand accent — Theme.accent.
    static let sage = Theme.accent

    /// Neutral inset — Theme.surfaceInset.
    static let sageSoft = Theme.surfaceInset

    /// Highlight fill — Theme.petal.
    static let plumSoft = Theme.petal
}
