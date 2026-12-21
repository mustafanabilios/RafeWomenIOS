//
//  ManualEntryView.swift
//  RafeWomen
//
//  Enter a meal by hand — name, amount and nutrition — when typing a
//  description is not what you want. Everything lands on the same
//  review screen as every other input method, so saving, editing and
//  the slot stay consistent.
//

import SwiftUI

struct ManualEntryView: View {

    @Binding var mealType: MealType
    var onContinue: (MealDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var name = ""
    @State private var amount = ""
    @State private var calories: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?

    private var canContinue: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (calories ?? 0) > 0
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                nameCard
                slotCard
                nutritionCard
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 4)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            continueButton
        }
        .background(Theme.background.ignoresSafeArea())
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Back"))

            VStack(alignment: .leading, spacing: 2) {
                Text("Add manually")
                    .font(.homeSerif(.largeTitle, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Enter the name, amount and nutrition yourself")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer(minLength: 0)
        }
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Meal name")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField("e.g. Grilled chicken sandwich", text: $name, axis: .vertical)
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...3)
                .accessibilityLabel(Text("Meal name"))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.mealRowCornerRadius)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 12, y: 5)
        )
    }

    private var slotCard: some View {
        HStack(spacing: 10) {
            Text("Meal slot")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
            slotMenu
        }
        .padding(.horizontal, 18)
        .frame(height: 68)
        .background(
            RoundedRectangle(cornerRadius: Theme.mealRowCornerRadius)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 12, y: 5)
        )
    }

    private var slotMenu: some View {
        Menu {
            ForEach(MealType.allCases) { type in
                Button {
                    mealType = type
                } label: {
                    HStack {
                        MealSlotGlyph(slot: type, color: Theme.accent)
                        .frame(width: 17, height: 17)
                        Text(type.title)
                        Spacer()
                        if type == mealType {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                MealSlotGlyph(slot: mealType, color: Theme.onPetal)
                .frame(width: 15, height: 15)
                Text(mealType.title).lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .font(.system(.body, design: .default).weight(.bold))
            .foregroundStyle(Theme.onPetal)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(Capsule().fill(Theme.petal))
        }
        .tint(Theme.accent)
        .accessibilityLabel(Text("Meal type: \(mealType.title). Tap to change."))
    }

    private var nutritionCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            labeledText(
                label: "Amount (optional)",
                placeholder: "e.g. 2 slices, 300 g, 1 cup",
                text: $amount
            )
            .padding(.vertical, 14)

            divider

            labeledNumber(
                label: "Calories",
                placeholder: "0",
                value: $calories,
                suffix: "kcal"
            )
            .padding(.vertical, 14)

            divider

            HStack(alignment: .top, spacing: 14) {
                labeledNumber(label: "Protein", placeholder: "0", value: $protein, suffix: "g")
                labeledNumber(label: "Carbs", placeholder: "0", value: $carbs, suffix: "g")
                labeledNumber(label: "Fat", placeholder: "0", value: $fat, suffix: "g")
            }
            .padding(.vertical, 14)
        }
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: Theme.mealRowCornerRadius)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 12, y: 5)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.track)
            .frame(height: 1)
    }

    // MARK: - Field builders

    private func labeledText(
        label: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: text)
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityLabel(Text(label))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labeledNumber(
        label: String,
        placeholder: String,
        value: Binding<Double?>,
        suffix: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 6) {
                TextField(placeholder, value: value, format: .number)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                    .keyboardType(.decimalPad)
                    .accessibilityLabel(Text(label))
                Text(suffix)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Continue

    private var continueButton: some View {
        continueButtonContent
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, 8)
    }

    private var continueLabel: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.forward")
            Text("Continue to review")
        }
        .font(.title3.weight(.bold))
        .foregroundStyle(canContinue ? Theme.onPrimary : Theme.textSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .contentShape(Capsule())
    }

    /// Main action: a solid, opaque primaryFill capsule when valid;
    /// untinted translucent glass with a textSecondary label otherwise.
    @ViewBuilder
    private var continueButtonContent: some View {
        if canContinue {
            Button {
                onContinue(makeDraft())
            } label: {
                continueLabel
            }
            .background(Capsule().fill(Theme.primaryFill))
            .buttonStyle(RafePillButtonStyle())
            .accessibilityLabel(Text("Continue to review"))
        } else {
            Button {
                onContinue(makeDraft())
            } label: {
                continueLabel
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .disabled(true)
            .accessibilityLabel(Text("Continue to review"))
        }
    }

    // MARK: - Draft

    /// Builds the draft the shared review screen takes over from. The
    /// template meal is a throwaway value object; nothing is persisted
    /// here — only the review screen saves.
    private func makeDraft() -> MealDraft {
        let template = Meal(
            mealType: mealType,
            title: name.trimmingCharacters(in: .whitespacesAndNewlines),
            calories: calories ?? 0,
            proteinGrams: protein ?? 0,
            carbohydrateGrams: carbs ?? 0,
            fatGrams: fat ?? 0,
            source: .manual,
            userEditedAfterAnalysis: true
        )
        var draft = MealDraft(from: template)
        // MealDraft(from:) tags saved-meal templates; this one is manual.
        draft.source = .manual
        let amountText = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        if !amountText.isEmpty {
            draft.notes = "Amount: \(amountText)"
        }
        return draft
    }
}

// MARK: - Previews

#Preview("Manual entry") {
    struct Wrapper: View {
        @State private var mealType: MealType = .lunch
        var body: some View {
            ManualEntryView(mealType: $mealType) { _ in }
                .modelContainer(for: Meal.self, inMemory: true)
        }
    }
    return Wrapper()
}

#Preview("Manual entry, dark") {
    struct Wrapper: View {
        @State private var mealType: MealType = .lunch
        var body: some View {
            ManualEntryView(mealType: $mealType) { _ in }
                .modelContainer(for: Meal.self, inMemory: true)
                .environment(\.colorScheme, .dark)
        }
    }
    return Wrapper()
}

#Preview("Dynamic Type XXL") {
    struct Wrapper: View {
        @State private var mealType: MealType = .lunch
        var body: some View {
            ManualEntryView(mealType: $mealType) { _ in }
                .environment(\.dynamicTypeSize, .accessibility3)
                .modelContainer(for: Meal.self, inMemory: true)
        }
    }
    return Wrapper()
}

#Preview("RTL") {
    struct Wrapper: View {
        @State private var mealType: MealType = .lunch
        var body: some View {
            ManualEntryView(mealType: $mealType) { _ in }
                .environment(\.layoutDirection, .rightToLeft)
                .modelContainer(for: Meal.self, inMemory: true)
        }
    }
    return Wrapper()
}