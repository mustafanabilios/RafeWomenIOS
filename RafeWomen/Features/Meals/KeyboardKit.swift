import SwiftUI
import UIKit

final class KeyboardMetrics: ObservableObject {
    static let shared = KeyboardMetrics()
    @Published var height: CGFloat = 0
    private init() {
        let c = NotificationCenter.default
        c.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] n in
            let h = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0
            let safe = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.intersection(UIScreen.main.bounds).height ?? h
            withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.86)) { self?.height = safe }
        }
        c.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.86)) { self?.height = 0 }
        }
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
