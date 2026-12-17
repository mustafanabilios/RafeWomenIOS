//
//  AddMealLayoutTestSection.swift
//  RafeWomen
//
//  Hidden Diagnostics row (long-press App Icon in You): force Add meal's
//  layout A or B to check both on TestFlight. A forced layout is never
//  counted in the experiment.
//

import SwiftUI

struct AddMealLayoutTestSection: View {
    @AppStorage(AddMealLayout.overrideKey) private var forced = ""

    var body: some View {
        Section {
            Picker("Add meal layout", selection: $forced) {
                Text("As assigned").tag("")
                Text("A · current").tag(AddMealLayout.control.rawValue)
                Text("B · new").tag(AddMealLayout.test.rawValue)
            }
            LabeledContent("Assigned by PostHog") {
                Text(assignedText)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("A/B test")
        } footer: {
            Text("Forcing a layout lets you see it; forced openings are never counted in the results. Takes effect the next time Add meal opens.")
        }
    }

    private var assignedText: String {
        guard RafeAnalytics.isStarted else { return "Analytics off (debug build)" }
        return RafeAnalytics.variant(.addMealLayout) ?? "Not loaded yet"
    }
}
