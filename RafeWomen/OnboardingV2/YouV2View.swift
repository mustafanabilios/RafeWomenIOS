import SwiftUI

// MARK: - shared live estimate pill (used by You + Rhythm screens)
struct LivePill: View {
    @EnvironmentObject var data: RafeOnboardingData
    var body: some View {
        HStack {
            Text("live estimate")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            Spacer()
            Text("\(data.target)")
                .font(.themeSerif(size: 20, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .contentTransition(.numericText(value: Double(data.target)))
                .animation(.rafeFade, value: data.target)
        }
        .padding(.horizontal, 20).padding(.vertical, 13)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.rafeSurf.opacity(0.6), lineWidth: 1))
        .shadow(color: Color.rafeStroke.opacity(0.10), radius: 14, y: 8)
    }
}

// MARK: - wheel drum (tap lines or drag vertically; rigid tick per step)
struct NumberDrum: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    @State private var drag: CGFloat = 0
    @State private var lastSteps = 0
    var body: some View {
        VStack(spacing: 0) {
            line(value - 1, minor: true)
            line(value, minor: false)
            line(value + 1, minor: true)
        }
        .frame(height: 132)
        .offset(y: drag.truncatingRemainder(dividingBy: 44))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            VStack {
                Spacer()
                Rectangle().fill(Color.rafeBrand.opacity(0.25)).frame(height: 1)
                Spacer().frame(height: 42)
                Rectangle().fill(Color.rafeBrand.opacity(0.25)).frame(height: 1)
                Spacer()
            }
        )
        .gesture(
            DragGesture()
                .onChanged { g in
                    drag = g.translation.height
                    let steps = Int(drag / 44)
                    if steps != lastSteps {
                        value = min(max(value + (steps - lastSteps),
                                        range.lowerBound), range.upperBound)
                        lastSteps = steps
                        RafeFeedback.haptic(.rigid(0.6))
                    }
                }
                .onEnded { _ in withAnimation(.rafeSnap) { drag = 0; lastSteps = 0 } }
        )
    }
    private func line(_ v: Int, minor: Bool) -> some View {
        let inRange = range.contains(v)
        return Button {
            if inRange { withAnimation(.rafeSnap) { value = v } }
        } label: {
            Text("\(v)")
                .font(minor ? .system(size: 17, weight: .semibold)
                            : .themeSerif(size: 22, weight: .bold))
                .foregroundStyle(minor ? Color.rafeSub.opacity(inRange ? 0.55 : 0.15)
                                       : Color.rafeBrand)
                .frame(height: 44).frame(maxWidth: .infinity)
                .scaleEffect(minor ? 1 : 1.06)
        }
        .buttonStyle(.plain)
        .disabled(!inRange)
    }
}

// MARK: - screen
struct YouV2View: View {
    var onNext: () -> Void
    var onBack: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.rafeStage) private var room
    @FocusState private var nameFocused: Bool
    @State private var openRow: String? = nil
    @State private var hintOn = false
    @State private var locked = false
    @State private var scrubStart: Int? = nil

    var body: some View {
        OnboardingStepPage {
            Text("A little about you")
                .font(.themeSerif(size: 29, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("Used only to calculate your energy target.")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(Color.rafeSub).padding(.top, 8)
            Text("Used only for your target. It stays on this device, or in your private iCloud if you turn on sync.")
                .font(.themeSerif(size: 13, weight: .medium).italic())
                .foregroundStyle(Color.rafeAccent).padding(.top, 8)

            nameCard.padding(.top, 14)

            row("Age", unit: "years", range: 14...60,
                get: { Int(data.age) }, set: { data.age = Double($0) })
            row("Height", unit: "cm", range: 130...210,
                get: { Int(data.height) }, set: { data.height = Double($0) })
            row("Weight", unit: "kg", range: 35...180,
                get: { Int(data.weight) }, set: { data.weight = Double($0) })

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: locked ? "lock" : "lock.open")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                    .onAppear { withAnimation(.rafeSpring.delay(0.3)) { locked = true } }
                Text("Your body data is used only to calculate your energy target.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            .padding(.top, 16)

            if room.isShort { LivePill().padding(.top, 14) }
            Spacer(minLength: 10)
        } footer: {
            if !room.isShort { LivePill() }
            Button(action: onNext) {
                Text("Continue").font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .padding(.top, 12).padding(.bottom, 24)
        }
        .overlay(alignment: .bottom) {
            if hintOn {
                Text("Tap a row for the wheel · or drag the number ↑↓")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x1F3A34))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(Color.rafeAccent))
                    .offset(y: -150)
                    .transition(.opacity)
            }
        }
        .onAppear {
            #if DEBUG
            if RafeRehearsal.screen == .naming { nameFocused = true }
            #endif
            withAnimation(.rafeFade.delay(0.7)) { hintOn = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.1) {
                withAnimation(.rafeFade) { hintOn = false }
            }
        }
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR NAME")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.6).foregroundStyle(Color.rafeSub.opacity(0.7))
            TextField("What shall Rafe call you?", text: $data.name)
                .font(.themeSerif(size: 22, weight: .semibold).italic())
                .foregroundStyle(Color.rafeStroke)
                .focused($nameFocused)
            Rectangle().fill(Color.rafeTrack).frame(height: 2)
                .overlay(
                    Rectangle().fill(Color.rafeAccent)
                        .scaleEffect(x: nameFocused ? 1 : 0, y: 1, anchor: .leading)
                        .animation(.rafeSpring, value: nameFocused))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeOat))
    }

    private func row(_ title: String, unit: String, range: ClosedRange<Int>,
                     get: @escaping () -> Int, set: @escaping (Int) -> Void) -> some View {
        let open = openRow == title
        return VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Spacer()
                Text("\(get())")
                    .font(.themeSerif(size: 28, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .contentTransition(.numericText(value: Double(get())))
                    .animation(.rafeFade, value: get())
                    .gesture(scrub(get: get, set: set, range: range))
                Text(unit).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.rafeSub.opacity(0.7))
                Text("· TAP").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.rafeSub.opacity(0.6))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, room.isShort ? 10 : 18)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.rafeSpring) { openRow = open ? nil : title }
            }
            if open {
                NumberDrum(value: Binding(get: get, set: set), range: range)
                    .padding(.horizontal, 18).padding(.bottom, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeOat))
        .padding(.top, 10)
    }

    // drag directly on the big number: fast scrub with rigid ticks
    private func scrub(get: @escaping () -> Int, set: @escaping (Int) -> Void,
                       range: ClosedRange<Int>) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { g in
                if scrubStart == nil { scrubStart = get() }
                let delta = Int((g.startLocation.y - g.location.y) / 4)
                let v = min(max((scrubStart ?? get()) + delta,
                                range.lowerBound), range.upperBound)
                if v != get() {
                    set(v)
                    RafeFeedback.haptic(.rigid(0.5))
                }
            }
            .onEnded { _ in scrubStart = nil }
    }
}