import SwiftUI
extension Animation {
    static let rafeSpring = Animation.spring(response: 0.38, dampingFraction: 0.82)
    static let rafeSnap   = Animation.spring(response: 0.30, dampingFraction: 0.85)
    static let rafeDraw   = Animation.easeOut(duration: 0.9)
    static let rafeFade   = Animation.easeOut(duration: 0.45)
}
enum RafeMotion {
    static let stagger: Double = 0.08
    static let accentDelay: Double = 0.35
}