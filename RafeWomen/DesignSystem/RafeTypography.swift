//
//  RafeTypography.swift
//  RafeWomen
//
//  Theme-aware type tokens. Text styles retain Dynamic Type scaling; display
//  serif is reserved for large headings, while smaller titles use sans 600.
//

import SwiftUI

extension Font {
    static var rafeDisplay: Font { .themeSerif(.largeTitle, weight: .bold) }
    static var rafeTitle: Font { .themeSans(.title2, weight: .semibold) }
    static var rafeHeadline: Font { .themeSans(.headline, weight: .semibold) }
    static var rafeBody: Font { .themeSans(.body) }
    static var rafeSubheadline: Font { .themeSans(.subheadline) }
    static var rafeFootnote: Font { .themeSans(.footnote) }
    static var rafeWordmark: Font { .themeSerif(size: 32, weight: .semibold) }
    static func rafeSans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .themeSans(size: size, weight: weight)
    }
    static func rafeSerif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .themeSerif(size: size, weight: weight)
    }
}

extension View {
    /// Small letter-spaced eyebrow label, e.g. "NOURISH TODAY".
    func rafeEyebrow() -> some View {
        self
            .font(.themeSans(.caption, weight: .semibold))
            .tracking(2.5)
            .textCase(.uppercase)
    }
}

extension Font {
    static var rafeCardTitle: Font { .themeSans(.title3, weight: .semibold) }
    static var rafeQuote: Font { .themeSans(.title3, weight: .semibold).italic() }
}
