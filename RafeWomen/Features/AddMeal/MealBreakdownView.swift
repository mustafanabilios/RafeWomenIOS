//
//  MealBreakdownView.swift
//  RafeWomen
//
//  The animated per-item breakdown of an analyzed meal: each detected
//  food appears one by one with its estimated calories joined by a "+",
//  ending in an animated counting total. Purely presentational — every
//  value remains an editable suggestion in the review above it.
//

import SwiftUI

struct MealBreakdownView: View {

    let items: [FoodItem]
    let totalCalories: Double
    let proteinGrams: Double?
    let carbohydrateGrams: Double?
    let fatGrams: Double?

    init(
        items: [FoodItem],
        totalCalories: Double,
        proteinGrams: Double? = nil,
        carbohydrateGrams: Double? = nil,
        fatGrams: Double? = nil
    ) {
        self.items = items
        self.totalCalories = totalCalories
        self.proteinGrams = proteinGrams
        self.carbohydrateGrams = carbohydrateGrams
        self.fatGrams = fatGrams
    }

    @State private var appeared = false
    @State private var displayedTotal: Double = 0
    @Environment(\.rafeStage) private var stage

    /// On a short screen the foods sit a little closer, so the total and its
    /// protein, carbs and fat are in sight above Save.
    private var isTight: Bool { stage.isShort }

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            header

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item, index: index, isLast: index == items.count - 1)
                }

                totalRow
            }

            macroFootnote
        }
        .padding(RafeSpacing.m)
        .background(RafeColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(RafeColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                appeared = true
            }
            withAnimation(.easeOut(duration: 1.1).delay(Double(items.count) * 0.1)) {
                displayedTotal = totalCalories
            }
        }
        .onChange(of: totalCalories) { _, updated in
            withAnimation(.snappy(duration: 0.25)) { displayedTotal = updated }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: RafeSpacing.s) {
            Image(systemName: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onPetal)
                .frame(width: 32, height: 32)
                .background(RafeColor.coralSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("What's inside")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                if !isTight {
                    Text("Estimated per item — review and edit below")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Item rows

    private func itemRow(_ item: FoodItem, index: Int, isLast: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: RafeSpacing.s) {
                Image(systemName: "fork.knife")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RafeColor.sage)
                    .frame(width: 28, height: 28)
                    .background(RafeColor.sageSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.rafeBody.weight(.medium))
                        .foregroundStyle(RafeColor.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    if let portion = item.portionDescription, !portion.isEmpty {
                        Text(portion)
                            .font(.rafeFootnote)
                            .foregroundStyle(RafeColor.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: RafeSpacing.s)

                HStack(spacing: 3) {
                    if !isLast {
                        Text("+")
                            .font(.rafeFootnote.weight(.bold))
                            .foregroundStyle(RafeColor.coral.opacity(0.75))
                    }
                    Text("\(Int(item.calories.rounded()))")
                        .font(.rafeBody.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(RafeColor.textPrimary)
                        .contentTransition(.numericText())
                    Text("kcal")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }
            }
            .padding(.vertical, isTight ? RafeSpacing.xs : RafeSpacing.s)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 14)
            .animation(
                .spring(response: 0.45, dampingFraction: 0.85).delay(Double(index) * 0.1),
                value: appeared
            )

            if !isLast {
                Color.clear.frame(height: isTight ? RafeSpacing.xs / 2 : RafeSpacing.xs)
            }
        }
    }

    // MARK: - Total

    private var totalRow: some View {
        HStack(alignment: .firstTextBaseline) {
            HStack(spacing: 5) {
                Text("=")
                    .font(.rafeFootnote.weight(.bold))
                    .foregroundStyle(RafeColor.coral)
                Text("Total")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
            }

            Spacer(minLength: RafeSpacing.s)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Int(displayedTotal.rounded()))")
                    .font(Font.themeSerif(.title2, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(RafeColor.coral)
                    .contentTransition(.numericText())
                Text("kcal")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
        .padding(.top, isTight ? RafeSpacing.s : RafeSpacing.m)
        .padding(.bottom, isTight ? 0 : RafeSpacing.xs)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .animation(
            .spring(response: 0.5, dampingFraction: 0.85).delay(Double(items.count) * 0.1),
            value: appeared
        )
    }

    private var macroFootnote: some View {
        let protein = proteinGrams ?? items.reduce(0) { $0 + $1.proteinGrams }
        let carbs = carbohydrateGrams ?? items.reduce(0) { $0 + $1.carbohydrateGrams }
        let fat = fatGrams ?? items.reduce(0) { $0 + $1.fatGrams }
        return HStack(spacing: 3) {
            Text("Protein")
            Text("\(Int(protein.rounded()))").contentTransition(.numericText())
            Text("g · Carbs")
            Text("\(Int(carbs.rounded()))").contentTransition(.numericText())
            Text("g · Fat")
            Text("\(Int(fat.rounded()))").contentTransition(.numericText())
            Text("g")
        }
        .font(.rafeFootnote)
        .foregroundStyle(RafeColor.textSecondary)
        .monospacedDigit()
        .opacity(appeared ? 1 : 0)
        .animation(.easeOut(duration: 0.4).delay(Double(items.count) * 0.1 + 0.2), value: appeared)
    }
}

#Preview {
    VStack {
        MealBreakdownView(
            items: [
                FoodItem(name: "Chicken breast", portionDescription: "200 g grilled", calories: 330, proteinGrams: 62, carbohydrateGrams: 0, fatGrams: 7),
                FoodItem(name: "Pita bread", portionDescription: "1 medium", calories: 170, proteinGrams: 5, carbohydrateGrams: 33, fatGrams: 1),
                FoodItem(name: "Soda drink", portionDescription: "1 can (330 ml)", calories: 120, proteinGrams: 0, carbohydrateGrams: 30, fatGrams: 0)
            ],
            totalCalories: 620
        )
    }
    .padding()
    .background(RafeColor.background)
}
