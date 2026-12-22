//
//  HabitsTestSection.swift
//  RafeWomen
//
//  Diagnostics for the 1.0.8 additions: hear how the notes sound on the
//  lock screen, and see any garden visitor today without waiting for one.
//

import SwiftUI

struct HabitsTestSection: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.modelContext) private var modelContext
    @AppStorage(GardenVisitors.previewKey) private var preview = ""
    @State private var turn = 0
    @State private var status = ""

    var body: some View {
        Section {
            Button("Send three sample notes") {
                let input = RafeNotes.input(data: data, modelContext: modelContext)
                Task {
                    let sent = await RafeNotes.sendSamples(input, turn: turn)
                    turn += 3
                    status = sent ? "Lock the iPhone now. The first comes in 10 seconds." : "Notifications are off for Rafe in Settings."
                }
            }
            if !status.isEmpty { Text(status) }
            Picker("Visitor today", selection: $preview) {
                Text("As drawn").tag("")
                ForEach(GardenVisitor.allCases) { visitor in
                    Text(visitor.name).tag(visitor.rawValue)
                }
            }
        } header: {
            Text("Habits")
        } footer: {
            Text("Each tap sends three different notes. Put the visitor back to As drawn when you are done.")
        }
    }
}
