import SwiftUI

struct IdentityStats {
    var daysWithRafe: Int
    var mealsLogged: Int
    var bouquetsTied: Int
}

enum IdentityStatsBuilder {
    static func build(firstMealDate: Date?, loggedDayDates: [Date], mealsCount: Int) -> IdentityStats {
        let cal = Calendar.current
        let seedStart = UserDefaults.standard.object(forKey: "rafe.seed.start") as? Date
        let anchor = [firstMealDate, seedStart].compactMap { $0 }.min() ?? Date()
        let diff = cal.dateComponents([.day], from: cal.startOfDay(for: anchor),
                                      to: cal.startOfDay(for: Date())).day ?? 0
        let distinct = Set(loggedDayDates.map { cal.startOfDay(for: $0) }).count
        return IdentityStats(daysWithRafe: max(1, diff + 1),
                             mealsLogged: mealsCount,
                             bouquetsTied: distinct / 7)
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
    private func cell(_ v: Int, _ t: String) -> some View {
        VStack(spacing: 3) {
            CountUpText(value: v)
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeBrand)
            Text(t).font(.system(size: 9.5, weight: .semibold)).tracking(1.2)
                .foregroundStyle(Color.rafeSub.opacity(0.7))
        }
    }
}
