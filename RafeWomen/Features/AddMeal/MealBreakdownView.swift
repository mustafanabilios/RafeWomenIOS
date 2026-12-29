//
//  MealBreakdownView.swift
//  RafeWomen
//
//  The animated per-item breakdown of an analyzed meal: each detected
//  food appears one by one with its estimated calories joined by a "+",
//  ending in an animated counting total. On the review page a tap on a food
//  opens its amount: a little less, a little more, or not on the plate.
//

import SwiftUI

struct MealBreakdownView: View {

    let items: [FoodItem]
    let totalCalories: Double
    let proteinGrams: Double?
    let carbohydrateGrams: Double?
    let fatGrams: Double?
    /// Set on the review page only. True is one step more, false one step less.
    var onStep: ((FoodItem.ID, Bool) -> Void)?
    var onTakeOut: ((FoodItem.ID) -> Void)?
    /// The food she just took out, while it can still come back.
    var takenOut: String?
    var onPutBack: (() -> Void)?

    init(
        items: [FoodItem],
        totalCalories: Double,
        proteinGrams: Double? = nil,
        carbohydrateGrams: Double? = nil,
        fatGrams: Double? = nil,
        onStep: ((FoodItem.ID, Bool) -> Void)? = nil,
        onTakeOut: ((FoodItem.ID) -> Void)? = nil,
        takenOut: String? = nil,
        onPutBack: (() -> Void)? = nil
    ) {
        self.items = items
        self.totalCalories = totalCalories
        self.proteinGrams = proteinGrams
        self.carbohydrateGrams = carbohydrateGrams
        self.fatGrams = fatGrams
        self.onStep = onStep
        self.onTakeOut = onTakeOut
        self.takenOut = takenOut
        self.onPutBack = onPutBack
        #if DEBUG
        if RafeRehearsal.screen == .adjust { _openFood = State(initialValue: items.first?.id) }
        #endif
    }

    @State private var appeared = false
    @State private var displayedTotal: Double = 0
    /// The food whose amount is open.
    @State private var openFood: FoodItem.ID?
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canChange: Bool { onStep != nil }

    /// On a short screen the foods sit a little closer, so the total and its
    /// protein, carbs and fat are in sight above Save.
    private var isTight: Bool { stage.isShort }

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            header

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item, index: index, isLast: index == items.count - 1)
                        .transition(.opacity)
                }

                if let takenOut { putBackRow(takenOut) }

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
                    Text(canChange
                         ? "Tap a food to change how much you had"
                         : "Estimated per item — review and edit below")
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
            if canChange {
                Button {
                    RafeFeedback.haptic(.selection)
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        openFood = openFood == item.id ? nil : item.id
                    }
                } label: {
                    itemLine(item, isLast: isLast)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(spoken(item)))
                .accessibilityHint(Text("Opens its amount"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(named: Text("Take it out")) {
                    if items.count > 1 { onTakeOut?(item.id) }
                }
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: onStep?(item.id, true)
                    case .decrement: onStep?(item.id, false)
                    @unknown default: break
                    }
                }

                if openFood == item.id {
                    amountRow(item)
                        .transition(.opacity)
                }
            } else {
                itemLine(item, isLast: isLast)
            }

            if !isLast {
                Color.clear.frame(height: isTight ? RafeSpacing.xs / 2 : RafeSpacing.xs)
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .animation(
            .spring(response: 0.45, dampingFraction: 0.85).delay(Double(index) * 0.1),
            value: appeared
        )
    }

    private func spoken(_ item: FoodItem) -> String {
        [item.name, item.portionDescription, "\(Int(item.calories.rounded())) calories"]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    private func itemLine(_ item: FoodItem, isLast: Bool) -> some View {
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

                portionLine(item)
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
    }

    /// The amount under the name. Where it can be changed it wears the accent
    /// and a small arrow, so it reads as something to tap.
    @ViewBuilder
    private func portionLine(_ item: FoodItem) -> some View {
        let portion = item.portionDescription.flatMap { $0.isEmpty ? nil : $0 }
        if canChange {
            HStack(spacing: 4) {
                Text(portion ?? "How much?")
                    .lineLimit(1)
                    .contentTransition(.numericText())
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(openFood == item.id ? 180 : 0))
            }
            .font(.rafeFootnote.weight(.medium))
            .foregroundStyle(Theme.accent)
        } else if let portion {
            Text(portion)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - One food's amount

    private func amountRow(_ item: FoodItem) -> some View {
        let amount = FoodAmount(item.portionDescription)
        return HStack(spacing: RafeSpacing.xs) {
            stepButton("minus", label: "Less \(item.name)") { onStep?(item.id, false) }
                .disabled(amount.less == nil)
                .opacity(amount.less == nil ? 0.4 : 1)
            Text(amount.text)
                .font(.rafeBody.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(RafeColor.textPrimary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            stepButton("plus", label: "More \(item.name)") { onStep?(item.id, true) }
                .disabled(amount.more == nil)
            if items.count > 1, let onTakeOut {
                stepButton("trash", label: "Take out \(item.name)", isQuiet: true) {
                    openFood = nil
                    onTakeOut(item.id)
                }
            }
        }
        .padding(RafeSpacing.xs / 2)
        .background(Capsule().fill(Theme.background))
        .padding(.bottom, RafeSpacing.xs / 2)
    }

    private func stepButton(
        _ symbol: String, label: String, isQuiet: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isQuiet ? Theme.textSecondary : Theme.accent)
                .frame(width: 44, height: 44)
                .background(Circle().fill(isQuiet ? Color.clear : Theme.surfaceInset))
                .contentShape(Circle())
        }
        .buttonStyle(.rafePress)
        .buttonRepeatBehavior(isQuiet ? .disabled : .enabled)
        .accessibilityLabel(Text(label))
    }

    private func putBackRow(_ name: String) -> some View {
        HStack(spacing: RafeSpacing.xs) {
            Text("\(name) is off the plate")
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .lineLimit(1)
            Spacer(minLength: RafeSpacing.xs)
            Button {
                onPutBack?()
            } label: {
                Text("Put it back")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .transition(.opacity)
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
