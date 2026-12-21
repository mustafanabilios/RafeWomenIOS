import SwiftUI
import UserNotifications

// MARK: engine
enum SeedMilestone: String, CaseIterable {
    case day3, firstBouquet, day7, flowers25, day10
    var icon: String { switch self { case .day3: "leaf.fill"; case .firstBouquet: "gift.fill"
        case .day7: "star.fill"; case .flowers25: "sparkles"; case .day10: "hourglass" } }
    var title: String { switch self { case .day3: "Taking root"
        case .firstBouquet: "Your first bouquet is tied"
        case .day7: "A full week, grown"
        case .flowers25: "A quarter-meadow!"
        case .day10: "The harvest is near" } }
    var line: String { switch self {
        case .day3: return "Three days of seeds — your meadow is holding on."
        case .firstBouquet: return "Seven stems gathered. Sundays will feel like small festivals."
        case .day7: return "Week one, in the books. Consistency is a pattern, not perfection."
        case .flowers25: return "Twenty-five flowers grown from your own words."
        case .day10: return "In four days your garden summary blooms — and the gate opens wider." } }
}
enum SeedMilestones {
    private static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func key(_ m: SeedMilestone) -> String { "rafe.seed.milestone.\(m.rawValue)" }
    static func shown(_ m: SeedMilestone) -> Bool { UserDefaults.standard.bool(forKey: key(m)) }
    static func mark(_ m: SeedMilestone) { UserDefaults.standard.set(true, forKey: key(m)) }
    static var lastToastDay: String? {
        get { UserDefaults.standard.string(forKey: "rafe.seed.toastDay") }
        set { UserDefaults.standard.set(newValue, forKey: "rafe.seed.toastDay") }
    }
    static func pending(flowers: Int, bouquets: Int, seedDay: Int) -> SeedMilestone? {
        let today = dayKey()
        guard lastToastDay != today else { return nil }          // one per day, gentle
        let ordered: [SeedMilestone] = [.day3, .firstBouquet, .day7, .flowers25, .day10]
        for m in ordered where !shown(m) {
            let ok: Bool = { switch m {
                case .day3: return seedDay >= 3
                case .firstBouquet: return bouquets >= 1
                case .day7: return seedDay >= 7
                case .flowers25: return flowers >= 25
                case .day10: return seedDay >= 10 } }()
            if ok { return m }
        }
        return nil
    }
    static func dayKey() -> String {
        dayKeyFormatter.string(from: Date())
    }
}

// MARK: ticker (growth -> countdown)
struct SeedTickerView: View {
    let seedDay: Int; let flowers: Int
    var body: some View {
        if seedDay <= 9 {
            HStack(spacing: 8) {
                Image(systemName: "leaf.fill").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                Text(verbatim: "day \(seedDay) of 14").font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                HStack(spacing: 3) {
                    ForEach(1...14, id: \.self) { i in
                        Circle().fill(i <= seedDay ? Color.rafeBrand : Color.rafeTrack)
                            .frame(width: 5, height: 5)
                    }
                }
                Text("· \(flowers) flowers grown").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                Spacer()
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "hourglass").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.rafeClay)
                Text(verbatim: "\(14 - seedDay) days to your harvest 🌾")
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(Color.rafeStroke)
                Spacer()
                Text("your summary is growing").font(.system(size: 10.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(Color.rafeSub)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Capsule().fill(Color.rafeButter.opacity(0.3)))
        }
    }
}

// MARK: garden value strip
struct GardenValueStrip: View {
    let flowers: Int, meals: Int, bouquets: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 0) {
            cell(flowers, "flowers grown"); divider; cell(meals, "meals logged")
            divider; cell(bouquets, "bouquets tied")
        }
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeOat))
    }
    private var divider: some View {
        Rectangle().fill(Color.rafeTrack.opacity(0.6)).frame(width: 1, height: 26)
    }
    private func cell(_ v: Int, _ t: String) -> some View {
        VStack(spacing: 2) {
            CountUpText(value: v).font(.themeSerif(size: 19, weight: .bold))
                .foregroundStyle(Color.rafeBrand)
            Text(t).font(.system(size: 9, weight: .semibold)).tracking(1.1)
                .foregroundStyle(Color.rafeSub.opacity(0.75))
        }.frame(maxWidth: .infinity)
    }
}
struct CountUpText: View {
    let value: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = 0
    var body: some View {
        Text(verbatim: "\(shown)")
            .onAppear {
                guard !reduce else { shown = value; return }
                let t0 = Date(); let dur = 0.6
                Timer.scheduledTimer(withTimeInterval: 1/30, repeats: true) { timer in
                    let k = min(1, Date().timeIntervalSince(t0) / dur)
                    shown = Int(Double(value) * (1 - pow(1 - k, 3)))
                    if k >= 1 { timer.invalidate() }
                }
            }
    }
}

// MARK: milestone toast
struct MilestoneToast: View {
    let m: SeedMilestone; var onDone: () -> Void
    @State private var on = false
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: m.icon).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand).frame(width: 40, height: 40)
                .background(Circle().fill(Color.rafeBrand))
            VStack(alignment: .leading, spacing: 2) {
                Text(m.title).font(.themeSerif(size: 14, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text(m.line).font(.themeSerif(size: 11.5, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
            }
            Spacer()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeSurf))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(Color.rafeAccent, lineWidth: 1.4))
        .shadow(color: Color.rafeStroke.opacity(0.12), radius: 16, y: 8)
        .opacity(on ? 1 : 0).offset(y: on ? 0 : -16)
        .onAppear {
            RafeFeedback.haptic(.soft())
            withAnimation(.rafeSpring.delay(0.15)) { on = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) {
                withAnimation(.rafeFade) { on = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onDone() }
            }
        }
    }
}

// MARK: bloom forecast (the single pushed nudge of the seed period)
enum BloomForecast {
    static func scheduleOnce() {
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { s in
            guard s.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rafe"
            content.body = "Your harvest summary blooms soon 🌾 — a few more days of seeding, then the gate opens wider."
            content.sound = .default
            guard let next = Calendar.current.nextDate(after: Date(),
                    matching: DateComponents(hour: 9, minute: 0), matchingPolicy: .nextTime) else { return }
            let trig = UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents([.year,.month,.day,.hour,.minute], from: next),
                repeats: false)
            c.add(UNNotificationRequest(identifier: "rafe.seed.forecast", content: content, trigger: trig))
        }
    }
}
