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
    var onTalk: () -> Void = {}
    var mealsToday: Int = 0

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(RafeTab.allCases, id: \.self) { tab in
                    Button {
                        if selection != tab { RafeFeedback.haptic(.selection) }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            selection = tab
                        }
                    } label: {
                        VStack(spacing: 3) {
                            RafeTabIcon(tab: tab, active: selection == tab)
                                .overlay(alignment: .topTrailing) {
                                    if tab == .insights {
                                        PetalBadge(count: mealsToday)
                                            .offset(x: 5, y: -4)
                                    }
                                }
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: selection == tab ? .bold : .medium))
                        }
                        .foregroundStyle(selection == tab ? Theme.accent : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 64)
            .rafeGlassCapsule()

            Image(systemName: "plus")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.rafeOnBrand)
                .frame(width: 64, height: 64)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.rafeAccent))
                        .overlay(Circle().stroke(Color.rafeLinen, lineWidth: 2))
                        .offset(x: 4, y: -4)
                }
                .rafeGlassCircle(tint: Color.rafeBrand)
                .overlay(Circle().strokeBorder(Color.rafeOnBrand.opacity(0.24), lineWidth: 1))
                .shadow(color: Color.rafeBrand.opacity(0.28), radius: 10, y: 4)
                .contentShape(Circle())
                .gesture(
                    LongPressGesture(minimumDuration: 0.48)
                        .exclusively(before: TapGesture())
                        .onEnded { value in
                            switch value {
                            case .first(true): onTalk()
                            case .second(()): onAdd()
                            default: break
                            }
                        }
                )
                .accessibilityElement()
                .accessibilityLabel(Text("Add meal"))
                .accessibilityHint(Text("Tap to add a meal. Touch and hold to talk to log."))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onAdd() }
                .accessibilityAction(named: Text("Talk to log")) { onTalk() }
        }
        .padding(.horizontal, 20)
    }
}