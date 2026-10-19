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
            Text(spec.title).font(.system(size: 21, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke).padding(.top, 12)
            Text(spec.value).font(.system(size: 14, weight: .medium, design: .serif).italic())
                .foregroundStyle(Color.rafeSub).multilineTextAlignment(.center)
                .padding(.horizontal, 26).padding(.top, 8)
            HStack(spacing: 22) {
                cell("\(stats.flowers)", "flowers"); cell("\(stats.bouquets)", "bouquets")
                cell("\(stats.knocks)", "gate knocks")
            }.padding(.top, 14)
            Button(action: onOpen) {
                Text("Open the gate").font(.system(size: 15, weight: .semibold))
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
            Text(v).font(.system(size: 17, weight: .bold, design: .serif)).foregroundStyle(Color.rafeBrand)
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
        content.sheet(item: $gate) { id in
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

#Preview("Gate lab") {
    struct Lab: View {
        @State private var gate: GateID? = nil
        var body: some View {
            VStack(spacing: 12) {
                Text("seed day \(Gatekeeper.shared.seedDay)").font(.headline)
                ForEach([GateID.camera, .savedMeals, .ceremony]) { id in
                    Button("\(id.rawValue) · \(String(describing: Gatekeeper.shared.state(id))) · consume=\(Gatekeeper.shared.consume(id))") {
                        _ = Gatekeeper.shared.knock(id); gate = id
                    }.font(.system(size: 12, weight: .semibold))
                }
            }
            .gateHost(gate: $gate, stats: GateStats(flowers: 23, bouquets: 2,
                      knocks: Gatekeeper.shared.knocksAll())) { }
        }
    }
    return Lab()
}
