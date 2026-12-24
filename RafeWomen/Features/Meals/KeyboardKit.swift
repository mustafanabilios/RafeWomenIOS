import SwiftUI
import UIKit

final class KeyboardMetrics: ObservableObject {
    static let shared = KeyboardMetrics()
    @Published var height: CGFloat = 0
    /// The keyboard's top edge in the app's own window, for a sheet that
    /// floats in the middle of an iPad and is only partly covered.
    @Published private(set) var top: CGFloat?
    private init() {
        let c = NotificationCenter.default
        c.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] n in
            let h = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0
            let safe = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.intersection(UIScreen.main.bounds).height ?? h
            // Delivered on the main queue, as asked above.
            let top = MainActor.assumeIsolated { Self.topInWindow(n) }
            withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.86)) {
                self?.height = safe
                self?.top = top
            }
        }
        c.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.86)) {
                self?.height = 0
                self?.top = nil
            }
        }
    }

    /// The keyboard speaks in screen points; a window on iPad or beside
    /// another app on a Duo doesn't start where the screen does.
    @MainActor
    private static func topInWindow(_ notification: Notification) -> CGFloat? {
        guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) else { return nil }
        return window.convert(frame, from: window.screen.coordinateSpace).minY
    }
}

struct KeyboardTapDismiss: ViewModifier {
    func body(content: Content) -> some View { content.background(TapCatcher()) }
    private struct TapCatcher: UIViewRepresentable {
        func makeCoordinator() -> Coordinator { Coordinator() }
        func makeUIView(context: Context) -> UIView { UIView() }
        func updateUIView(_ view: UIView, context: Context) {
            guard let window = view.window, context.coordinator.gesture?.view !== window else { return }
            let g = UITapGestureRecognizer(target: context.coordinator,
                                           action: #selector(Coordinator.resign))
            g.cancelsTouchesInView = false
            g.delegate = context.coordinator
            window.addGestureRecognizer(g)
            context.coordinator.gesture = g
        }
        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            weak var gesture: UITapGestureRecognizer?
            @objc func resign() {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                to: nil, from: nil, for: nil)
            }
            func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
                !(touch.view is UITextField || touch.view is UITextView)
            }
        }
    }
}
