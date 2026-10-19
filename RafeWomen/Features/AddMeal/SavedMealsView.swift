//
//  SavedMealsView.swift
//  RafeWomen
//
//  Meals the user logs often, seeded from preview data. Picking one
//  pre-fills the single review screen; values stay fully editable.
//

import SwiftUI
import SwiftData

struct SavedMealsView: View {

    var onPick: (MealDraft) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var savedMeals: [Meal] = []
    @State private var loadError = false

    var body: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeSectionHeader(
                title: "Saved meals",
                subtitle: "Tap one to log it again — adjust anything before saving."
            )
            SavedMealsMeter(used: savedMeals.count)
                .padding(.horizontal, RafeSpacing.l)

            if loadError {
                RafeInfoNote(
                    iconName: "exclamationmark.triangle",
                    text: "Saved meals couldn't be loaded right now."
                )
            } else if savedMeals.isEmpty {
                RafeEmptyState(
                    iconName: "bookmark",
                    title: "No saved meals yet",
                    message: "Meals you log often will gather here so you can reuse them in one tap."
                )
            } else {
                ScrollView {
                    VStack(spacing: RafeSpacing.m) {
                        ForEach(savedMeals) { meal in
                            SavedMealRow(meal: meal) {
                                onPick(MealDraft(from: meal))
                            }
                        }
                    }
                    .padding(.horizontal, RafeSpacing.l)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.top, RafeSpacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RafeColor.background.ignoresSafeArea())
        .task {
            do {
                savedMeals = try MealRepository(modelContext: modelContext).savedMeals()
                // Gate ready: this app currently has no action that creates a new saved-meal template; existing templates remain fully viewable and usable.
            } catch {
                loadError = true
            }
        }
        .navigationTitle("Saved meals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { dismiss() }
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
    }
}

private struct SavedMealRow: View {
    let meal: Meal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: meal.mealType.iconName)
                    .font(.title3)
                    .foregroundStyle(RafeColor.sage)
                    .frame(width: 44, height: 44)
                    .background(RafeColor.sageSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(meal.title)
                        .font(.rafeHeadline)
                        .foregroundStyle(RafeColor.textPrimary)
                        .lineLimit(1)
                    Text("P \(Int(meal.proteinGrams.rounded())) · C \(Int(meal.carbohydrateGrams.rounded())) · F \(Int(meal.fatGrams.rounded())) g")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }

                Spacer(minLength: RafeSpacing.s)

                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(Int(meal.calories.rounded()))")
                        .font(.rafeHeadline)
                        .foregroundStyle(RafeColor.textPrimary)
                        .monospacedDigit()
                    Text("kcal")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(RafeColor.border)
            }
            .rafeCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        SavedMealsView { _ in }
    }
    .modelContainer(for: Meal.self, inMemory: true)
}
