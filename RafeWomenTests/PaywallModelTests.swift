import Foundation
import Testing
@testable import RafeWomen

@MainActor
struct PaywallModelTests {
    private func freshDefaults() -> UserDefaults {
        let name = "PaywallModelTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func existingUsersAreNeverLocked() {
        let defaults = freshDefaults()
        #expect(PaywallModel.assigned(in: defaults) == nil)
        #expect(!PaywallModel.locksApp(in: defaults))
    }

    @Test func flagDecidesOnceAndIsSaved() {
        let defaults = freshDefaults()
        #expect(PaywallModel.resolveAtOnboardingEnd(defaults: defaults, flag: { "test" }) == .test)
        // A later answer can't flip her.
        #expect(PaywallModel.resolveAtOnboardingEnd(defaults: defaults, flag: { "control" }) == .test)
        #expect(PaywallModel.locksApp(in: defaults))
    }

    @Test func noFlagMeansControl() {
        let defaults = freshDefaults()
        #expect(PaywallModel.resolveAtOnboardingEnd(defaults: defaults, flag: { nil }) == .control)
        #expect(PaywallModel.assigned(in: defaults) == .control)
        #expect(!PaywallModel.locksApp(in: defaults))
    }

    @Test func overrideShowsButNeverLocks() {
        let defaults = freshDefaults()
        defaults.set(PaywallModel.test.rawValue, forKey: PaywallModel.overrideKey)
        #expect(PaywallModel.resolveAtOnboardingEnd(defaults: defaults, flag: { "control" }) == .test)
        #expect(PaywallModel.assigned(in: defaults) == nil)
        #expect(!PaywallModel.locksApp(in: defaults))
    }

    @Test func trialDaysLeftCountsWholeDays() {
        let soon = RafeTrial(productID: HardPaywallProducts.yearlyTrial, endsAt: .now.addingTimeInterval(3600), willRenew: true)
        let full = RafeTrial(productID: HardPaywallProducts.yearlyTrial, endsAt: .now.addingTimeInterval(3 * 24 * 3600 - 60), willRenew: true)
        #expect(soon.daysLeft == 1)
        #expect(full.daysLeft == 3)
    }

    @Test func trialProductMakesHerPro() {
        #expect(SubscriptionCenter.storeKitProductIDs.contains(HardPaywallProducts.yearlyTrial))
        #expect(SubscriptionCenter.storeKitProductIDs.contains(HardPaywallProducts.monthly))
    }
}
