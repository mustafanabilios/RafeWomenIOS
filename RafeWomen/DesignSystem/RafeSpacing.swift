//
//  RafeSpacing.swift
//  RafeWomen
//
//  Spacing and corner-radius rhythm for the Rafe design system.
//

import SwiftUI

enum RafeSpacing {
    /// Tight spacing inside a single element.
    static let xs: CGFloat = 8
    /// Spacing between related elements.
    static let s: CGFloat = 12
    /// Default padding inside cards and between groups.
    static let m: CGFloat = 16
    /// Spacing between sections.
    static let l: CGFloat = 24
    /// Screen-level horizontal margins.
    static let xl: CGFloat = 32
    /// Large breathing room, e.g. around hero content.
    static let xxl: CGFloat = 48

    /// Corner radius of standard cards, resolved from the selected theme.
    static var cardCornerRadius: CGFloat { ThemeStore.shared.shapes.cardRadius }
    /// Corner radius of pill-shaped buttons.
    static let buttonCornerRadius: CGFloat = 28
}

extension View {
    /// Applies the standard Rafe card treatment: elevated surface,
    /// soft border, calm rounded corners.
    func rafeCard() -> some View {
        self
            .padding(RafeSpacing.m)
            .background(RafeColor.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                    .stroke(RafeColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
    }
}
