//
//  InsightsPlaceholderView.swift
//  RafeWomen
//
//  Polished placeholder for the Insights tab. The real weekly trends
//  and stage-aware insights arrive with their own feature.
//

import SwiftUI

struct InsightsPlaceholderView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RafeSpacing.l) {
                RafeSectionHeader(
                    title: "Insights",
                    subtitle: "Patterns from your own meals, kept on your device."
                )

                RafeEmptyState(
                    iconName: "chart.bar",
                    title: "Your patterns are on the way",
                    message: "Once you start logging meals, weekly energy and macro trends will gather here."
                )

                RafeInfoNote(
                    iconName: "lock",
                    text: "Everything in Insights is computed locally from your own log. Nothing about you, your meals or your health leaves this device."
                )
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.top, RafeSpacing.m)
            .padding(.bottom, 130)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
    }
}

#Preview {
    InsightsPlaceholderView()
}
