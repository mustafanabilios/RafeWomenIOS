import SwiftUI

extension View {
    func rafeCenteredContent(maxWidth: CGFloat = 600) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}
