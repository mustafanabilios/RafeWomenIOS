import SwiftUI
import StoreKit
import WidgetKit

enum GateID: String, CaseIterable, Codable, Identifiable {
    case camera, barcode, savedMeals, ceremony, gardenerNotes, herbariumShare, tideInsights, bloomNotify, window, voice
    var id: String { rawValue }
}

enum GateConfig {
    /// 3 = taste-then-gate (recommended). 0 = full lock from day one.
    static var tasteScans: Int { PlanConfig.tasteScans }
    static var savedMeals: Int { PlanConfig.savedMeals }
    static var ceremonyGiftDay: Int { PlanConfig.ceremonyGiftDay }   // the one free "soul taste"
    static let knocksPerDayBeforeChip = 3   // anti-annoyance for pulled gates
}

struct GateSpec {
    let icon: String, title: String, value: String
    static func spec(_ id: GateID) -> GateSpec {
        switch id {
        case .camera:         return .init(icon: "camera.fill", title: "The camera gate",
            value: "Three taste scans are yours free — after that, Premium sees every plate with you.")
        case .barcode:        return .init(icon: "barcode.viewfinder", title: "The scanner gate",
            value: "Point, beep, done — taste it three times, then it’s a Premium hand.")
        case .savedMeals:     return .init(icon: "bookmark.fill", title: "Your \(GateConfig.savedMeals) saves are safe",
            value: "Unlimited saves live behind the gate. Nothing you saved is ever held hostage.")
        case .ceremony:       return .init(icon: "sun.max.fill", title: "The bloom ceremony",
            value: "Every morning, yesterday’s flower opens for you — a Premium ritual.")
        case .gardenerNotes:  return .init(icon: "quote.opening", title: "The gardener’s notes",
            value: "Rafe reads your patterns and writes you one line a day — Premium ink.")
        case .herbariumShare: return .init(icon: "square.and.arrow.up", title: "Pressed pages",
            value: "Press your month into a keepsake and share it — a Premium press.")
        case .tideInsights:   return .init(icon: "waveform.path.ecg", title: "Cycle tide insights",
            value: "See your nutrition tides across your cycle — Premium depth.")
        case .bloomNotify:    return .init(icon: "bell.badge.fill", title: "Morning bloom note",
            value: "One gentle note when yesterday’s flower opens — Premium mornings.")
        case .window:         return .init(icon: "square.on.square.squared", title: "The home-screen window",
            value: "Your whole garden on your home screen — a Premium room.")
        case .voice:          return .init(icon: "mic.fill", title: "The voice gate",
            value: "You’ve used your 3 free voice logs. Talk to log is part of Pro.")
        }
    }
}

enum GateState: Equatable {
    case open, openGift, tasteLeft(Int), limitedLeft(Int), locked
}
enum GateAnswer { case card, chip }
struct GateStats { var flowers = 0, bouquets = 0, knocks = 0 }

@MainActor
final class Gatekeeper: ObservableObject {
    static let shared = Gatekeeper()
    @Published var premium = false
    @Published private(set) var hasResolvedPremium = false
    @Published var pendingGate: GateID? = nil
    @Published var pendingChip: GateID? = nil
    @Published private(set) var usageRevision = 0
    private let d = UserDefaults.standard

    private init() {
        if d.object(forKey: "rafe.seed.start") == nil { d.set(Date(), forKey: "rafe.seed.start") }
    }
    func refresh() async {
        defer { hasResolvedPremium = true }
        let nowPremium = await PremiumStatus.isSubscribed()
        let changed = nowPremium != premium
        if changed { premium = nowPremium }
        if changed || nowPremium {
            if pendingGate != nil { pendingGate = nil }
            if pendingChip != nil { pendingChip = nil }
        }
        var snapshot = RafeWidgetKit.load()
        let snapshotChanged = snapshot.premium != premium
        snapshot.premium = premium
        if changed || snapshotChanged, RafeWidgetKit.save(snapshot) {
            RafePerf.event("Widget.reload")
            WidgetCenter.shared.reloadAllTimelines()
        }
        if changed {
            NotificationCenter.default.post(name: .rafePremiumChanged, object: premium)
        }
    }

    var seedDay: Int {
        guard let s = d.object(forKey: "rafe.seed.start") as? Date else { return 1 }
        return max(1, (Calendar.current.dateComponents([.day], from: s, to: Date()).day ?? 0) + 1)
    }

    func state(_ id: GateID) -> GateState {
        if premium { return .open }
        switch id {
        case .camera, .barcode, .voice:
            let left = GateConfig.tasteScans - used(id)
            return left > 0 ? .tasteLeft(left) : .locked
        case .savedMeals:
            let left = GateConfig.savedMeals - used(id)
            return left > 0 ? .limitedLeft(left) : .locked
        case .ceremony:
            if seedDay == GateConfig.ceremonyGiftDay,
               !d.bool(forKey: "rafe.gate.ceremonyGift") { return .openGift }
            return .locked
        default:
            return .locked
        }
    }

    /// Pulled gates are never suppressed; repeated same-day knocks degrade to chip.
    func knock(_ id: GateID) -> GateAnswer {
        var log = knocksLog()
        var hits = log[id.rawValue] ?? []
        hits.append(Date().timeIntervalSince1970)
        log[id.rawValue] = hits
        d.set(log, forKey: "rafe.gate.knocks")
        usageRevision &+= 1
        let today = hits.filter { Calendar.current.isDateInToday(Date(timeIntervalSince1970: $0)) }.count
        return today > GateConfig.knocksPerDayBeforeChip ? .chip : .card
    }

    @discardableResult
    func consume(_ id: GateID) -> Bool {
        switch state(id) {
        case .open:  return true
        case .openGift:
            d.set(true, forKey: "rafe.gate.ceremonyGift")
            usageRevision &+= 1
            return true
        case .tasteLeft, .limitedLeft:
            d.set(used(id) + 1, forKey: key(id))
            usageRevision &+= 1
            return true
        case .locked: return false
        }
    }

    /// Call this at every locked tap. Card vs chip is decided by knock().
    func requestGate(_ id: GateID) {
        switch knock(id) {
        case .card: pendingGate = id
        case .chip: pendingChip = id
        }
    }

    /// THE single entry point for every gated feature action.
    func gated(_ id: GateID, proceed: () -> Void) {
        switch state(id) {
        case .open:
            proceed()
        case .openGift:
            consume(id)
            proceed()
        case .tasteLeft, .limitedLeft:
            consume(id)
            proceed()
        case .locked:
            requestGate(id)
        }
    }

    // read models (Harvest & nudges will feast on these in Parts 3-4)
    func used(_ id: GateID) -> Int { d.integer(forKey: key(id)) }

    /// Return one saved-meal slot when a pantry item is released.
    func releaseSavedMealSlot() {
        let current = used(.savedMeals)
        guard current > 0 else { return }
        d.set(current - 1, forKey: key(.savedMeals))
        usageRevision &+= 1
    }

    func knocksTotal(_ id: GateID) -> Int { (knocksLog()[id.rawValue] ?? []).count }
    func knocksAll() -> Int { knocksLog().values.reduce(0) { $0 + $1.count } }
    private func key(_ id: GateID) -> String { "rafe.gate.\(id.rawValue).used" }
    private func knocksLog() -> [String: [Double]] {
        d.dictionary(forKey: "rafe.gate.knocks") as? [String: [Double]] ?? [:]
    }
}


extension Notification.Name {
    static let rafePremiumChanged = Notification.Name("rafePremiumChanged")
}
