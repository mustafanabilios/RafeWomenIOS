import SwiftUI

struct WidgetCard: View {
    var onGate: () -> Void
    var onDismiss: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var gatekeeper = Gatekeeper.shared
    @State private var snapshot = RafeWidgetKit.load()
    @State private var peek = false
    @State private var used = false

    private var premium: Bool { gatekeeper.premium }
    private var percent: Double {
        snapshot.targetKcal > 0 ? min(snapshot.loggedKcal / snapshot.targetKcal, 1) : 0
    }

    var body: some View {
        SheetGrammar(question: "Shall your garden live on your home screen?",
                     mark: .static(system: "square.on.square.squared", tint: Color.rafeBrand)) { confirm in
            VStack(spacing: 0) {
                preview
                Text(premium ? "hold to peek your whole window"
                             : "hold to peek what premium keeps")
                    .font(.system(size: 9.5, weight: .semibold)).tracking(1)
                    .foregroundStyle(Color.rafeSub.opacity(0.7)).padding(.top, 8)
                if premium {
                    VStack(spacing: 8) {
                        step("1", "long-press your home screen")
                        step("2", "tap ＋ at the top")
                        step("3", "search “Rafe”, choose your window")
                    }
                    .padding(.top, 14)
                    if used {
                        Text("already glowing on your home screen 🌿")
                            .font(.system(size: 12, weight: .medium, design: .serif).italic())
                            .foregroundStyle(Color.rafeBrand).padding(.top, 10)
                    }
                    Button {
                        confirm("three taps, and Rafe lives where your thumb rests.")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { onDismiss() }
                    } label: {
                        Text("Got it — my window awaits")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                            .padding(.vertical, 14).background(Capsule().fill(Color.rafeBrand))
                    }
                    .padding(.top, 14)
                } else {
                    Text("The home-screen window is a Premium room — ring, water, remembered stems and the week’s flowers, one tap each.")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.rafeSub)
                        .multilineTextAlignment(.center).padding(.top, 12)
                    Button {
                        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.3)
                        onGate()
                    } label: {
                        Text("Open the gate").font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                            .padding(.vertical, 14).background(Capsule().fill(Color.rafeBrand))
                    }
                    .padding(.top, 14)
                    Text("the window stays locked, your garden stays yours.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.7)).padding(.top, 8)
                }
            }
            .padding(.horizontal, 22)
        }
        .onAppear {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
        .onChange(of: gatekeeper.premium) { _, _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .rafeMealsChanged)) { _ in refresh() }
    }

    private var preview: some View {
        let revealed = premium || peek
        return ZStack {
            HStack(spacing: 12) {
                WindowRing(pct: premium ? percent : 0.6, locked: !revealed)
                if premium {
                    VStack(alignment: .leading, spacing: 5) {
                        if snapshot.stems.isEmpty {
                            Text("the plot is resting")
                                .font(.system(size: 10.5, weight: .medium, design: .serif).italic())
                                .foregroundStyle(Color.rafeSub)
                        } else {
                            ForEach(snapshot.stems.prefix(2)) { stem in
                                stemLine(stem.name, "\(Int(stem.kcal))")
                            }
                        }
                    }
                } else if peek {
                    VStack(alignment: .leading, spacing: 5) {
                        stemLine("Grilled chicken & rice", "450")
                        stemLine("Pita bread cheese", "320")
                    }
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "lock.fill").font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                        Text("PREMIUM ROOM").font(.system(size: 8.5, weight: .bold)).tracking(1.4)
                            .foregroundStyle(Color.rafeSub.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(14).frame(width: 250, height: 110)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.rafeTrack, lineWidth: 1))
            .opacity(revealed ? 1 : 0.75)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.15, maximumDistance: 80, perform: {},
                            onPressingChanged: { pressing in
            guard !reduce else { return }
            if pressing && !peek { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
            withAnimation(.rafeSpring) { peek = pressing }
        })
        .onTapGesture {
            guard reduce else { return }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.rafeFade) { peek = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                withAnimation(.rafeFade) { peek = false }
            }
        }
    }

    private func stemLine(_ name: String, _ kcal: String) -> some View {
        HStack(spacing: 6) {
            SproutStem().stroke(Color.rafeBrand, style: .init(lineWidth: 1.5, lineCap: .round))
                .frame(width: 11, height: 14)
            Text(name).font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.rafeStroke).lineLimit(1)
            Spacer(minLength: 0)
            Text(kcal).font(.system(size: 9.5, weight: .medium)).foregroundStyle(Color.rafeSub)
        }
        .frame(width: 150, alignment: .leading)
    }

    private func step(_ number: String, _ title: String) -> some View {
        HStack(spacing: 10) {
            Text(number).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.rafeStroke)
                .frame(width: 22, height: 22).background(Circle().fill(Color.rafeAccentSoft))
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
            Spacer()
        }
    }

    private func refresh() {
        snapshot = RafeWidgetKit.load()
        used = RafeWidgetKit.defaults.bool(forKey: "rafe.widget.used")
    }
}

struct WindowRing: View {
    var pct: Double
    var locked: Bool

    var body: some View {
        ZStack {
            Circle().stroke(Color.rafeTrack, lineWidth: 7)
            Circle().trim(from: 0, to: locked ? 0 : pct)
                .stroke(Color.rafeAccent, style: .init(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if locked {
                Circle().stroke(Color.rafeSub.opacity(0.5),
                                style: .init(lineWidth: 1.4, dash: [3, 4]))
            }
            Text(locked ? "" : "\(Int(pct * 100))%")
                .font(.system(size: 13, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
        }
        .frame(width: 62, height: 62)
    }
}
