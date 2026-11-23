import SwiftUI

/// A horizontally snapping carousel that keeps the focused item centered.
/// Content supplies its own card appearance; this view owns only scrolling,
/// centering, and the shared motion treatment.
struct RafeSnapCarousel<Item: Identifiable & Hashable, Content: View>: View {
    let items: [Item]
    @Binding var selection: Item?
    let itemSize: CGSize
    var spacing: CGFloat = 14
    var verticalPadding: CGFloat = 18
    var edgeToEdgeInset: CGFloat = 0
    var reduceMotion = false
    var scaleAmount: CGFloat = 0.14
    var tiltDegrees: Double = 5
    var opacityDrop: Double = 0.35
    @ViewBuilder let content: (Item) -> Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                LazyHStack(spacing: spacing) {
                    ForEach(items) { item in
                        content(item)
                            .frame(width: itemSize.width, height: itemSize.height)
                            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                view
                                    .scaleEffect(reduceMotion ? 1 : 1 - scaleAmount * abs(phase.value))
                                    .rotationEffect(.degrees(reduceMotion ? 0 : phase.value * tiltDegrees))
                                    .opacity(1 - opacityDrop * abs(phase.value))
                            }
                            .id(item)
                    }
                }
                .padding(.vertical, verticalPadding)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selection)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, max(0, (geometry.size.width - itemSize.width) / 2), for: .scrollContent)
            .frame(height: itemSize.height + verticalPadding * 2)
        }
        .frame(height: itemSize.height + verticalPadding * 2)
        .padding(.horizontal, -edgeToEdgeInset)
    }
}

/// Page indicators for a `RafeSnapCarousel`; decorative and hidden from VoiceOver.
struct RafeCarouselDots<Item: Identifiable & Hashable>: View {
    let items: [Item]
    let selection: Item?
    let activeColor: Color
    let inactiveColor: Color
    var reduceMotion = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in
                Capsule()
                    .fill(item == selection ? activeColor : inactiveColor)
                    .frame(width: item == selection ? 22 : 6, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: selection)
        .accessibilityHidden(true)
    }
}
