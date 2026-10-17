import SwiftUI
/// Static brand mark. NEVER animate, tint or redraw this view.
struct RafeLogo: View {
    var size: CGFloat = 96
    var body: some View {
        if UIImage(named: "rafe-logo") != nil {
            Image("rafe-logo")
                .resizable().scaledToFit()
                .frame(width: size, height: size)
                .accessibilityLabel("Rafe")
        } else {
            ZStack {
                Circle()
                    .fill(Color.rafeBrand)
                Image(systemName: "leaf.fill")
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(Color.rafeOnBrand)
                    .rotationEffect(.degrees(-35))
            }
            .frame(width: size, height: size)
            .accessibilityLabel("Rafe logo")
        }
    }
}