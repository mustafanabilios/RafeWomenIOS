import SwiftUI

extension Color {
    static let rafeStroke = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(Color(hex: 0xF4ECE4))
                                       : UIColor(Color(hex: 0x1E5C4F))
    })
    static let rafeAccent = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(Color(hex: 0xF2A9B8))
                                       : UIColor(Color(hex: 0xE48CA0))
    })
    static let rafeAccentSoft = Color(UIColor { tc in
        let base = tc.userInterfaceStyle == .dark ? UIColor(Color(hex: 0xF2A9B8))
                                                  : UIColor(Color(hex: 0xE48CA0))
        return base.withAlphaComponent(0.40)
    })
}