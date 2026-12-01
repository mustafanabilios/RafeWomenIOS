import Foundation
enum FeatureFlags {
    /// Apple Health sync for the life-stage cards. Cycle sync is the
    /// finished implementation (Part 7); pregnancy and nursing stay
    /// behind their own flag until they ship as full syncs.
    static let healthSyncEnabled = true
    static let healthSyncPregnancyNursingEnabled = false
    /// New living onboarding. Flip to false to instantly restore the old flow.
    static let onboardingV2 = true

    // MARK: - Barcode lookups

    /// New barcode pipeline (user memory → cache → Open Food Facts → USDA).
    /// false = the legacy ProductLookup path exactly as before.
    static let barcodePipelineV2 = true
    /// Open Food Facts as a source inside the V2 pipeline. false = USDA only.
    static let openFoodFactsSource = true
    /// On-device nutrition-label photo OCR for products nobody knows (Part 2).
    static let nutritionLabelOCR = true
    /// Opt-in contribution to Open Food Facts. Phase 2, keep false.
    static let openFoodFactsContribution = false
    /// DEBUG only: read OFF from staging instead of production. Default false,
    /// because the staging database lacks most real products.
    static let openFoodFactsStagingInDebug = false

    // MARK: - Insights Deck

    /// Insights Deck. false = route to the existing InsightsV2View.
    /// on for QA; flip back to false for an instant rollback.
    static let insightsDeck = true
}