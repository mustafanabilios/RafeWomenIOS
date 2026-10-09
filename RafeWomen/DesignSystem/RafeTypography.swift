//
//  RafeTypography.swift
//  RafeWomen
//
//  Type scale for Rafe. Display and title faces use the serif design
//  language from the brand, while body and controls stay on the system
//  sans face. All faces are built on semantic text styles so Dynamic
//  Type scales them automatically.
//

import SwiftUI

extension Font {
    /// Large serif display, e.g. "Welcome to Rafe Women".
    static var rafeDisplay: Font {
        .system(.largeTitle, design: .serif).weight(.bold)
    }

    /// Section titles, e.g. "Your body data".
    static var rafeTitle: Font {
        .system(.title2, design: .serif).weight(.semibold)
    }

    /// Card titles and buttons.
    static var rafeHeadline: Font {
        .system(.headline)
    }

    /// Primary reading text.
    static var rafeBody: Font {
        .system(.body)
    }

    /// Supporting copy inside cards.
    static var rafeSubheadline: Font {
        .system(.subheadline)
    }

    /// Captions, footnotes and helper text.
    static var rafeFootnote: Font {
        .system(.footnote)
    }

    /// Wordmark face; fixed because it is a brand mark, not reading text.
    static var rafeWordmark: Font {
        .system(size: 32, weight: .semibold, design: .serif)
    }
}

extension View {
    /// Small letter-spaced eyebrow label, e.g. "NOURISH TODAY".
    func rafeEyebrow() -> some View {
        self
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .tracking(2.5)
            .textCase(.uppercase)
    }
}


extension Font {
    /// Serif title inside feature and stage cards.
    static var rafeCardTitle: Font {
        .system(.title3, design: .serif).weight(.semibold)
    }

    /// Serif italic quote, e.g. the home-screen motto.
    static var rafeQuote: Font {
        .system(.title3, design: .serif).weight(.semibold).italic()
    }
}