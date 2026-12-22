import SwiftUI

struct RafeSegmentedControl: View {
    @Binding var selection: SixtyDaysMode
    @Namespace private var thumbNamespace

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(Theme.surfaceInset)
                .overlay(Capsule(style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))

            Capsule(style: .continuous)
                .fill(Theme.surface)
                .overlay(Capsule(style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.8))
                .frame(width: 90, height: 30)
                .matchedGeometryEffect(id: "sixty-days-thumb", in: thumbNamespace)
                .offset(x: selection == .garden ? 3 : 95)
                .shadow(color: Theme.shadow.opacity(0.35), radius: 4, y: 1)

            HStack(spacing: 0) {
                segment(.garden)
                segment(.rhythm)
            }
        }
        .frame(width: 188, height: 36)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose a sixty-day view")
    }

    private func segment(_ mode: SixtyDaysMode) -> some View {
        Button {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
                selection = mode
            }
        } label: {
            Text(mode.title)
                .font(.rafeSans(12, selection == mode ? .semibold : .medium))
                .foregroundStyle(selection == mode ? Theme.textPrimary : Theme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
        .accessibilityAddTraits(selection == mode ? .isSelected : [])
    }
}
