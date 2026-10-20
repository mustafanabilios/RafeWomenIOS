import SwiftUI

enum HarvestLogic {
    private static let shownKey = "rafe.seed.harvestShown"
    private static let choiceKey = "rafe.seed.harvestChoice"
    static var shown: Bool { UserDefaults.standard.bool(forKey: shownKey) }
    static func markShown() { UserDefaults.standard.set(true, forKey: shownKey) }
    static var choice: String? {
        get { UserDefaults.standard.string(forKey: choiceKey) }
        set { UserDefaults.standard.set(newValue, forKey: choiceKey) }
    }
    static func shouldTrigger(seedDay: Int, loggedDays: Int) -> Bool {
        !shown && ((seedDay >= 14 && loggedDays >= 5) || seedDay >= 21)
    }
    static func longestStreak(_ days: [Date]) -> Int {
        let cal = Calendar.current
        let set = Set(days.map { cal.startOfDay(for: $0) })
        var best = 0, run = 0
        for d in set.sorted() {
            let prev = cal.date(byAdding: .day, value: -1, to: d)!
            run = set.contains(prev) ? run + 1 : 1
            best = max(best, run)
        }
        return best
    }
}

enum GraceLogic {
    private static let lastKey = "rafe.grace.lastAsk"
    private static let disKey = "rafe.grace.dismissals"
    private static let silKey = "rafe.grace.silenceUntil"
    static func shouldAsk(free: Bool) -> Bool {
        guard free, HarvestLogic.shown else { return false }
        let now = Date()
        if let sil = UserDefaults.standard.object(forKey: silKey) as? Date, sil > now { return false }
        guard let last = UserDefaults.standard.object(forKey: lastKey) as? Date else { return true }
        return now.timeIntervalSince(last) >= 7 * 86400
    }
    static func registerDismiss() {
        let n = UserDefaults.standard.integer(forKey: disKey) + 1
        UserDefaults.standard.set(n, forKey: disKey)
        UserDefaults.standard.set(Date(), forKey: lastKey)
        if n >= 3 { UserDefaults.standard.set(Date().addingTimeInterval(30*86400), forKey: silKey) }
    }
    static func registerOpen() { UserDefaults.standard.set(Date(), forKey: lastKey) }
}

struct HarvestMomentView: View {
    let days: Int, flowers: Int, meals: Int, bouquets: Int, streak: Int
    let patternLine: String, topKnock: (title: String, count: Int)?
    var onOpenGate: () -> Void
    var onKeepFree: () -> Void
    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ring.padding(.top, 40)
                    Text(verbatim: "Your garden, after \(days) days")
                        .font(.system(size: 27, weight: .bold, design: .serif))
                        .foregroundStyle(Color.rafeStroke).padding(.top, 18)
                    Text("grown from your own words").font(.system(size: 13, weight: .medium, design: .serif).italic())
                        .foregroundStyle(Color.rafeSub)
                    stats.padding(.top, 18).padding(.horizontal, 24)
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "quote.opening").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.rafeAccent)
                        Text(patternLine).font(.system(size: 14, weight: .medium, design: .serif).italic())
                            .foregroundStyle(Color.rafeStroke)
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeOat))
                    .padding(.top, 14).padding(.horizontal, 24)
                    if let k = topKnock, k.count > 0 {
                        HStack(spacing: 7) {
                            Image(systemName: "lock.fill").font(.system(size: 10, weight: .semibold))
                            Text("You knocked on the gate \(k.count)× — most on \(k.title). It opens whenever you’re ready.")
                                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.rafeSub)
                        }
                        .padding(.top, 10).padding(.horizontal, 30)
                    }
                    Button(action: onOpenGate) {
                        Text("Open my full garden").font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                            .padding(.vertical, 17).background(Capsule().fill(Color.rafeBrand))
                    }.padding(.top, 18).padding(.horizontal, 24)
                    Text("Premium opens every ritual — from $59.99/year.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.75)).padding(.top, 8)
                    Button(action: onKeepFree) {
                        Text("Keep seeding free").font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.rafeSub).padding(.vertical, 10)
                    }.padding(.top, 4)
                    Text("Either way: everything you grew stays yours.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.7)).padding(.top, 6).padding(.bottom, 30)
                }
            }
        }
        .onAppear { HarvestLogic.markShown() }
    }
    private var ring: some View {
        ZStack {
            Circle().stroke(Color.rafeTrack, style: .init(lineWidth: 2, dash: [4, 7]))
                .frame(width: 200, height: 200)
            ForEach(0..<min(flowers, 24), id: \.self) { i in
                let a = Double(i) / 24 * 2 * .pi - .pi / 2
                Circle().fill([Color.rafeBrand, Color.rafeAccent, Color.rafeButter][i % 3])
                    .frame(width: 9, height: 9)
                    .offset(x: cos(a) * 100, y: sin(a) * 100)
            }
            VStack(spacing: 2) {
                Text("\(flowers)").font(.system(size: 34, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                Text("flowers").font(.system(size: 10, weight: .semibold)).tracking(1.5)
                    .foregroundStyle(Color.rafeSub)
            }
        }
    }
    private var stats: some View {
        HStack(spacing: 10) {
            box("\(meals)", "meals logged"); box("\(streak)", "longest streak")
            box("\(bouquets)", "bouquets tied")
        }
    }
    private func box(_ v: String, _ t: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.system(size: 21, weight: .bold, design: .serif)).foregroundStyle(Color.rafeBrand)
            Text(t).font(.system(size: 9, weight: .semibold)).tracking(1)
                .foregroundStyle(Color.rafeSub.opacity(0.75)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeOat))
    }
}

struct GraceCardView: View {
    let flowers: Int, knockTitle: String?
    var onOpen: () -> Void
    var onDismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand).frame(width: 36, height: 36)
                    .background(Circle().fill(Color.rafeBrand))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your garden has grown to \(flowers) flowers")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundStyle(Color.rafeStroke)
                    Text(knockTitle.map { "Most knocks: \($0) — it opens whenever you’re ready." }
                         ?? "Every stem since your harvest, still yours.")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.rafeSub)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                Button(action: onOpen) {
                    Text("Open the gate").font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Color.rafeOnBrand).padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Capsule().fill(Color.rafeBrand))
                }
                Button(action: onDismiss) {
                    Text("Not now").font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.rafeSub).padding(.horizontal, 10).padding(.vertical, 9)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
    }
}
