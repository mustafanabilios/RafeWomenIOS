import SwiftUI

enum RafeTab: String, CaseIterable {
    case home = "Home", insights = "Insights", you = "You"
    var icon: String {
        switch self {
        case .home:     return "house.fill"
        case .insights: return "chart.bar.fill"
        case .you:      return "person.fill"
        }
    }
}

extension Color {
    init(hex: UInt) {
        self.init(.sRGB,
                  red:   Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8)  & 0xFF) / 255,
                  blue:  Double( hex        & 0xFF) / 255,
                  opacity: 1)
    }
    static let rafeInk      = Color(hex: 0x1E5C4F)
    static let rafePink     = Color(hex: 0xE48CA0)
    static let rafePinkSoft = Color(hex: 0xE48CA0).opacity(0.42)
    static let rafeBG       = Color(hex: 0xEFECE6)
}

extension View {
    @ViewBuilder func rafeGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.5), lineWidth: 1))
        }
    }
    @ViewBuilder func rafeGlassCircle(tint: Color) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint), in: Circle())
        } else {
            self.background(Circle().fill(tint.opacity(0.92)))
                .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
        }
    }
}

struct LiquidGlassBar: View {
    @Binding var selection: RafeTab
    var onAdd: () -> Void
    @Namespace private var pillNS

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(RafeTab.allCases, id: \.self) { tab in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            selection = tab
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 17, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: selection == tab ? .bold : .medium))
                        }
                        .foregroundStyle(Color.rafeInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background {
                            if selection == tab {
                                Capsule().fill(Color.rafePinkSoft)
                                    .matchedGeometryEffect(id: "pill", in: pillNS)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 64)
            .rafeGlassCapsule()

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Color.rafePink))
                            .overlay(Circle().stroke(Color.rafeBG, lineWidth: 2))
                            .offset(x: 4, y: -4)
                    }
            }
            .rafeGlassCircle(tint: Color.rafeInk)
        }
        .padding(.horizontal, 20)
    }
}