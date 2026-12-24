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
    /// Lets the Add meal sheet grow out of the + button.
    var growthNamespace: Namespace.ID? = nil
    /// Across the bottom, or down the side (an iPhone Duo, an open book).
    /// One bar for both, so they can never drift apart.
    var axis: Axis = .horizontal

    /// The tab the bar draws as selected. It moves with a spring while the
    /// page itself changes at once underneath.
    @State private var shown: RafeTab?
    @GestureState private var isPressingAdd = false

    private func isShown(_ tab: RafeTab) -> Bool { (shown ?? selection) == tab }

    private var isVertical: Bool { axis == .vertical }
    private var barLayout: AnyLayout {
        isVertical ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }
    private var tabsLayout: AnyLayout {
        isVertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
    }

    var body: some View {
        barLayout {
            tabsLayout {
                ForEach(RafeTab.allCases, id: \.self) { tab in
                    Button {
                        if selection != tab { RafeFeedback.haptic(.selection) }
                        withAnimation(.rafeSnap) { shown = tab }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            selection = tab
                        }
                    } label: {
                        VStack(spacing: 3) {
                            RafeTabIcon(tab: tab, active: isShown(tab))
                                .overlay(alignment: .topTrailing) {
                                    if tab == .insights {
                                        PetalBadge(count: mealsToday)
                                            .offset(x: 5, y: -4)
                                    }
                                }
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: isShown(tab) ? .bold : .medium))
                        }
                        .foregroundStyle(isShown(tab) ? Theme.accent : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .padding(.horizontal, isVertical ? 2 : 6)
                        .padding(.vertical, 5)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.rafePress)
                }
            }
            .padding(.vertical, isVertical ? 4 : 0)
            .frame(width: isVertical ? 64 : nil, height: isVertical ? nil : 64)
            .rafeGlassCapsule()
            .onChange(of: selection) { _, new in
                // Changed from elsewhere (a notification, Home's header).
                guard shown != new else { return }
                withAnimation(.rafeSnap) { shown = new }
            }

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
                .rafeGrowthSource(in: growthNamespace)
                .rafePressed(isPressingAdd, dims: false)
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
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .updating($isPressingAdd) { value, pressing, _ in
                            let distance = hypot(value.translation.width, value.translation.height)
                            pressing = distance < 40
                        }
                )
                .accessibilityElement()
                .accessibilityLabel(Text("Add meal"))
                .accessibilityHint(Text("Tap to add a meal. Touch and hold to talk to log."))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onAdd() }
                .accessibilityAction(named: Text("Talk to log")) { onTalk() }
        }
        .padding(.horizontal, isVertical ? 0 : 20)
    }
}