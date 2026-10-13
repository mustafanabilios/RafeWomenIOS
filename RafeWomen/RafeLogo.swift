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
            Text("rafe")
                .font(.system(size: size * 0.5, weight: .heavy, design: .serif))
                .foregroundStyle(Color.rafeBrand)
        }
    }
}