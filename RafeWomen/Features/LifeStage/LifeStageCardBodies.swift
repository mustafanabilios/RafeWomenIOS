//
//  LifeStageCardBodies.swift
//  RafeWomen
//
//  Placeholder bodies for the life-stage mini-app cards. Parts 3-5
//  replace these with the real cycle, pregnancy and nursing content.
//

import SwiftUI

/// Placeholder body — Part 3 fills this with the cycle mini-app card.
struct CycleCardBody: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Cycle")
                .font(.homeSerif(.title2, .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Your cycle overview will live here.")
                .font(.rafeFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

/// Placeholder body — Part 4 fills this with the pregnancy mini-app card.
struct PregnancyCardBody: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pregnancy")
                .font(.homeSerif(.title2, .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Your pregnancy week overview will live here.")
                .font(.rafeFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

/// Placeholder body — Part 5 fills this with the nursing mini-app card.
struct NursingCardBody: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Nursing")
                .font(.homeSerif(.title2, .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Your nursing overview will live here.")
                .font(.rafeFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

#Preview("Life-stage cards") {
    VStack(spacing: 16) {
        LifeStageCardContainer(stage: .cycle, profile: nil)
        LifeStageCardContainer(stage: .pregnant, profile: nil)
        LifeStageCardContainer(stage: .breastfeeding, profile: nil)
    }
    .padding(Theme.screenPadding)
    .background(Theme.background)
}