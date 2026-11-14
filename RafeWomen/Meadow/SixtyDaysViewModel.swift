import Foundation
import Observation

@MainActor
@Observable
final class SixtyDaysViewModel {
    private(set) var snapshot: SixtyDaysSnapshot
    private(set) var isLoading = true
    private(set) var loadError: String?
    var selectedIndex = 59
    var mode: SixtyDaysMode = .garden

    init(
        initialSnapshot: SixtyDaysSnapshot? = nil,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        snapshot = initialSnapshot ?? .placeholder(now: now, calendar: calendar)
        isLoading = initialSnapshot == nil
    }

    var selectedDay: DaySummary {
        guard !snapshot.days.isEmpty else { return .init(date: .now) }
        return snapshot.days[min(max(selectedIndex, 0), snapshot.days.count - 1)]
    }

    func select(index: Int) {
        guard !snapshot.days.isEmpty else { return }
        selectedIndex = min(max(index, 0), snapshot.days.count - 1)
    }

    func load(using provider: any SixtyDaysProvider, now: Date = .now) async {
        isLoading = true
        loadError = nil
        do {
            snapshot = try await provider.loadSnapshot(now: now)
            selectedIndex = min(max(selectedIndex, 0), max(snapshot.days.count - 1, 0))
        } catch {
            loadError = "Your sixty days could not load. Please try again."
        }
        isLoading = false
    }
}
