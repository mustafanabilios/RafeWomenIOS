import SwiftUI
extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF)/255,
                  green: Double((hex >> 8) & 0xFF)/255,
                  blue: Double(hex & 0xFF)/255, opacity: 1)
    }
    private static func rgb(_ hex: UInt) -> UIColor {
        UIColor(red: CGFloat((hex>>16)&0xFF)/255, green: CGFloat((hex>>8)&0xFF)/255,
                blue: CGFloat(hex&0xFF)/255, alpha: 1)
    }
    // Pine & Petal · adaptive (light / dark)
    static let rafeLinen   = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x0F1F1C) : rgb(0xF6F1EA) })
    static let rafeOat     = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x1B2B27) : rgb(0xEBE2D6) })
    static let rafeSurf    = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x22332E) : rgb(0xF6F1EA) })
    static let rafeStroke  = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0xF2EEE6) : rgb(0x1F3A34) })
    static let rafeSub     = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0xA9BDB5) : rgb(0x506259) })
    static let rafeBrand   = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x8FD6BA) : rgb(0x2F6B5A) })
    static let rafeOnBrand = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x0F1F1C) : rgb(0xFFFFFF) })
    static let rafeTrack   = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x2A3B36) : rgb(0xD8CDBD) })
    static let rafeDisabled = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x2A3B36) : rgb(0xA9BDB5) })
    // Fixed in both modes (brand rule)
    static let rafeAccent     = Color(hex: 0xE8A3AE)                    // Petal
    static let rafeAccentSoft = Color(hex: 0xE8A3AE).opacity(0.30)
    static let rafeSelCard = Color(UIColor { $0.userInterfaceStyle == .dark
        ? rgb(0xE8A3AE).withAlphaComponent(0.12) : rgb(0xE8A3AE).withAlphaComponent(0.16) })
    static let rafeButter  = Color(hex: 0xF2D78C)
    static let rafeAqua    = Color(hex: 0x9DD4DB)
    static let rafePeri    = Color(hex: 0xA9B7E8)
    static let rafeClay    = Color(hex: 0xC96B5B)   // over-goal, icons & large text only
    static let rafeBerry   = Color(hex: 0xB3365A)   // errors only, never calories/macros
    static let rafeRing1   = Color.rafeBrand
    static let rafeRing2   = Color.rafeAqua

    // Rafe vector logo palette
    static let rafePlum  = Color(hex: 0x3E2130)
    static let rafeSage  = Color(hex: 0xA9BBA0)
    static let rafeCoral = Color(hex: 0xE4695E)
    static let rafeLogoR  = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0xF2EEE6) : rgb(0x3E2130) })
    static let rafeLogoWave = Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(0x24342E) : rgb(0xE7DCCD) })
    static let rafeLogoOutline = Color(UIColor { $0.userInterfaceStyle == .dark
        ? rgb(0xF2EEE6).withAlphaComponent(0.38) : rgb(0x1F3A34).withAlphaComponent(0.38) })
}