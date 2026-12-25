//
//  PlanRevealView.swift
//  RafeWomen
//
//  Hard paywall test, screen 1: her plan, before any price. It replaces the
//  seed ceremony at the end of onboarding for the `test` group. She sees
//  what Rafe made from her answers first; "Open my garden" leads to the
//  plans page.
//

import SwiftUI

struct PlanRevealView: View {
    var onOpen: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    var body: some View {
        OnboardingStepPage(alignment: .center) {
            HStack(spacing: 6) {
                Image(systemName: "leaf")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                Text("made from your answers").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.themeSerif(size: 13.5, weight: .medium).italic())
                    .foregroundStyle(Color.rafeBrand)
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(Color.rafeBrand.opacity(0.1)))
            .padding(.top, 26)

            Text("\(YouLogic.displayName(data)), your plan is ready")
                .font(.themeSerif(size: 28, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)

            targetRing
                .padding(.top, 22)

            VStack(spacing: 10) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    revealCard(icon: line.icon, title: line.title, text: line.text)
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 12)
                        .animation(reduce ? nil : .rafeSpring.delay(0.35 + Double(index) * 0.12), value: shown)
                }
            }
            .padding(.top, 24)

            Spacer(minLength: 16)
        } footer: {
            Button(action: onOpen) {
                Text("Open my garden").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .buttonStyle(.rafePress)

            Text("you can change any of this later")
                .font(.themeSerif(size: 14, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
                .padding(.top, 10)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            RafeAnalytics.capture("plan_reveal_viewed")
            if reduce { shown = true } else {
                withAnimation(.easeOut(duration: 0.9).delay(0.15)) { shown = true }
            }
        }
    }

    private var targetRing: some View {
        ZStack {
            Circle()
                .stroke(Color.rafeTrack, lineWidth: 14)
            Circle()
                .trim(from: 0, to: shown ? 0.75 : 0)
                .stroke(Color.rafeBrand, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(data.target.formatted())
                    .font(.system(size: 40, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.rafeStroke)
                Text("kcal a day")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
        }
        .frame(width: 184, height: 184)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your daily target: \(data.target) kilocalories")
    }

    private func revealCard(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text("\(Text(title).fontWeight(.semibold)) \(text)")
                .font(.system(size: 14.5))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.rafeSurf)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.rafeHairline, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var lines: [(icon: String, title: String, text: String)] {
        [
            stageLine,
            ("camera", "Log in seconds.", "A photo, a sentence or a barcode, and every meal grows a petal."),
            ("heart", "Gentle by design.", "No red alarms and no punishment days. Just your garden, growing."),
        ]
    }

    private var stageLine: (icon: String, title: String, text: String) {
        switch data.stage {
        case .cycle:
            let day = data.estimatedCycleDay.map { "Your cycle, day \($0)." } ?? "Your cycle."
            return ("circle.lefthalf.filled", day, "Hunger shifts through the month. Rafe explains each week and keeps your target steady.")
        case .pregnant:
            return ("figure.and.child.holdinghands", "Week \(Int(data.week)) of pregnancy.", "Your target already includes what this stage needs.")
        case .breast:
            return ("drop", "Nursing is included.", "Your target keeps a supportive floor, so it never dips too low.")
        default:
            return ("leaf", "A steady daily target.", "Made from your age, height, activity and aim.")
        }
    }
}
