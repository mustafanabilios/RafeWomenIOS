//
//  RafeComponents.swift
//  RafeWomen
//
//  Reusable Rafe UI components. Views compose these instead of
//  restyling raw controls, so the visual language stays consistent.
//

import SwiftUI

// MARK: - Buttons

/// Coral pill button for the primary action on a screen.
struct RafePrimaryButton: View {
    let title: String
    var iconName: String?
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: RafeSpacing.s) {
                Text(title)
                    .font(.rafeHeadline)
                if let iconName {
                    Image(systemName: iconName)
                        .font(.rafeHeadline.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, RafeSpacing.m)
            .background(RafeColor.coral)
            .foregroundStyle(Color.white)
            .clipShape(Capsule())
            .shadow(color: RafeColor.coral.opacity(0.25), radius: 10, y: 4)
        }
        .opacity(isEnabled ? 1.0 : 0.45)
        .accessibilityAddTraits(.isButton)
    }
}

/// Quiet bordered button for secondary actions.
struct RafeSecondaryButton: View {
    let title: String
    var iconName: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: RafeSpacing.s) {
                Text(title)
                    .font(.rafeHeadline)
                if let iconName {
                    Image(systemName: iconName)
                        .font(.rafeHeadline.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, RafeSpacing.m)
            .background(RafeColor.surface)
            .foregroundStyle(RafeColor.textPrimary)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(RafeColor.border, lineWidth: 1))
        }
    }
}

// MARK: - Selection

/// A selectable option card used for life stages, activity levels,
/// goals and other single-choice questions.
struct RafeSelectionCard: View {
    let title: String
    let subtitle: String
    let iconName: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: iconName)
                    .font(.title3)
                    .foregroundStyle(isSelected ? RafeColor.coral : RafeColor.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(isSelected ? RafeColor.coralSoft : RafeColor.sageSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.rafeHeadline)
                        .foregroundStyle(RafeColor.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: RafeSpacing.s)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(isSelected ? RafeColor.coral : RafeColor.border)
            }
            .padding(RafeSpacing.m)
            .background(RafeColor.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                    .stroke(isSelected ? RafeColor.coral : RafeColor.border,
                            lineWidth: isSelected ? 1.5 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Structure

/// Section title with optional supporting line.
struct RafeSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.xs) {
            Text(title)
                .font(.rafeTitle)
                .foregroundStyle(RafeColor.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(.rafeSubheadline)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Calm informational note, e.g. disclaimers and permission explanations.
struct RafeInfoNote: View {
    var iconName: String = "info.circle"
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: RafeSpacing.s) {
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(RafeColor.sage)
                .padding(.top, 2)
            Text(text)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(RafeSpacing.m)
        .background(RafeColor.sageSoft)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Data display

/// Compact metric tile, e.g. a macro target in grams.
struct RafeMetricCard: View {
    let title: String
    let value: String
    var iconName: String?

    var body: some View {
        VStack(spacing: RafeSpacing.xs) {
            if let iconName {
                Image(systemName: iconName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RafeColor.sage)
            }
            Text(value)
                .font(.rafeTitle)
                .foregroundStyle(RafeColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RafeSpacing.m)
        .background(RafeColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(RafeColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progress

/// Thin linear progress bar showing onboarding progress.
struct RafeStepProgress: View {
    let completedSteps: Int
    let totalSteps: Int

    private var fraction: Double {
        guard totalSteps > 0 else { return 0 }
        return min(max(Double(completedSteps) / Double(totalSteps), 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(RafeColor.border.opacity(0.6))
                Capsule()
                    .fill(RafeColor.coral)
                    .frame(width: geometry.size.width * fraction)
                    .animation(.easeInOut(duration: 0.25), value: completedSteps)
            }
        }
        .frame(height: 6)
        .accessibilityLabel(Text("Onboarding progress"))
        .accessibilityValue(Text("\(completedSteps) of \(totalSteps)"))
    }
}


// MARK: - Stage & context

/// A card presenting a life stage with its own accent, used for stage
/// summaries and contextual messaging.
struct RafeStageCard: View {
    let title: String
    let subtitle: String
    let iconName: String
    var accent: Color = RafeColor.sage
    var accentSoft: Color = RafeColor.sageSoft

    var body: some View {
        HStack(spacing: RafeSpacing.m) {
            Image(systemName: iconName)
                .font(.title3)
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
                .background(accentSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Text(subtitle)
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .rafeCard()
        .accessibilityElement(children: .combine)
    }
}

/// Quiet empty-state card for screens and lists without content yet.
struct RafeEmptyState: View {
    let iconName: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: RafeSpacing.s) {
            Image(systemName: iconName)
                .font(.largeTitle.weight(.light))
                .foregroundStyle(RafeColor.sage)
                .frame(width: 64, height: 64)
                .background(RafeColor.sageSoft)
                .clipShape(Circle())

            Text(title)
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.rafeSubheadline)
                .foregroundStyle(RafeColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RafeSpacing.xl)
        .padding(.horizontal, RafeSpacing.l)
        .background(RafeColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(RafeColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progress

/// Calm ring-style progress indicator with room for a centered value.
struct RafeProgressIndicator<Center: View>: View {
    var fraction: Double
    var lineWidth: CGFloat = 12
    @ViewBuilder var center: () -> Center

    private var clamped: Double {
        min(max(fraction, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(RafeColor.border.opacity(0.7), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(RafeColor.coral,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.35), value: clamped)

            center()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Progress"))
        .accessibilityValue(Text("\(Int((clamped * 100).rounded())) percent"))
    }
}

// MARK: - Actions

/// The prominent floating Add Meal action. It is an action, never a
/// fourth tab.
struct RafeFloatingAddMealButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.white)
                .frame(width: 64, height: 64)
                .background(Circle().fill(RafeColor.coral))
                .shadow(color: RafeColor.coral.opacity(0.35), radius: 14, y: 6)
        }
        .accessibilityLabel(Text("Add meal"))
    }
}

// MARK: - Sheets

/// Header used at the top of bottom sheets: grabber, serif title,
/// supporting line and a close action.
struct RafeBottomSheetHeader: View {
    let title: String
    var subtitle: String?
    var onClose: (() -> Void)?

    var body: some View {
        VStack(spacing: RafeSpacing.s) {
            Capsule()
                .fill(RafeColor.border)
                .frame(width: 40, height: 5)
                .padding(.top, RafeSpacing.xs)

            HStack(alignment: .top, spacing: RafeSpacing.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.rafeTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.rafeSubheadline)
                            .foregroundStyle(RafeColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: RafeSpacing.s)

                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(RafeColor.textSecondary)
                            .frame(width: 32, height: 32)
                            .background(RafeColor.background)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel(Text("Close"))
                }
            }
        }
        .padding(.horizontal, RafeSpacing.l)
        .padding(.bottom, RafeSpacing.s)
    }
}