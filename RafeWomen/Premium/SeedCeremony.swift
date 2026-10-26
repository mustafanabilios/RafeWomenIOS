import SwiftUI

struct SproutStem: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 40, sy = r.height / 52
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*sx, y: r.minY + y*sy) }
        var p = Path(); p.move(to: P(20,50)); p.addLine(to: P(20,22))
        p.addCurve(to: P(32,10), control1: P(20,14), control2: P(26,10)); return p
    }
}
struct SproutLeafL: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 40, sy = r.height / 52
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*sx, y: r.minY + y*sy) }
        var p = Path(); p.move(to: P(20,30))
        p.addCurve(to: P(10,20), control1: P(14,30), control2: P(10,26))
        p.addCurve(to: P(20,30), control1: P(16,20), control2: P(20,24)); p.closeSubpath(); return p
    }
}
struct SproutLeafR: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 40, sy = r.height / 52
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*sx, y: r.minY + y*sy) }
        var p = Path(); p.move(to: P(20,22))
        p.addCurve(to: P(32,10), control1: P(20,14), control2: P(26,10))
        p.addCurve(to: P(20,22), control1: P(32,16), control2: P(27,21)); p.closeSubpath(); return p
    }
}

struct SeedCeremonyView: View {
    var onStart: () -> Void
    var onSeePlans: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var planted = false
    @State private var letterIn = false
    @State private var spin = false
    @State private var breath = false
    @State private var drift = false
    @State private var ctaMorph = false

    var body: some View {
        VStack(spacing: 0) {
            RafeLogoAnimated(size: 64, autoPlay: .short).padding(.top, 26)
            Text("\(YouLogic.displayName(data)), your plot is ready.")
                .font(.system(size: 26, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .opacity(letterIn ? 1 : 0).offset(y: letterIn ? 0 : 10)
            VStack(spacing: 2) {
                line("Fourteen days of gentle logging,", 0)
                line("and this meadow learns your rhythm —", 1)
                line("no pressure, no countdowns. — Rafe", 2)
            }.padding(.top, 10)
            seedDisc.padding(.top, 22)
            Text(planted ? "you planted it yourself — it grows faster."
                         : "tap to plant your seed")
                .font(.system(size: 12.5, weight: .medium, design: .serif).italic())
                .foregroundStyle(Color.rafeSub).padding(.top, 8)
                .animation(reduce ? nil : .rafeFade, value: planted)
            packets.padding(.top, 16)
            Spacer(minLength: 14)
            cta
            Button(action: onSeePlans) {
                Text("See plans").font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.rafeSub).padding(.vertical, 10)
            }
            Text("No card. No countdown. Your garden stays yours.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub.opacity(0.7)).padding(.bottom, 20)
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ambient)
        .transaction { transaction in
            if reduce { transaction.animation = nil }
        }
        .onAppear {
            if reduce {
                planted = true
                letterIn = true
                ctaMorph = true
                return
            }
            withAnimation(.easeOut(duration: 0.6).delay(0.5)) { letterIn = true }
            withAnimation(.linear(duration: 26).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) { breath = true }
            withAnimation(.linear(duration: 16).repeatForever(autoreverses: false)) { drift = true }
        }
    }
    private func line(_ t: String, _ i: Int) -> some View {
        Text(t).font(.system(size: 14.5, weight: .medium, design: .serif).italic())
            .foregroundStyle(Color.rafeSub)
            .opacity(letterIn ? 1 : 0).offset(y: letterIn ? 0 : 10)
            .animation(reduce ? nil : .easeOut(duration: 0.6).delay(0.8 + Double(i) * 0.25), value: letterIn)
    }
    private var seedDisc: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let a = Double(i) / 14 * 2 * .pi - .pi / 2
                Circle().fill(Color.rafeTrack).frame(width: 6, height: 6)
                    .offset(x: cos(a) * 86, y: sin(a) * 86)
                    .scaleEffect(planted ? 1 : 0.3).opacity(planted ? 1 : 0)
                    .animation(reduce ? nil : .spring(response: 0.45, dampingFraction: 0.7)
                        .delay(0.35 + Double(i) * 0.05), value: planted)
            }
            Button(action: plant) {
                ZStack {
                    Circle().stroke(Color.rafeAccent, style: .init(lineWidth: 2, dash: [6, 8]))
                        .frame(width: 126, height: 126)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .scaleEffect(breath ? 1.035 : 1)
                    Ellipse().fill(Color.rafeTrack.opacity(0.7))
                        .frame(width: 86, height: 26).offset(y: 37)
                    Circle().fill(Color.rafeAccent).frame(width: 14, height: 14)
                        .scaleEffect(planted ? 0.4 : 1).opacity(planted ? 0 : 1)
                    Ellipse().fill(Color.rafeAccent).frame(width: 8, height: 12)
                        .offset(x: planted ? -16 : 0, y: planted ? 4 : 0)
                        .opacity(planted ? 0 : 0.9)
                    Ellipse().fill(Color.rafeAccent).frame(width: 8, height: 12)
                        .offset(x: planted ? 8 : 0, y: planted ? 4 : 0)
                        .opacity(planted ? 0 : 0.9)
                    SproutStem().trim(from: 0, to: planted ? 1 : 0)
                        .stroke(Color.rafeBrand, style: .init(lineWidth: 3, lineCap: .round))
                        .frame(width: 40, height: 52).offset(y: 6)
                        .animation(reduce ? nil : .easeInOut(duration: 0.7).delay(0.25), value: planted)
                    SproutLeafL().fill(Color.rafeBrand)
                        .frame(width: 40, height: 52).offset(y: 6)
                        .opacity(planted ? 1 : 0)
                        .animation(reduce ? nil : .easeOut(duration: 0.4).delay(0.85), value: planted)
                    SproutLeafR().fill(Color.rafeBrand)
                        .frame(width: 40, height: 52).offset(y: 6)
                        .opacity(planted ? 1 : 0)
                        .animation(reduce ? nil : .easeOut(duration: 0.4).delay(0.95), value: planted)
                }
                .frame(width: 150, height: 150).contentShape(Circle())
            }
            .buttonStyle(.plain).disabled(planted)
            .animation(reduce ? nil : .rafeSpring, value: planted)
        }
        .frame(width: 190, height: 190)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(planted ? "Seed planted" : "Tap to plant your seed")
    }
    private var packets: some View {
        VStack(spacing: 9) {
            packet("sparkles", "AI meal logging", "describe your plate — Rafe estimates it", 1.0)
            packet("leaf.fill", "Your meadow", "every logged day grows a flower on your cycle ring", 1.15)
            packet("gift.fill", "Weekly bouquets", "seven stems, tied every Sunday", 1.3)
        }
    }
    private func packet(_ icon: String, _ t: String, _ s: String, _ delay: Double) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeBrand).frame(width: 34, height: 34)
                .background(Circle().fill(Color.rafeAccentSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color.rafeStroke)
                Text(s).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.rafeSub)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Color.rafeSurf.opacity(0.6)))
        .opacity(planted ? 1 : 0).offset(y: planted ? 0 : 12)
        .animation(reduce ? nil : .spring(response: 0.55, dampingFraction: 0.8).delay(delay), value: planted)
    }
    private var cta: some View {
        Button {
            if planted { onStart() } else { plant() }
        } label: {
            Text(ctaMorph ? "Enter my meadow →" : "Start my 14-day seed")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand)
                .frame(maxWidth: .infinity).padding(.vertical, 17)
                .background(Capsule().fill(Color.rafeBrand))
        }
        .scaleEffect(ctaMorph ? 1.02 : 1)
        .animation(reduce ? nil : .rafeSpring, value: ctaMorph)
    }
    private var ambient: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            Circle().fill(RadialGradient(colors: [Color.rafeAccentSoft.opacity(0.4), .clear],
                center: .center, startRadius: 10, endRadius: 200))
                .frame(width: 380, height: 380).offset(x: -140, y: -260)
                .scaleEffect(breath ? 1.06 : 1)
            Circle().fill(RadialGradient(colors: [Color.rafeBrand.opacity(0.12), .clear],
                center: .center, startRadius: 10, endRadius: 200))
                .frame(width: 380, height: 380).offset(x: 150, y: 300)
                .scaleEffect(breath ? 1.06 : 1)
            if !reduce {
                petal(Color.rafeAccent, x: -120)
                petal(Color.rafeButter, x: 90)
            }
        }
        .allowsHitTesting(false)
    }
    private func petal(_ c: Color, x: CGFloat) -> some View {
        Ellipse().fill(c).frame(width: 10, height: 14).opacity(0.5)
            .offset(x: x + (drift ? 40 : -40), y: drift ? 260 : -320)
            .rotationEffect(.degrees(drift ? 200 : 0))
            .animation(reduce ? nil : .linear(duration: 16).repeatForever(autoreverses: false), value: drift)
            .allowsHitTesting(false)
    }
    private func plant() {
        guard !planted else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.35)
        withAnimation(reduce ? nil : .rafeSpring) { planted = true }
        UserDefaults.standard.set(true, forKey: "rafe.seed.ceremonyPlanted")
        guard !reduce else { ctaMorph = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.rafeSpring) { ctaMorph = true }
        }
    }
}
