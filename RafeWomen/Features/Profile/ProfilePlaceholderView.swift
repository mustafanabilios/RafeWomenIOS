//
//  ProfilePlaceholderView.swift
//  RafeWomen
//
//  Polished placeholder for the Profile tab. Full profile editing
//  arrives with its own feature.
//

import SwiftUI
import SwiftData

struct ProfilePlaceholderView: View {

    @Environment(\.modelContext) private var modelContext
    @State private var stage: LifeStage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RafeSpacing.l) {
                RafeSectionHeader(
                    title: "Profile",
                    subtitle: "Your body data, life stage and preferences live here."
                )

                if let stage {
                    RafeStageCard(
                        title: stage.title,
                        subtitle: stage.shortDescription,
                        iconName: stage.iconName,
                        accent: stage.accentColor,
                        accentSoft: RafeColor.sageSoft
                    )
                } else {
                    RafeEmptyState(
                        iconName: "person",
                        title: "Your profile",
                        message: "Body data, life stage and goal settings arrive with the next update."
                    )
                }

                RafeInfoNote(
                    iconName: "leaf",
                    text: "Rafe gives educational estimates, never medical advice. Your clinician's guidance always comes first."
                )
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.top, RafeSpacing.m)
            .padding(.bottom, 130)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
        .task {
            let profile = try? ProfileRepository(modelContext: modelContext).fetchActiveProfile()
            stage = profile?.activeLifeStage
        }
    }
}

#Preview {
    ProfilePlaceholderView()
        .modelContainer(try! SampleData.makePreviewContainer())
}
