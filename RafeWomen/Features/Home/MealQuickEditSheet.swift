//
//  MealQuickEditSheet.swift
//  RafeWomen
//
//  Quick edit for a logged meal from the dashboard. Fields stay
//  editable — analysis output is never authoritative, and any manual
//  change marks the meal as user-edited after analysis.
//

import SwiftUI

struct MealQuickEditSheet: View {

    @Bindable var meal: Meal
    var onSave: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "Edit meal",
                subtitle: "Adjust the details — your edit always wins over any analysis.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(spacing: RafeSpacing.l) {
                    TextField("Meal title", text: $meal.title)
                        .font(.rafeBody)
                        .padding(RafeSpacing.m)
                        .background(RafeColor.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(RafeColor.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                    Picker("Meal type", selection: $meal.mealType) {
                        ForEach(MealType.allCases) { type in
                            Label {
                                Text(type.title)
                            } icon: {
                                MealSlotGlyph(slot: type, color: .primary)
                                .frame(width: 16, height: 16)
                            }
                            .tag(type)
                        }
                    }
                    .pickerStyle(.segmented)

                    nutrientField("Calories", value: $meal.calories)
                    nutrientField("Protein (g)", value: $meal.proteinGrams)
                    nutrientField("Carbohydrates (g)", value: $meal.carbohydrateGrams)
                    nutrientField("Fat (g)", value: $meal.fatGrams)

                    RafePrimaryButton(
                        title: "Save changes",
                        iconName: "checkmark"
                    ) {
                        meal.userEditedAfterAnalysis = true
                        onSave()
                        dismiss()
                    }
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private func nutrientField(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
                .font(.rafeSubheadline)
                .foregroundStyle(RafeColor.textSecondary)
            Spacer()
            TextField("0", value: value, format: .number)
                .font(.rafeBody.weight(.medium))
                .foregroundStyle(RafeColor.textPrimary)
                .multilineTextAlignment(.trailing)
                .keyboardType(.decimalPad)
                .frame(width: 110)
        }
        .padding(RafeSpacing.m)
        .background(RafeColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(RafeColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
