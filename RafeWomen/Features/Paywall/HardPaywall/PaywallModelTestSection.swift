//
//  PaywallModelTestSection.swift
//  RafeWomen
//
//  Hidden Diagnostics rows (long-press App Icon in You) for the paywall
//  test: force which paywall onboarding shows, and preview the hard
//  paywall and the resting garden on TestFlight. Forcing never counts in
//  the results and never locks the app.
//

import SwiftUI

struct PaywallModelTestSection: View {
    @AppStorage(PaywallModel.overrideKey) private var forced = ""
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var showPaywall = false
    @State private var showResting = false

    var body: some View {
        Section {
            Picker("Paywall at end of onboarding", selection: $forced) {
                Text("As assigned").tag("")
                Text("A · freemium").tag(PaywallModel.control.rawValue)
                Text("B · hard paywall").tag(PaywallModel.test.rawValue)
            }
            LabeledContent("Saved for this install") {
                Text(PaywallModel.assigned?.rawValue ?? "none (existing user)")
                    .foregroundStyle(.secondary)
            }
            Button("Preview the hard paywall") { showPaywall = true }
            Button("Preview the resting garden") { showResting = true }
        } header: {
            Text("Paywall test")
        } footer: {
            Text("Only fresh installs are assigned, at the end of onboarding. The picker changes what onboarding shows on this phone; previews and forced choices are never counted. Purchases here use the TestFlight sandbox.")
        }
        .fullScreenCover(isPresented: $showPaywall) {
            HardPaywallView(
                source: "diagnostics",
                name: YouLogic.displayName(data),
                onLeave: { showPaywall = false },
                onFinish: { showPaywall = false }
            )
            .rafeCenteredContent()
        }
        .fullScreenCover(isPresented: $showResting) {
            GardenRestingView(onClose: { showResting = false })
                .rafeCenteredContent()
        }
    }
}
