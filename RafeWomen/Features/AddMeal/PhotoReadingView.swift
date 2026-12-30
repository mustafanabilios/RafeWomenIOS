//
//  PhotoReadingView.swift
//  RafeWomen
//
//  Her photo, still, while Rafe reads it: each food is written down as soon
//  as it is understood, and the calories add up. What she sees is what is
//  really happening, not a list of made-up steps.
//

import SwiftUI

/// The photo she took, where the live picture was a moment ago.
struct StillPhoto: View {
    let photo: UIImage?

    var body: some View {
        Color.black
            .overlay {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityElement()
            .accessibilityLabel(Text("The photo of your meal"))
    }
}

struct PhotoReadingCard: View {
    let foods: [FoodItem]
    /// It takes longer than it should and nothing is read yet.
    var isSlow = false
    var onDescribe: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The newest ones: on a full table the first lines make room.
    private var onPage: [FoodItem] {
        Array(foods.suffix(typeSize.isAccessibilitySize ? 3 : 6))
    }

    private var lineAppears: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10))
    }

    private var total: Int {
        Int(foods.reduce(0) { $0 + $1.calories }.rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                RafeLogoAnimated(size: 40, autoPlay: .spinner)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                Text(foods.isEmpty ? "Looking at your plate" : "Reading your plate")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                if !foods.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(total)")
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(total)))
                        Text("kcal")
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .transition(.opacity)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)

            ForEach(onPage) { food in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(food.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                    if let amount = food.portionDescription, !amount.isEmpty {
                        Text(amount)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    Spacer(minLength: 8)
                    Text("\(Int(food.calories.rounded()))")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }
                .accessibilityElement(children: .combine)
                .transition(lineAppears)
            }

            if isSlow, foods.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("This one takes a little longer.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                    Button("Describe it instead", action: onDescribe)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                }
                .transition(.opacity)
            }
        }
        .padding(16)
        .frame(maxWidth: 520, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.hairline, lineWidth: 1))
        .shadow(color: Theme.shadow, radius: 18, y: 8)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.32), value: foods)
        .animation(.easeOut(duration: 0.2), value: isSlow)
    }
}

#Preview("Reading") {
    ZStack(alignment: .bottom) {
        StillPhoto(photo: nil)
        PhotoReadingCard(
            foods: [
                FoodItem(name: "Salmon fillet", portionDescription: "150 g", calories: 310,
                         proteinGrams: 30, carbohydrateGrams: 0, fatGrams: 20),
                FoodItem(name: "Brown rice", portionDescription: "½ cup", calories: 110,
                         proteinGrams: 2, carbohydrateGrams: 23, fatGrams: 1)
            ],
            onDescribe: {}
        )
        .padding(16)
    }
}
