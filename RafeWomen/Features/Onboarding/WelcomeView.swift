//
//  WelcomeView.swift
//  RafeWomen
//
//  The first onboarding screen. Built to match the approved mockup:
//  wordmark, eyebrow, serif welcome headline, coral Get Started action,
//  three benefit cards and the closing quote.
//

import SwiftUI

struct WelcomeView: View {
    var onGetStarted: () -> Void

    private let benefits: [(icon: String, tint: Color, title: String, subtitle: String)] = [
        ("leaf", RafeColor.coralSoft, "Feel more like you", "Simple nutrition, real change."),
        ("chart.bar.fill", RafeColor.sageSoft, "Understand your patterns", "See what works for your unique you."),
        ("heart", RafeColor.plumSoft, "A healthier, brighter you", "Small choices. A bigger tomorrow.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RafeSpacing.l) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rafe")
                            .font(.rafeWordmark)
                            .foregroundStyle(RafeColor.textPrimary)
                        Text("Women")
                            .rafeEyebrow()
                            .foregroundStyle(RafeColor.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "person")
                        .font(.body)
                        .foregroundStyle(RafeColor.textSecondary)
                        .frame(width: 40, height: 40)
                        .background(RafeColor.surface)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
                }

                Text("Nourish today\nBrighter tomorrows")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)

                VStack(alignment: .leading, spacing: RafeSpacing.s) {
                    Text("Welcome to\nRafe Women")
                        .font(.rafeDisplay)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text("Your calm nutrition companion.")
                        .font(.rafeTitle)
                        .foregroundStyle(RafeColor.textSecondary)
                }

                RafePrimaryButton(title: "Get Started", iconName: "chevron.right", action: onGetStarted)

                VStack(spacing: RafeSpacing.s) {
                    ForEach(benefits, id: \.title) { benefit in
                        HStack(spacing: RafeSpacing.m) {
                            Image(systemName: benefit.icon)
                                .font(.title3)
                                .foregroundStyle(RafeColor.coral)
                                .frame(width: 44, height: 44)
                                .background(benefit.tint)
                                .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(benefit.title)
                                    .font(.rafeHeadline)
                                    .foregroundStyle(RafeColor.textPrimary)
                                Text(benefit.subtitle)
                                    .font(.rafeFootnote)
                                    .foregroundStyle(RafeColor.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(RafeColor.border)
                        }
                        .rafeCard()
                    }
                }

                VStack(spacing: RafeSpacing.m) {
                    Text("“Nourished women\nbuild brighter tomorrows.”")
                        .font(.system(.title3, design: .serif).italic())
                        .foregroundStyle(RafeColor.textPrimary)
                        .multilineTextAlignment(.center)
                    Rectangle()
                        .fill(RafeColor.border)
                        .frame(width: 32, height: 1)
                }
                .frame(maxWidth: .infinity)

                RafeInfoNote(
                    iconName: "cross.case",
                    text: "Rafe is an educational nutrition companion. It offers gentle estimates and context — never medical advice or prescriptions."
                )
            }
            .padding(RafeSpacing.l)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
