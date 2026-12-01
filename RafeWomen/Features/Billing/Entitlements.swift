import SwiftUI
import Combine

/// The Pro catalogue. Adding a case here + one Gate.require(...) at the entry
/// point is the ENTIRE cost of shipping a new Pro feature. Only features the
/// app actually gates belong here — the paywall reads this list verbatim.
enum ProFeature: String, CaseIterable, Identifiable {
    case unlimitedAnalyses, premiumThemes, diaryExport, fullHistory, talkToLog, insights
    var id: String { rawValue }
    var title: String {
        switch self {
        case .unlimitedAnalyses: "Unlimited meal analyses"
        case .premiumThemes: "All premium themes"
        case .diaryExport: "Diary export, anytime"
        case .fullHistory: "Every bloom since day one"
        case .talkToLog: "Talk to log, anytime"
        case .insights: "Every Insights card"
        }
    }
    var whisper: String {
        switch self {
        case .unlimitedAnalyses: "Log every plate, no weekly ceiling."
        case .premiumThemes: "Pearl, Ivory and Velvet, all yours."
        case .diaryExport: "A tidy PDF for you or your doctor."
        case .fullHistory: "Older blooms stay open for you."
        case .talkToLog: "Speak every meal with your companion."
        case .insights: "Your whole story, drawn from your own days."
        }
    }
}

enum FreeLimitKind { case aiAnalyses, waterLogs, exports }

enum GateDecision: Equatable {
    case allowed
    case needsPro(ProFeature)
    case needsLevel(Int)
    case limitReached(FreeLimitKind, resetsAt: Date)
}

/// The rules, pure and testable: no counters, no singletons.
enum PlanRules {
    static func analysisDecision(isPro: Bool, usedThisWeek: Int, now: Date = .now) -> GateDecision {
        if isPro { return .allowed }
        if usedThisWeek < PlanConfig.freeAIAnalysesPerWeek { return .allowed }
        return .limitReached(.aiAnalyses, resetsAt: nextWeekStart(after: now))
    }

    static func exportDecision(isPro: Bool, exportsThisMonth: Int = 0) -> GateDecision {
        if isPro { return .allowed }
        guard let free = PlanConfig.freeExportsPerMonth, exportsThisMonth < free else {
            return .needsPro(.diaryExport)
        }
        return .allowed
    }

    static func nextWeekStart(after date: Date) -> Date {
        let calendar = Calendar(identifier: .iso8601)
        return calendar.dateInterval(of: .weekOfYear, for: date)?.end ?? date.addingTimeInterval(7 * 86400)
    }
}

/// Reads the free counters and the one Pro flag. Pro status is PatronStore's;
/// this type never keeps a second copy of it beyond a cached mirror.
@MainActor
final class EntitlementStore: ObservableObject {
    static let shared = EntitlementStore()
    @Published private(set) var isPro = false
    private var observer: NSObjectProtocol?

    private init() {
        isPro = PatronStore.shared.isPro
        observer = NotificationCenter.default.addObserver(
            forName: .rafePremiumChanged, object: nil, queue: .main
        ) { [weak self] note in
            Task { @MainActor in self?.isPro = (note.object as? Bool) ?? PatronStore.shared.isPro }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Call whenever PatronStore changes (purchase / restore / gift expiry).
    func syncPro() { isPro = PatronStore.shared.isPro }

    var analysesUsedThisWeek: Int { WeeklyModelAnalysisLimit.shared.usedThisWeek() }

    func analysisDecision() -> GateDecision {
        PlanRules.analysisDecision(isPro: isPro, usedThisWeek: analysesUsedThisWeek)
    }

    /// Consume one free analysis only when allowed and not Pro.
    func consumeAnalysis() -> GateDecision {
        let decision = PlanRules.analysisDecision(isPro: isPro, usedThisWeek: analysesUsedThisWeek)
        guard decision == .allowed, !isPro else { return decision }
        do {
            if let reservation = try WeeklyModelAnalysisLimit.shared.reserve(isPro: false) {
                WeeklyModelAnalysisLimit.shared.finish(reservation, succeeded: true)
            }
        } catch {
            return .limitReached(.aiAnalyses, resetsAt: PlanRules.nextWeekStart(after: .now))
        }
        return decision
    }

    func decision(_ f: ProFeature) -> GateDecision { isPro ? .allowed : .needsPro(f) }

    static func dayKey(_ d: Date) -> String {
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    static var nextMidnight: Date {
        Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
    }
}

/// The ONLY API the rest of the app should call for gating.
enum Gate {
    @MainActor static func analysis() -> GateDecision { EntitlementStore.shared.analysisDecision() }
    @MainActor static func consumeAnalysis() -> GateDecision { EntitlementStore.shared.consumeAnalysis() }
    @MainActor static func require(_ f: ProFeature) -> GateDecision { EntitlementStore.shared.decision(f) }
    /// Paywall benefit list — rebuilds itself when ProFeature gains a case.
    static var proBenefits: [ProFeature] { ProFeature.allCases }
}
