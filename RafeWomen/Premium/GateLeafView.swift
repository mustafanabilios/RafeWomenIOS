import SwiftUI
struct GateLeafView: View {
    let id: GateID
    var stats: GateStats
    var onOpen: () -> Void
    var onDismiss: () -> Void
    var body: some View {
        let spec = GateSpec.spec(id)
        VStack(spacing: 0) {
            Capsule().fill(Color.rafeTrack).frame(width: 44, height: 5).padding(.top, 14)
            Image(systemName: spec.icon).font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
                .frame(width: 64, height: 64).background(Circle().fill(Color.rafeAccentSoft))
                .padding(.top, 18)
            Text(spec.title).font(.themeSerif(size: 21, weight: .bold))
                .foregroundStyle(Color.rafeStroke).padding(.top, 12)
            Text(spec.value).font(.themeSerif(size: 14, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub).multilineTextAlignment(.center)
                .padding(.horizontal, 26).padding(.top, 8)
            HStack(spacing: 22) {
                cell("\(stats.flowers)", "flowers"); cell("\(stats.bouquets)", "bouquets")
                cell("\(stats.knocks)", "gate knocks")
            }.padding(.top, 14)
            Button(action: onOpen) {
                Text("Open the gate").font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                    .padding(.vertical, 15).background(Capsule().fill(Color.rafeBrand))
            }.padding(.horizontal, 22).padding(.top, 16)
            Button(action: onDismiss) {
                Text("Keep seeding free").font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.rafeSub).frame(maxWidth: .infinity).padding(.vertical, 10)
            }.padding(.horizontal, 22)
            Text("Everything you logged stays yours forever — free or not.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub.opacity(0.7))
                .padding(.top, 6).padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color.rafeSurf))
    }
    private func cell(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.themeSerif(size: 17, weight: .bold)).foregroundStyle(Color.rafeBrand)
            Text(t).font(.system(size: 9, weight: .semibold)).tracking(1)
                .foregroundStyle(Color.rafeSub.opacity(0.7))
        }
    }
}

/// One presenter for every pulled gate. Usage (Part 2):
///   .gateHost(gate: $activeGate, stats: myStats) { showPaywall = true }
struct GateHost: ViewModifier {
    @Binding var gate: GateID?
    var stats: GateStats
    var onOpenPaywall: () -> Void
    func body(content: Content) -> some View {
        content.rafePageSheet(item: $gate) { id in
            GateLeafView(id: id, stats: stats,
                         onOpen: { gate = nil; onOpenPaywall() },
                         onDismiss: { gate = nil })
                .presentationDetents([.medium])
                .presentationBackground(Color.rafeSurf)
        }
    }
}
extension View {
    func gateHost(gate: Binding<GateID?>, stats: GateStats,
                  onOpenPaywall: @escaping () -> Void) -> some View {
        modifier(GateHost(gate: gate, stats: stats, onOpenPaywall: onOpenPaywall))
    }
}

struct PetalDot: View {
    var filled: Bool
    var body: some View {
        Ellipse()
            .fill(filled ? Color.rafeButter : Color.rafeTrack.opacity(0.45))
            .frame(width: 5, height: 7)
            .rotationEffect(.degrees(20))
            .opacity(filled ? 1 : 0.7)
    }
}

struct TastePetals: View {
    let id: GateID
    @ObservedObject private var gk = Gatekeeper.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let left: Int = {
            if case .tasteLeft(let n) = gk.state(id) { return n }
            return 0
        }()
        HStack(spacing: 3) {
            ForEach(0..<max(GateConfig.tasteScans, 1), id: \.self) { i in
                PetalDot(filled: i < left)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: left)
        .accessibilityLabel("\(left) taste scans left")
    }
}

struct TasteLockBadge: View {
    let id: GateID
    @ObservedObject private var gk = Gatekeeper.shared

    var body: some View {
        if gk.state(id) == .locked {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand)
                .frame(width: 14, height: 14)
                .background(Circle().fill(Color.rafeSub))
                .offset(x: 5, y: -5)
                .transition(.scale.combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }
}

struct GateChipView: View {
    let id: GateID
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.system(size: 10, weight: .semibold))
                Text(GateSpec.spec(id).title).font(.system(size: 11, weight: .bold))
            }
            .foregroundStyle(Color.rafeStroke)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.rafeSurf))
            .shadow(color: Color.rafeStroke.opacity(0.12), radius: 10, y: 4)
        }
        .buttonStyle(.rafePress)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

struct SavedMealsMeter: View {
    var used: Int
    @ObservedObject private var gk = Gatekeeper.shared

    var body: some View {
        if !gk.premium {
            VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(0..<GateConfig.savedMeals, id: \.self) { index in
                    Circle()
                        .fill(index < used ? Color.rafeAccent : Color.rafeTrack)
                        .frame(width: 12, height: 12)
                }
            }
            Text("\(used) of \(GateConfig.savedMeals) free saves")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            if used >= GateConfig.savedMeals - 1 && used < GateConfig.savedMeals {
                let remaining = GateConfig.savedMeals - used
                let remainingLabel = remaining == 1 ? "one save" : "\(remaining) saves"
                Text("\(remainingLabel) left — then the gate opens wider for Premium.")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
            }
        }
        }
    }
}

#Preview("Gate lab") {
    struct Lab: View {
        @ObservedObject private var gk = Gatekeeper.shared
        @State private var gate: GateID? = nil
        var body: some View {
            VStack(spacing: 12) {
                Text("seed day \(gk.seedDay)").font(.headline)
                ForEach([GateID.camera, .savedMeals, .ceremony]) { id in
                    Button("\(id.rawValue) · \(String(describing: gk.state(id))) · consume=\(gk.consume(id))") {
                        _ = gk.knock(id); gate = id
                    }.font(.system(size: 12, weight: .semibold))
                }
            }
            .gateHost(gate: $gate, stats: GateStats(flowers: 23, bouquets: 2,
                      knocks: gk.knocksAll())) { }
        }
    }
    return Lab()
}
