//
//  RafeAnalytics.swift
//  RafeWomen
//
//  Product analytics for A/B tests (PostHog, EU cloud). Anonymous by
//  design: no name, no account, no identify call, no session replay, no
//  automatic screen or tap capture. Events say which screen, which layout,
//  how long and whether a meal got logged; never what she ate, her cycle,
//  pregnancy, weight or any other health detail.
//

import Foundation
import PostHog

enum RafeAnalytics {
    /// The project's public ingestion token: it can only send events.
    private static let projectToken = "phc_CFqfLe5xz9NN6KAGPJzPjrfmZkCwyxUKZhAGLDXUbN4K"
    private static let host = "https://eu.i.posthog.com"

    private(set) static var isStarted = false

    /// TestFlight installs carry a flag so their events can be filtered out
    /// of real results.
    static var isTestFlight: Bool {
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }

    static func start() {
        guard !isStarted else { return }
        #if DEBUG
        // Simulator and debug runs never send anything.
        return
        #else
        let config = PostHogConfig(apiKey: projectToken, host: host)
        config.captureScreenViews = false
        config.captureApplicationLifecycleEvents = true
        config.sessionReplay = false
        PostHogSDK.shared.setup(config)
        PostHogSDK.shared.register([
            "is_testflight": isTestFlight,
            // Which paywall model she got at the end of onboarding, on every
            // event, so every test can be read per paywall model too.
            "paywall_model": PaywallModel.assigned?.rawValue ?? "none",
        ])
        isStarted = true
        #endif
    }

    /// Adds properties to every later event.
    static func register(_ properties: [String: Any]) {
        guard isStarted else { return }
        PostHogSDK.shared.register(properties)
    }

    static func capture(_ event: String, _ properties: [String: Any] = [:]) {
        guard isStarted else { return }
        PostHogSDK.shared.capture(event, properties: properties)
    }

    /// The variant of an experiment, as PostHog assigned it. Reading it is
    /// what counts her into the test, so call it only where the variant is
    /// actually shown. Nil until the flags have arrived (or analytics is
    /// off): she then sees the current design and is not counted.
    static func variant(_ experiment: RafeExperiment) -> String? {
        guard isStarted else { return nil }
        return PostHogSDK.shared.getFeatureFlag(experiment.rawValue) as? String
    }

    /// A plain on/off flag. Nil until PostHog has answered, or when it has
    /// no such flag, so the caller can leave things as they are.
    static func switchValue(_ flag: String) -> Bool? {
        guard isStarted else { return nil }
        return PostHogSDK.shared.getFeatureFlag(flag) as? Bool
    }
}

/// Experiments, by their PostHog feature-flag key.
enum RafeExperiment: String {
    case addMealLayout = "add-meal-layout"
    case paywallModel = "paywall-model"
}

/// The two Add meal layouts under test. PostHog's default variant keys.
enum AddMealLayout: String, CaseIterable {
    case control
    case test

    /// A forced layout for checking both on TestFlight (Diagnostics).
    static let overrideKey = "rafe.ab.addMealLayout"

    /// PostHog's answer, kept for the rest of the run once it has one, so
    /// the flag is read (and she is counted) once, not on every redraw.
    private static var assigned: AddMealLayout?

    /// Which layout this opening shows, and whether it counts in the test.
    static func resolve(defaults: UserDefaults = .standard) -> (layout: AddMealLayout, counted: Bool) {
        if let forced = defaults.string(forKey: overrideKey).flatMap(AddMealLayout.init(rawValue:)) {
            return (forced, false)
        }
        if let assigned { return (assigned, true) }
        guard let value = RafeAnalytics.variant(.addMealLayout),
              let layout = AddMealLayout(rawValue: value) else {
            return (.control, false)
        }
        assigned = layout
        return (layout, true)
    }
}
