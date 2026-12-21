import SwiftUI

struct PantryMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: .init(x: r.minX + r.width * 0.18, y: r.minY))
        p.addLine(to: .init(x: r.minX + r.width * 0.82, y: r.minY))
        p.addLine(to: .init(x: r.minX + r.width * 0.82, y: r.minY + r.height * 0.80))
        p.addLine(to: .init(x: r.minX + r.width * 0.50, y: r.minY + r.height * 0.58))
        p.addLine(to: .init(x: r.minX + r.width * 0.18, y: r.minY + r.height * 0.80))
        p.closeSubpath()
        return p
    }
}

struct SaveToPantryButton: View {
    var isSaved: Bool
    var onSave: () -> Void
    var onRelease: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var gk = Gatekeeper.shared
    @State private var burstProgress: CGFloat = 0
    @State private var echo = false

    var body: some View {
        VStack(spacing: 6) {
            Button {
                if isSaved {
                    onRelease()
                    echo = false
                } else {
                    let isLocked = gk.state(.savedMeals) == .locked
                    onSave()
                    guard !isLocked else { return }
                    if !reduceMotion {
                        withAnimation(.easeOut(duration: 0.55)) { burstProgress = 1 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            withAnimation(.none) { burstProgress = 0 }
                        }
                    }
                    echo = true
                    RafeFeedback.haptic(.rigid(0.35))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        if reduceMotion { echo = false }
                        else { withAnimation(.rafeFade) { echo = false } }
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    ZStack {
                        PantryMark().fill(isSaved ? Color.rafeButter : Color.clear)
                        PantryMark().stroke(isSaved ? Color.rafeButter : Color.rafeBrand,
                                            style: .init(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    }
                    .frame(width: 15, height: 17)
                    Text(isSaved ? "In your pantry" : "Save to pantry").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isSaved ? Color.rafeStroke : Color.rafeBrand)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Capsule().fill(isSaved ? Color.rafeButter.opacity(0.25)
                                                   : Color.rafeBrand.opacity(0.12)))
                .overlay(Capsule().strokeBorder(isSaved ? Color.rafeButter
                                                        : Color.rafeBrand.opacity(0.4), lineWidth: 1.2))
            }
            .buttonStyle(RafePillButtonStyle())
            .overlay(alignment: .top) { burst }
            .animation(.rafeSpring, value: isSaved)
            if echo {
                Text("kept in your pantry 🌿")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeBrand)
                    .transition(.opacity)
            }
        }
    }

    private var burst: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                Ellipse()
                    .fill(Color.rafeButter)
                    .frame(width: 5, height: 7)
                    .rotationEffect(.degrees(20))
                    .offset(x: CGFloat(index - 1) * 14 * burstProgress,
                            y: -17 * burstProgress)
                    .opacity(Double(sin(burstProgress * .pi)))
            }
        }
        .allowsHitTesting(false)
    }
}

struct PetalMeterRow: View {
    var used: Int
    private let capacity = GateConfig.savedMeals

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(0..<capacity, id: \.self) { index in
                    Ellipse()
                        .fill(index < used ? Color.rafeButter : Color.rafeTrack.opacity(0.55))
                        .frame(width: 8, height: 11)
                        .rotationEffect(.degrees(18))
                }
            }
            Text("\(used) of \(capacity) free saves")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            if used >= capacity - 2 && used < capacity {
                Text("\(capacity - used) shelves left — then the gate opens wider for Premium.")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
            }
        }
    }
}

struct SavedMealsPage: View {
    struct Item: Identifiable {
        let id: UUID
        let name: String
        let kcal: Int
        let p: Double
        let c: Double
        let f: Double
        let kind: String
    }

    let meals: [Item]
    var used: Int
    var onLog: (Item) -> Void
    var onRelease: (Item) -> Void
    var onOpenGate: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var gk = Gatekeeper.shared
    @State private var appeared = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Your pantry")
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(Color.rafeStroke)
                Text("plates you love, one tap away.")
                    .font(.themeSerif(size: 13, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                if !gk.premium {
                    PetalMeterRow(used: used)
                        .frame(maxWidth: .infinity)
                }
                if !gk.premium && used >= GateConfig.savedMeals {
                    HStack {
                        Text("your pantry is full — Premium shelves are unlimited.")
                            .font(.themeSerif(size: 11.5, weight: .medium).italic())
                            .foregroundStyle(Color.rafeSub)
                        Spacer(minLength: 6)
                        Button("Open the gate", action: onOpenGate)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.rafeOnBrand)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.rafeBrand))
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
                }
                if meals.isEmpty {
                    emptyShelf
                } else {
                    ForEach(Array(meals.enumerated()), id: \.element.id) { index, meal in
                        PacketCard(item: meal, onLog: { onLog(meal) }, onRelease: { onRelease(meal) })
                            .opacity(reduceMotion || appeared ? 1 : 0)
                            .offset(y: reduceMotion || appeared ? 0 : 10)
                            .animation(reduceMotion ? nil : .rafeSpring.delay(Double(index) * 0.05), value: appeared)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color.rafeLinen.ignoresSafeArea())
        .onAppear {
            if reduceMotion { appeared = true }
            else { withAnimation(.rafeSpring.delay(0.1)) { appeared = true } }
        }
    }

    private var emptyShelf: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                HStack(spacing: 18) {
                    ForEach(0..<3, id: \.self) { _ in
                        PantryMark()
                            .stroke(Color.rafeSub.opacity(0.4), style: .init(lineWidth: 1.4, dash: [4, 4]))
                            .frame(width: 34, height: 40)
                    }
                }
                Rectangle().fill(Color.rafeTrack).frame(height: 3).offset(y: 3)
            }
            .frame(height: 60)
            .padding(.top, 26)
            Text("No saved meals yet")
                .font(.themeSerif(size: 19, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("After your next analyze, tap the petal bookmark and the plate keeps a shelf here.")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .background(RafeAdaptiveCardShape().fill(Color.rafeOat))
    }
}

struct PacketCard: View {
    let item: SavedMealsPage.Item
    var onLog: () -> Void
    var onRelease: () -> Void

    private var disc: Color {
        (item.p + item.c + item.f) > 0
            ? MeadowEngine.mix(item.p, item.c, item.f)
            : Color.rafeButter
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(disc.opacity(0.9)).frame(width: 44, height: 44)
                Image(systemName: "fork.knife")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.onSupport)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.themeSerif(size: 15, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .lineLimit(1)
                HStack(spacing: 7) {
                    Text("\(item.kcal) kcal")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                    Text(item.kind).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.rafeAccentSoft))
                }
            }
            Spacer(minLength: 4)
            Button(action: onRelease) {
                Image(systemName: "leaf")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.rafeSurf))
            }
            .accessibilityLabel("Release \(item.name) from pantry")
            Button(action: onLog) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.rafeBrand))
            }
            .accessibilityLabel("Log \(item.name) again")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
        .transition(.asymmetric(insertion: .opacity,
                                removal: .scale(scale: 0.92).combined(with: .opacity)))
    }
}
