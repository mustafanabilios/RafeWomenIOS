//
//  RafeComponents.swift
//  RafeWomen
//
//  Reusable Rafe UI components. Views compose these instead of
//  restyling raw controls, so the visual language stays consistent.
//  Colors come exclusively from the Theme catalog tokens.
//

import SwiftUI

// MARK: - Buttons

/// Solid primary capsule: primaryFill with an onPrimary label, calm
/// shadow token — not glass.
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
            .background(Theme.primaryFill)
            .foregroundStyle(Theme.onPrimary)
            .clipShape(Capsule())
            .shadow(color: Theme.shadow, radius: 10, y: 4)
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
            .background(Theme.surface)
            .foregroundStyle(Theme.textPrimary)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
        }
    }
}

// MARK: - Selection

/// A selectable option card used for life stages, activity levels,
/// goals and other single-choice questions. Selected state: accent
/// border and a Petal icon circle with onPetal content.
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
                    .foregroundStyle(isSelected ? Theme.onPetal : Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(isSelected ? Theme.petal : Theme.surfaceInset)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.rafeHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.rafeFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: RafeSpacing.s)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
            }
            .padding(RafeSpacing.m)
            .background(Theme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                    .stroke(isSelected ? Theme.accent : Theme.hairline,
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
                .foregroundStyle(Theme.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(.rafeSubheadline)
                    .foregroundStyle(Theme.textSecondary)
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
                .foregroundStyle(Theme.accent)
                .padding(.top, 2)
            Text(text)
                .font(.rafeFootnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(RafeSpacing.m)
        .background(Theme.surfaceInset)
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
                    .foregroundStyle(Theme.accent)
            }
            Text(value)
                .font(.rafeTitle)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.rafeFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RafeSpacing.m)
        .background(Theme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Theme.hairline, lineWidth: 1)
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
                    .fill(Theme.track)
                Capsule()
                    .fill(Theme.accent)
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

/// A card presenting a life stage, used for stage summaries and
/// contextual messaging. Icons sit in neutral surfaceInset circles with
/// accent content in both modes.
struct RafeStageCard: View {
    let title: String
    let subtitle: String
    let iconName: String
    var accent: Color = Theme.accent
    var accentSoft: Color = Theme.surfaceInset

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
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.rafeFootnote)
                    .foregroundStyle(Theme.textSecondary)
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
                .foregroundStyle(Theme.accent)
                .frame(width: 64, height: 64)
                .background(Theme.surfaceInset)
                .clipShape(Circle())

            Text(title)
                .font(.rafeCardTitle)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.rafeSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RafeSpacing.xl)
        .padding(.horizontal, RafeSpacing.l)
        .background(Theme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progress

/// Calm ring-style progress indicator with room for a centered value.
/// Within goal the arc runs accent -> aquaMist; the over-goal variant
/// is petal -> coralClay. Never red.
struct RafeProgressIndicator<Center: View>: View {
    var fraction: Double
    var lineWidth: CGFloat = 12
    var isOverGoal: Bool = false
    @ViewBuilder var center: () -> Center

    @Environment(\.colorScheme) private var colorScheme

    private var clamped: Double {
        min(max(fraction, 0), 1)
    }

    private var gradient: AngularGradient {
        let colors = isOverGoal
            ? Theme.ringGradientOverGoal
            : (colorScheme == .dark ? Theme.ringGradientDark : Theme.ringGradientLight)
        let end = -90 + Double(clamped) * 360
        return AngularGradient(colors: colors, center: .center,
                               startAngle: .degrees(-90), endAngle: .degrees(end))
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(Theme.trackEdge,
                        style: StrokeStyle(lineWidth: lineWidth + 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(gradient,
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

/// The floating Add Meal action: untinted system Liquid Glass with an
/// accent plus. It is an action, never a fourth tab.
struct RafeFloatingAddMealButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 64, height: 64)
        }
        .glassEffect(tintedGlass)
        .accessibilityLabel(Text("Add meal"))
    }

    private var tintedGlass: Glass {
        if let tint = Theme.addButtonGlassTint {
            return .regular.tint(tint).interactive()
        }
        return .regular.interactive()
    }
}

// MARK: - Analysis button

/// Primary capsule that fills like a slider while the analyzer works:
/// a light bar sweeps left-to-right inside the solid button, eased
/// against the analysis budget so it moves briskly at first and eases
/// out instead of stalling. When the analysis finishes the button is
/// full and the result appears. The fill is a waiting affordance, not
/// a claimed percentage, so no numbers are shown.
struct FillingAnalysisButton: View {
    let title: String
    var analyzingTitle: String = "Analyzing…"
    var isAnalyzing: Bool = false
    var startedAt: Date?
    /// Upper bound the analyzer will wait before giving up.
    var budget: TimeInterval = 75
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Eased elapsed-time fraction against the budget, capped below
    /// full until the analysis actually completes.
    private func fillFraction(at now: Date) -> Double {
        guard isAnalyzing, let startedAt else { return isAnalyzing ? 0 : 1 }
        let elapsed = now.timeIntervalSince(startedAt)
        let eased = 1 - exp(-elapsed / (budget / 3))
        return min(max(eased * 0.92, 0.08), 0.92)
    }

    private var label: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
            Text(isAnalyzing ? analyzingTitle : title)
        }
        .font(.title3.weight(.bold))
        .foregroundStyle(Theme.onPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 24)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule()
                    .fill(Theme.primaryFill)
                if isAnalyzing {
                    TimelineView(.animation(minimumInterval: reduceMotion ? 0.5 : 1.0 / 30)) { context in
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                Capsule()
                                    .fill(Theme.onPrimary.opacity(0.16))
                                    .frame(width: max(geo.size.width * fillFraction(at: context.date), 28))
                                Spacer(minLength: 0)
                            }
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: fillFraction(at: context.date))
                        }
                    }
                    .clipShape(Capsule())
                }
                label
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
        }
        .disabled(isAnalyzing)
        .shadow(color: Theme.shadow, radius: 10, y: 4)
        .accessibilityLabel(Text(isAnalyzing ? "Analyzing" : title))
        .accessibilityAddTraits(isAnalyzing ? [.isSelected] : [])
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
                .fill(Theme.hairline)
                .frame(width: 40, height: 5)
                .padding(.top, RafeSpacing.xs)

            HStack(alignment: .top, spacing: RafeSpacing.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.rafeTitle)
                        .foregroundStyle(Theme.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.rafeSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: RafeSpacing.s)

                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 32, height: 32)
                            .background(Theme.surfaceInset)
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

// MARK: - Previews

#Preview("Buttons and cards, light") {
    VStack(spacing: 16) {
        RafePrimaryButton(title: "Get Started", iconName: "chevron.right") {}
        RafeSecondaryButton(title: "Restore purchases") {}
        FillingAnalysisButton(title: "Analyze meal", isAnalyzing: true, startedAt: .now.addingTimeInterval(-6)) {}
        FillingAnalysisButton(title: "Analyze meal") {}
        RafeSelectionCard(
            title: "Cycle", subtitle: "Nutrition with cycle context.",
            iconName: "moon", isSelected: true
        ) {}
        RafeSelectionCard(
            title: "Normal", subtitle: "Balanced everyday nutrition.",
            iconName: "leaf", isSelected: false
        ) {}
        RafeInfoNote(text: "Rafe is an educational nutrition companion.")
        RafeEmptyState(iconName: "chart.bar", title: "No meals this week",
                       message: "Log a few meals to see patterns.")
    }
    .padding(24)
    .background(Theme.background)
}

#Preview("Buttons and cards, dark") {
    VStack(spacing: 16) {
        RafePrimaryButton(title: "Get Started", iconName: "chevron.right") {}
        RafeSecondaryButton(title: "Restore purchases") {}
        RafeSelectionCard(
            title: "Cycle", subtitle: "Nutrition with cycle context.",
            iconName: "moon", isSelected: true
        ) {}
        RafeInfoNote(text: "Rafe is an educational nutrition companion.")
    }
    .padding(24)
    .background(Theme.background)
    .environment(\.colorScheme, .dark)
}
