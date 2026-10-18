import Foundation
enum FeatureFlags {
    /// Apple Health sync for the life-stage cards. Cycle sync is the
    /// finished implementation (Part 7); pregnancy and nursing stay
    /// behind their own flag until they ship as full syncs.
    static let healthSyncEnabled = true
    static let healthSyncPregnancyNursingEnabled = false
    /// New living onboarding. Flip to false to instantly restore the old flow.
    static let onboardingV2 = true
}