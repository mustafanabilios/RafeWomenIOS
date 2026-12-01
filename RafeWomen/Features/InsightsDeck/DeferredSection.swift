import SwiftUI

struct DeferredSection<Content: View>: View {
    let placeholderHeight: CGFloat
    private let content: () -> Content

    @State private var isReady = false

    init(placeholderHeight: CGFloat, @ViewBuilder content: @escaping () -> Content) {
        self.placeholderHeight = placeholderHeight
        self.content = content
    }

    var body: some View {
        Group {
            if isReady {
                content()
                    .frame(minHeight: placeholderHeight, alignment: .topLeading)
            } else {
                Color.clear
                    .frame(height: placeholderHeight)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            do {
                try await Task.sleep(for: .milliseconds(120))
                try Task.checkCancellation()
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isReady = true
                }
            } catch {
                return
            }
        }
    }
}
