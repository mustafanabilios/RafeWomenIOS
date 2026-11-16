import Foundation

@MainActor
struct MealDayStats {
    let loggedDayCount: Int
    let todayCount: Int
    let firstMealDate: Date?
    let loggedDayDates: [Date]

    private static var memo: [Int: MealDayStats] = [:]

    static func calculate(
        meals: [Meal],
        today: Date = .now,
        includePantryTemplates: Bool
    ) -> MealDayStats {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: today)
        var hasher = Hasher()
        hasher.combine(meals.count)
        hasher.combine(todayStart)
        hasher.combine(includePantryTemplates)
        for meal in meals {
            hasher.combine(meal.id)
            hasher.combine(meal.createdAt)
            hasher.combine(meal.isPantryTemplate)
        }
        let key = hasher.finalize()
        if let cached = memo[key] { return cached }

        var days: Set<Date> = []
        var todayCount = 0
        var firstMealDate: Date?
        for meal in meals where includePantryTemplates || !meal.isPantryTemplate {
            let day = calendar.startOfDay(for: meal.createdAt)
            days.insert(day)
            if calendar.isDate(meal.createdAt, inSameDayAs: today) {
                todayCount += 1
            }
            if firstMealDate == nil || meal.createdAt < firstMealDate! {
                firstMealDate = meal.createdAt
            }
        }

        let stats = MealDayStats(
            loggedDayCount: days.count,
            todayCount: todayCount,
            firstMealDate: firstMealDate,
            loggedDayDates: Array(days)
        )
        if memo.count >= 8 { memo.removeAll(keepingCapacity: true) }
        memo[key] = stats
        return stats
    }
}
