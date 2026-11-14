import SwiftUI

extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }

    private static func rgb(_ hex: UInt) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    // Existing call-site names now resolve through the selected semantic palette.
    static var rafeLinen: Color { Theme.background }
    static var rafeOat: Color { Theme.surface }
    static var rafeSurf: Color { Theme.surfaceInset }
    static var rafeStroke: Color { Theme.textPrimary }
    static var rafeSub: Color { Theme.textSecondary }
    static var rafeBrand: Color { Theme.accent }
    static var rafeOnBrand: Color { Theme.onPrimary }
    static var rafeGlass: Color { Theme.surfaceInset.opacity(0.82) }
    static var rafeRaise: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? rgb(0x1E332E) : rgb(0xF2ECE3)
        })
    }
    static var rafeOnPetal: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? rgb(0x2A1620) : rgb(0x4A2530)
        })
    }
    static var rafeSeed: Color { Theme.accentWarm }
    static var rafeOnAccent: Color { Theme.onPrimary }
    static var rafeInk: Color { rafeStroke }
    static var rafeMint: Color { Theme.accent }
    static var rafeHairline: Color { Theme.hairline }
    static var rafeTrack: Color { Theme.track }
    static var rafeDisabled: Color { Theme.textSecondary.opacity(0.42) }
    static var rafeAccent: Color { Theme.petal }
    static var rafeAccentSoft: Color { Theme.petal.opacity(0.30) }
    static var rafeSelCard: Color { Theme.petal.opacity(0.16) }
    static var rafeButter: Color { Theme.butter }
    static var rafeAqua: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? rgb(0x8FD8E0) : rgb(0x7CC7D2)
        })
    }
    static var rafeAquaDeep: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? rgb(0x7CC7D2) : rgb(0x2C6E7A)
        })
    }
    static var rafePeri: Color { Theme.periwinkle }
    static var rafeClay: Color { Theme.coralClay }
    static var rafeBerry: Color { Theme.berryAlert }
    static var rafeRing1: Color { Theme.accent }
    static var rafeRing2: Color { Theme.aquaMist }

    // Rafe vector logo palette remains artwork-specific.
    static let rafePlum = Color(hex: 0x3E2130)
    static let rafeSage = Color(hex: 0xA9BBA0)
    static let rafeCoral = Color(hex: 0xE4695E)
    static var rafeLogoR = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0xF2EEE6) : rgb(0x3E2130) })
    static var rafeLogoWave = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x24342E) : rgb(0xE7DCCD) })
    static var rafeLogoOutline = Color(UIColor {
        $0.userInterfaceStyle == .dark
            ? rgb(0xF2EEE6).withAlphaComponent(0.38)
            : rgb(0x1F3A34).withAlphaComponent(0.38)
    })
}
