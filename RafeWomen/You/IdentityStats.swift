import SwiftUI

struct IdentityStats {
    var daysWithRafe: Int
    var mealsLogged: Int
    var bouquetsTied: Int
}

enum IdentityStatsBuilder {
    static func build(firstMealDate: Date?, loggedDayDates: [Date], mealsCount: Int) -> IdentityStats {
        let cal = Calendar.current
        let now = Date()
        func sane(_ date: Date?) -> Date? {
            guard let date, date <= now,
                  date.timeIntervalSince1970 > 1_420_000_000 else { return nil }
            return date
        }
        let rawSeed = UserDefaults.standard.object(forKey: "rafe.seed.start")
        let seedStart = (rawSeed as? Date)
            ?? (rawSeed as? Double).map { Date(timeIntervalSince1970: $0) }
        let anchor = sane(seedStart) ?? sane(firstMealDate) ?? now
        let diff = cal.dateComponents(
            [.day],
            from: cal.startOfDay(for: anchor),
            to: cal.startOfDay(for: now)
        ).day ?? 0
        let days = min(max(diff + 1, 1), 36_500)
        let distinct = Set(loggedDayDates.map { cal.startOfDay(for: $0) }).count
        return IdentityStats(
            daysWithRafe: days,
            mealsLogged: mealsCount,
            bouquetsTied: distinct / 7
        )
    }
}

struct IdentityStatsView: View {
    let stats: IdentityStats

    var body: some View {
        HStack(spacing: 26) {
            cell(stats.daysWithRafe, stats.daysWithRafe == 1 ? "day with Rafe" : "days with Rafe")
            cell(stats.mealsLogged, stats.mealsLogged == 1 ? "meal logged" : "meals logged")
            cell(stats.bouquetsTied, stats.bouquetsTied == 1 ? "bouquet tied" : "bouquets tied")
        }
    }

    private func cell(_ value: Int, _ title: String) -> some View {
        VStack(spacing: 3) {
            CountUpText(value: value)
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeBrand)
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Color.rafeSub.opacity(0.7))
        }
    }
}
