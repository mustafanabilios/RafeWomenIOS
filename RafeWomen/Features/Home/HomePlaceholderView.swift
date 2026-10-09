//
//  HomePlaceholderView.swift
//  RafeWomen
//
//  The Home placeholder, matching the approved mockup: Rafe wordmark,
//  hero welcome, Get Started action, three value cards, the brand quote
//  over a soft arc, and the shared shell beneath it. The real dashboard
//  replaces this in its own feature.
//

import SwiftUI

struct HomePlaceholderView: View {
    var onGetStarted: () -> Void
    var onOpenInsights: () -> Void
    var onOpenProfile: () -> Void
    var onAddMeal: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: RafeSpacing.l) {
                    header
                    hero
                    getStartedButton
                    featureCards
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.top, RafeSpacing.m)

                quoteArc
                    .padding(.top, RafeSpacing.xl)
            }
            .padding(.bottom, 130)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Rafe")
                    .font(.rafeWordmark)
                    .foregroundStyle(RafeColor.textPrimary)
                Text("Women")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)
            }
            Spacer()
            Button(action: onOpenProfile) {
                Image(systemName: "person")
                    .font(.body.weight(.medium))
                    .foregroundStyle(RafeColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(RafeColor.surface)
                    .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
                    .clipShape(Circle())
            }
            .accessibilityLabel(Text("Profile"))
        }
    }

    // MARK: - Hero

    private var hero: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: RafeSpacing.m) {
                Text("Nourish today\nBrighter tomorrows")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)

                Text("Welcome to\nRafe Women")
                    .font(.rafeDisplay)
                    .foregroundStyle(RafeColor.textPrimary)
                    .lineSpacing(4)

                Text("Your calm nutrition companion.")
                    .font(.rafeBody)
                    .foregroundStyle(RafeColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, RafeSpacing.s)

            BranchMotif()
                .padding(.top, RafeSpacing.xs)
        }
    }

    private var getStartedButton: some View {
        Button(action: onGetStarted) {
            HStack(spacing: RafeSpacing.s) {
                Text("Get Started")
                    .font(.rafeHeadline)
                Image(systemName: "chevron.right")
                    .font(.rafeHeadline.weight(.semibold))
            }
            .padding(.horizontal, RafeSpacing.xl)
            .padding(.vertical, RafeSpacing.m)
            .background(RafeColor.coral)
            .foregroundStyle(Color.white)
            .clipShape(Capsule())
            .shadow(color: RafeColor.coral.opacity(0.25), radius: 10, y: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Value cards

    private var featureCards: some View {
        VStack(spacing: RafeSpacing.m) {
            HomeFeatureCard(
                title: "Feel more like you",
                subtitle: "Simple nutrition, real change.",
                iconName: "leaf",
                chipBackground: RafeColor.coralSoft,
                iconColor: RafeColor.coral,
                action: onGetStarted
            )
            HomeFeatureCard(
                title: "Understand your patterns",
                subtitle: "See what works for your unique you.",
                iconName: "chart.bar",
                chipBackground: RafeColor.sageSoft,
                iconColor: RafeColor.sage,
                action: onOpenInsights
            )
            HomeFeatureCard(
                title: "A healthier, brighter you",
                subtitle: "Small choices. A bigger tomorrow.",
                iconName: "heart",
                chipBackground: RafeColor.plumSoft,
                iconColor: RafeColor.textPrimary,
                action: onOpenProfile
            )
        }
    }

    // MARK: - Quote arc

    private var quoteArc: some View {
        QuoteArc()
            .frame(height: 230)
    }
}

// MARK: - Decorative motif

/// Stands in for the mockup's still-life photo with a calm botanical
/// motif drawn from SF Symbols and the shared palette.
private struct BranchMotif: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(RafeColor.plumSoft.opacity(0.55))
                .frame(width: 128, height: 128)
            Image(systemName: "leaf")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(RafeColor.sage)
                .rotationEffect(.degrees(8))
            Image(systemName: "leaf.fill")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(RafeColor.sage)
                .offset(x: 34, y: -30)
                .rotationEffect(.degrees(-24))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Feature card

private struct HomeFeatureCard: View {
    let title: String
    let subtitle: String
    let iconName: String
    let chipBackground: Color
    let iconColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: iconName)
                    .font(.title3)
                    .foregroundStyle(iconColor)
                    .frame(width: 52, height: 52)
                    .background(chipBackground)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.rafeCardTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: RafeSpacing.s)

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RafeColor.textSecondary.opacity(0.7))
            }
            .padding(RafeSpacing.m)
            .background(RafeColor.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                    .stroke(RafeColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Quote arc

/// Soft white arc rising from the bottom edge with the brand quote
/// inside, echoing the mockup's still-life backdrop curve.
private struct QuoteArc: View {
    var body: some View {
        ZStack(alignment: .top) {
            BottomArcShape()
                .fill(RafeColor.surface)
                .overlay(
                    BottomArcShape()
                        .stroke(RafeColor.border, lineWidth: 1)
                )

            VStack(spacing: RafeSpacing.m) {
                Text("“Nourished women\nbuild brighter tomorrows.”")
                    .font(.rafeQuote)
                    .foregroundStyle(RafeColor.textPrimary)
                    .multilineTextAlignment(.center)

                Capsule()
                    .fill(RafeColor.border)
                    .frame(width: 28, height: 2)
            }
            .padding(.top, 96)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A filled region whose top edge is a gentle upward arc.
private struct BottomArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height * 0.72))
        path.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.72),
            control: CGPoint(x: rect.width / 2, y: rect.height * 0.08)
        )
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}

#Preview {
    HomePlaceholderView(
        onGetStarted: {},
        onOpenInsights: {},
        onOpenProfile: {},
        onAddMeal: {}
    )
    .modelContainer(try! SampleData.makePreviewContainer())
}
