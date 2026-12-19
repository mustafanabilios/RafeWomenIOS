//
//  PaywallModelTestSection.swift
//  RafeWomen
//
//  Hidden Diagnostics rows (long-press App Icon in You) for the paywall
//  test: force which paywall onboarding shows, and preview the hard
//  paywall and the resting garden on TestFlight. Forcing never counts in
//  the results and never locks the app.
//
//  The previews are presented by the Diagnostics sheet itself (see
//  WaterDiagnosticsSheet), never from this Section.
//

import SwiftUI

enum PaywallPreview: String, Identifiable {
    case paywall
    case resting
    var id: String { rawValue }
}

struct PaywallModelTestSection: View {
    @Binding var preview: PaywallPreview?
    @AppStorage(PaywallModel.overrideKey) private var forced = ""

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
            Button("Preview the hard paywall") { preview = .paywall }
            Button("Preview the resting garden") { preview = .resting }
        } header: {
            Text("Paywall test")
        } footer: {
            Text("Only fresh installs are assigned, at the end of onboarding. The picker changes what onboarding shows on this phone; previews and forced choices are never counted. Purchases here use the TestFlight sandbox.")
        }
    }
}

/// The screen a preview opens.
struct PaywallPreviewScreen: View {
    let preview: PaywallPreview
    var onClose: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData

    var body: some View {
        switch preview {
        case .paywall:
            HardPaywallView(
                source: "diagnostics",
                name: YouLogic.displayName(data),
                onLeave: onClose,
                onFinish: onClose
            )
        case .resting:
            GardenRestingView(onClose: onClose)
        }
    }
}
