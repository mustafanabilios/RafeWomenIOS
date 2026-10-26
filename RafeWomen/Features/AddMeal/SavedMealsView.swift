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
    @Query(sort: [SortDescriptor<Meal>(\.createdAt, order: .reverse)]) private var allMeals: [Meal]
    @ObservedObject private var gatekeeper = Gatekeeper.shared

    private var savedMeals: [Meal] { allMeals.filter(\.isPantryTemplate) }

    var body: some View {
        SavedMealsPage(
            meals: savedMeals.map {
                SavedMealsPage.Item(
                    id: $0.id,
                    name: $0.title,
                    kcal: Int($0.calories.rounded()),
                    p: $0.proteinGrams,
                    c: $0.carbohydrateGrams,
                    f: $0.fatGrams,
                    kind: $0.mealType.title
                )
            },
            used: gatekeeper.used(.savedMeals),
            onLog: { item in
                guard let meal = savedMeals.first(where: { $0.id == item.id }) else { return }
                onPick(MealDraft(from: meal))
            },
            onRelease: release,
            onOpenGate: { gatekeeper.requestGate(.savedMeals) }
        )
        .background(Color.rafeLinen.ignoresSafeArea())
        .navigationTitle(" ")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { dismiss() }
                    .foregroundStyle(Color.rafeSub)
            }
        }
        .onAppear {
            // One-time migration of earlier saved-meal templates into the pantry identity.
            _ = try? MealRepository(modelContext: modelContext).savedMeals()
        }
    }

    private func release(_ item: SavedMealsPage.Item) {
        guard let meal = savedMeals.first(where: { $0.id == item.id }) else { return }
        do {
            if try MealRepository(modelContext: modelContext).releaseFromPantry(meal) {
                gatekeeper.releaseSavedMealSlot()
            }
        } catch { }
    }
}

#Preview {
    NavigationStack {
        SavedMealsView { _ in }
    }
    .modelContainer(for: Meal.self, inMemory: true)
}
