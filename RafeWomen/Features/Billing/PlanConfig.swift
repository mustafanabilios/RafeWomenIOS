import Foundation

/// OWNER-EDITABLE CONTROL PANEL. The only place limits & plan rules live.
/// • Raise a free limit: change the number here. Nothing else in the app changes.
/// • Add a Pro feature: add a case to ProFeature (Entitlements.swift) and gate
///   its entry point with Gate.require(.yourCase). The paywall benefit list
///   rebuilds itself from ProFeature.allCases — no paywall edits needed.
///
/// Values below are the AUDITED current behaviour, so wiring this in changed
/// nothing for a free or a Pro user.
enum PlanConfig {
    /// Free AI meal analyses per ISO week — the window the app has always used.
    static var freeAIAnalysesPerWeek = 5
    /// Free AI meal analyses per calendar day; nil = the weekly window alone.
    static var freeAIAnalysesPerDay: Int? = nil
    /// Free water logs per day; nil = unlimited.
    static var freeWaterLogsPerDay: Int? = nil
    /// Free diary / PDF exports per month. 0 = Pro only, as shipped today.
    static var freeExportsPerMonth: Int? = 0
    /// Free Meadow history days. Pro gets the last 60 days.
    static var freeMeadowHistoryDays = 10
    /// true = the Summary card is free (computed on freeMeadowHistoryDays),
    /// the other four cards are Pro. false = the whole deck is Pro.
    static var insightsDeckSummaryFree = true
    /// Taste-then-gate scans for the camera and the barcode.
    static var tasteScans = 3
    /// Free saved meals cap. Pro is unlimited.
    static var freeSavedMealsCap = 5
    /// The frozen GateConfig reads this name; it is the same single number.
    static var savedMeals: Int { freeSavedMealsCap }
    /// The one free bloom ceremony, on this seed day.
    static var ceremonyGiftDay = 2
    /// Pro required for a turbo analysis path. No turbo path ships yet; when one
    /// lands, add ProFeature.aiTurbo back and gate its entry point.
    static var turboRequiresPro = true
    /// Premium themes require Pro OR the level unlock already granted by Levels.
    static var premiumThemesRequirePro = true

    /// The task-spec names, kept as thin aliases so both readings agree.
    static var freeAIAnalysesPerDayOrWeekly: Int { freeAIAnalysesPerWeek }
}
