//
//  TrialCountdownCard.swift
//  RafeWomen
//
//  Hard paywall test, screen 4: a Home card while her free trial runs.
//  It says plainly when the trial ends and lets her manage the plan in one
//  tap. "Keep my garden" just puts the card away. If she has already
//  cancelled, it says she won't be charged.
//
//  Shows only during a free trial. Control users never start one, so they
//  never see it.
//

import SwiftUI
import StoreKit

struct TrialCountdownCard: View {
    @State private var trial: RafeTrial?
    @State private var showManage = false
    @AppStorage("rafe.trial.cardDismissedFor") private var dismissedFor: Double = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Group {
            if let trial, dismissedFor != trial.endsAt.timeIntervalSince1970 {
                card(trial)
                    .padding(.top, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .task { await load() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await load() } }
        }
        .manageSubscriptionsSheet(isPresented: $showManage)
        .onChange(of: showManage) { _, isShown in
            if !isShown { Task { await load() } }
        }
    }

    private func card(_ trial: RafeTrial) -> some View {
        let total = 3
        let left = min(trial.daysLeft, total)
        let endDay = trial.endsAt.formatted(.dateTime.weekday(.wide))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your free trial")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Text(left == 1 ? "Last day" : "\(left) days left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
            }
            HStack(spacing: 8) {
                ForEach(0..<total, id: \.self) { index in
                    Capsule()
                        .fill(index < total - left + 1 ? Color.rafeAccent : Color.rafeTrack)
                        .frame(height: 6)
                }
            }
            .accessibilityHidden(true)
            Text(trial.willRenew
                 ? "It ends on \(endDay). Your yearly plan starts then, unless you cancel before."
                 : "It ends on \(endDay). You’ve cancelled, so you won’t be charged.")
                .font(.system(size: 14))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    RafeAnalytics.capture("trial_card_keep_tapped")
                    withAnimation(reduce ? nil : .rafeFade) {
                        dismissedFor = trial.endsAt.timeIntervalSince1970
                    }
                } label: {
                    Text("Keep my garden").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Capsule().fill(Color.rafeBrand))
                }
                .buttonStyle(.rafePress)
                Button {
                    RafeAnalytics.capture("trial_card_manage_tapped")
                    showManage = true
                } label: {
                    Text("Manage")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .overlay(Capsule().strokeBorder(Color.rafeHairline, lineWidth: 1))
                }
                .buttonStyle(.rafePress)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeSurf))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.rafeHairline, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func load() async {
        let snapshot = await RafeSubscriptionSnapshot.load()
        withAnimation(reduce ? nil : .rafeFade) { trial = snapshot.trial }
        await TrialReminder.sync(snapshot.trial)
    }
}
