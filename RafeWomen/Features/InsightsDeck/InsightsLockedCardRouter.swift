import Foundation

@MainActor
enum InsightsLockedCardRouter {
    static func presentPaywall(using coordinator: PaywallCoordinator) {
        coordinator.present(.insights)
    }
}
