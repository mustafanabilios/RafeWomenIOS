//
//  SampleData.swift
//  RafeWomen
//
//  Preview and sample data. Previews and tests use in-memory containers
//  seeded here so no screen ever renders against an empty store by
//  accident during development.
//

import Foundation
import SwiftData

@MainActor
enum SampleData {

    /// An in-memory container seeded with a completed profile, today's
    /// target and a handful of meals.
    static func makePreviewContainer() throws -> ModelContainer {
        let container = try ModelContainerFactory.makeInMemory()
        let context = ModelContext(container)
        try seed(into: context)
        return container
    }

    /// Seeds sample content if the store has no profile yet.
    @discardableResult
    static func seed(into modelContext: ModelContext) throws -> WomanProfile? {
        let profiles = try modelContext.fetch(FetchDescriptor<WomanProfile>())
        guard profiles.isEmpty else { return profiles.first }

        let profile = WomanProfile(
            activeLifeStage: .normal,
            age: 30,
            heightCentimeters: 165,
            currentWeightKilograms: 65,
            activityLevel: .lightlyActive,
            nutritionGoal: .maintainHealth,
            isOnboardingComplete: true,
            hasSeenTargetExplanation: true
        )
        modelContext.insert(profile)

        let calculator = VersionedNutritionCalculator()
        let target = calculator.calculateTarget(for: profile.makeSnapshot(), date: .now)
        let targets = DailyTargetRepository(modelContext: modelContext)
        try targets.save(target)

        let meals = MealRepository(modelContext: modelContext)
        let calendar = Calendar.current

        try meals.add(Meal(
            createdAt: calendar.date(byAdding: .hour, value: -3, to: .now) ?? .now,
            mealType: .lunch,
            title: "Grilled chicken bowl",
            calories: 540,
            proteinGrams: 42,
            carbohydrateGrams: 52,
            fatGrams: 18,
            fiberGrams: 7,
            source: .camera,
            analysisStatus: .analyzed,
            userEditedAfterAnalysis: false,
            notes: "With brown rice and greens."
        ))

        try meals.add(Meal(
            createdAt: calendar.date(byAdding: .hour, value: -6, to: .now) ?? .now,
            mealType: .breakfast,
            title: "Overnight oats with berries",
            calories: 380,
            proteinGrams: 14,
            carbohydrateGrams: 58,
            fatGrams: 11,
            fiberGrams: 9,
            source: .manual,
            analysisStatus: .notAnalyzed,
            userEditedAfterAnalysis: false
        ))

        try meals.add(Meal(
            createdAt: calendar.date(byAdding: .hour, value: -1, to: .now) ?? .now,
            mealType: .snack,
            title: "Greek yogurt and almonds",
            calories: 210,
            proteinGrams: 15,
            carbohydrateGrams: 12,
            fatGrams: 11,
            source: .text,
            analysisStatus: .analyzed,
            userEditedAfterAnalysis: true,
            notes: "Reduced the portion after review."
        ))

        // Saved templates for the "Saved Meals" input. These are dated
        // in the past so they never appear in today's log.
        let savedTemplates: [(MealType, String, Double, Double, Double, Double, Double?)] = [
            (.breakfast, "Overnight oats with berries", 380, 14, 58, 11, 9),
            (.lunch, "Grilled chicken bowl", 540, 42, 52, 18, 7),
            (.snack, "Greek yogurt and almonds", 210, 15, 12, 11, nil)
        ]
        for (mealType, title, calories, protein, carbs, fat, fiber) in savedTemplates {
            try meals.add(Meal(
                createdAt: calendar.date(byAdding: .day, value: -7, to: .now) ?? .now,
                mealType: mealType,
                title: title,
                calories: calories,
                proteinGrams: protein,
                carbohydrateGrams: carbs,
                fatGrams: fat,
                fiberGrams: fiber,
                source: .saved,
                analysisStatus: .notAnalyzed,
                userEditedAfterAnalysis: false,
                isPantryTemplate: true
            ))
        }

        try modelContext.save()
        return profile
    }
}
