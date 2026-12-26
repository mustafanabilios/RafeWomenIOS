import SwiftUI

// MARK: living icon shapes
private struct SeasonLeaf: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(4, 20))
        path.addCurve(to: p(20, 4), control1: p(4, 10), control2: p(10, 4))
        path.addCurve(to: p(4, 20), control1: p(20, 14), control2: p(14, 20))
        path.closeSubpath()
        return path
    }
}
private struct Crescent: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addEllipse(in: r)
        p.addEllipse(in: r.offsetBy(dx: r.width * 0.28, dy: -r.height * 0.10))
        return p
    }
}
private struct Heart: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX + w/2, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + h*0.30),
                   control1: CGPoint(x: r.minX + w*0.10, y: r.minY + h*0.72),
                   control2: CGPoint(x: r.minX, y: r.minY + h*0.50))
        p.addCurve(to: CGPoint(x: r.minX + w/2, y: r.minY + h*0.32),
                   control1: CGPoint(x: r.minX, y: r.minY + h*0.06),
                   control2: CGPoint(x: r.minX + w*0.30, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + h*0.30),
                   control1: CGPoint(x: r.minX + w*0.70, y: r.minY),
                   control2: CGPoint(x: r.maxX, y: r.minY + h*0.06))
        p.addCurve(to: CGPoint(x: r.minX + w/2, y: r.maxY),
                   control1: CGPoint(x: r.maxX, y: r.minY + h*0.50),
                   control2: CGPoint(x: r.minX + w*0.90, y: r.minY + h*0.72))
        p.closeSubpath()
        return p
    }
}
private struct Drop: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height*0.62),
                   control1: CGPoint(x: r.maxX, y: r.minY + r.height*0.38),
                   control2: CGPoint(x: r.maxX, y: r.minY + r.height*0.50))
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + r.height*0.62),
                 radius: r.width/2, startAngle: .degrees(0), endAngle: .degrees(180),
                 clockwise: false)
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   control1: CGPoint(x: r.minX, y: r.minY + r.height*0.50),
                   control2: CGPoint(x: r.minX, y: r.minY + r.height*0.38))
        p.closeSubpath()
        return p
    }
}
private struct CheckMark: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(6, 12.5)); path.addLine(to: p(10, 16.5)); path.addLine(to: p(18, 8))
        return path
    }
}

// MARK: living icons
private struct LivingIcon: View {
    let stage: RafeOnboardingData.Stage
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var sway = false
    @State private var moon = false
    @State private var beat = false
    @State private var ripple = false
    var body: some View {
        ZStack {
            Circle().fill(Color.rafeSurf).frame(width: 50, height: 50)
            switch stage {
            case .normal:
                SeasonLeaf().stroke(Color.rafeBrand, style: .init(lineWidth: 1.8, lineCap: .round))
                    .frame(width: 26, height: 26)
                    .rotationEffect(.degrees(sway ? 4 : -4), anchor: .bottom)
            case .cycle:
                ZStack {
                    Circle().fill(Color.rafeAccentSoft).frame(width: 17, height: 17)
                        .offset(x: moon ? 5 : -5).mask(Circle().frame(width: 26, height: 26))
                    Crescent().stroke(Color.rafeBrand, style: .init(lineWidth: 1.8, lineCap: .round))
                        .frame(width: 26, height: 26)
                }
            case .pregnant:
                ZStack {
                    Heart().stroke(Color.rafeBrand, style: .init(lineWidth: 1.6, lineCap: .round))
                        .frame(width: 18, height: 16).offset(x: -4, y: 3)
                        .scaleEffect(beat ? 1.15 : 1)
                    Heart().stroke(Color.rafeAccent, style: .init(lineWidth: 1.6, lineCap: .round))
                        .frame(width: 12, height: 11).offset(x: 6, y: -5)
                        .scaleEffect(beat ? 1 : 1.15)
                }
            case .breast:
                ZStack {
                    Circle().stroke(Color.rafeAqua, lineWidth: 1.2).frame(width: 18, height: 18)
                        .scaleEffect(ripple ? 1.7 : 0.3).opacity(ripple ? 0 : 0.7)
                    Drop().stroke(Color.rafeBrand, style: .init(lineWidth: 1.8, lineCap: .round))
                        .frame(width: 18, height: 24)
                }
            }
        }
        .onAppear {
            guard !reduce else { return }
            switch stage {
            case .normal:
                withAnimation(.easeInOut(duration: 1.75).repeatForever(autoreverses: true)) { sway = true }
            case .cycle:
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { moon = true }
            case .pregnant:
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { beat = true }
            case .breast:
                withAnimation(.easeOut(duration: 3).repeatForever(autoreverses: false)) { ripple = true }
            }
        }
    }
}

// MARK: screen
struct SeasonV2View: View {
    var onNext: () -> Void
    var onBack: () -> Void
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        OnboardingStepPage(revealsGrowth: true) {
            Text("What season of life are you in?")
                .font(.themeSerif(size: 29, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("Rafe shapes its guidance around your stage.")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(Color.rafeSub).padding(.top, 8)
            Text(data.stage?.empathy ?? "You can change this any time — no pressure.")
                .font(.themeSerif(size: 13, weight: .medium).italic())
                .foregroundStyle(Color.rafeAccent)
                .padding(.top, 8)
                .id(data.stage)
                .transition(.opacity)
            grid.padding(.top, 12)
            panel
            Spacer(minLength: 12)
        } footer: {
            Button(action: onNext) {
                Text("Continue").font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(data.stage == nil ? Color.rafeSurf : Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Capsule().fill(data.stage == nil ? Color.rafeDisabled : Color.rafeBrand))
            }
            .disabled(data.stage == nil)
            .padding(.bottom, 24)
        }
        .animation(.rafeFade, value: data.stage)
    }

    private var grid: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) { card(.normal); card(.cycle) }
            HStack(spacing: 12) { card(.pregnant); card(.breast) }
        }
    }
    private func card(_ stage: RafeOnboardingData.Stage) -> some View {
        let sel = data.stage == stage
        let dim = data.stage != nil && !sel
        return Button {
            RafeFeedback.haptic(.soft())
            withAnimation(.rafeSpring) { data.stage = stage }
            RafeFeedback.haptic(.light())
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                LivingIcon(stage: stage)
                Text(stage.title).font(.themeSerif(size: 18, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text(stage.blurb).font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(minHeight: 34, alignment: .top)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(sel ? Color.rafeSelCard : Color.rafeOat))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(sel ? Color.rafeBrand : .clear, lineWidth: 1.6))
            .overlay(alignment: .topTrailing) {
                CheckMark()
                    .trim(from: 0, to: sel ? 1 : 0)
                    .stroke(Color.rafeBrand, style: .init(lineWidth: 2.2, lineCap: .round))
                    .frame(width: 20, height: 20).padding(12)
            }
            .opacity(dim ? 0.55 : 1)
            .scaleEffect(dim ? 0.97 : 1)
        }
        .buttonStyle(.rafePress)
    }

    @ViewBuilder private var panel: some View {
        if let stage = data.stage {
            VStack(alignment: .leading, spacing: 10) {
                switch stage {
                case .normal:
                    Text("Everyday balance, tuned to your body, activity and goal.")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
                case .cycle:
                    Text("First day of your last period")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
                    DatePicker("", selection: Binding(
                        get: { data.cycleStart ?? Date() },
                        set: { data.cycleStart = $0 }),
                        displayedComponents: .date)
                        .labelsHidden().tint(Color.rafeBrand)
                    dots
                    if let day = data.estimatedCycleDay {
                        Text("Estimated today: day \(day)\(data.estimatedCyclePhaseName.map { " · " + $0.lowercased() } ?? "")")
                            .font(.themeSerif(size: 13, weight: .semibold).italic())
                            .foregroundStyle(Color.rafeAccent)
                    }
                case .pregnant:
                    Text("Which week are you in?")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
                    Slider(value: $data.week, in: 4...40, step: 1).tint(Color.rafeBrand)
                    Text("Week \(Int(data.week)) · baby is the size of a \(data.fruit(for: Int(data.week)))")
                        .font(.themeSerif(size: 13, weight: .semibold).italic())
                        .foregroundStyle(Color.rafeAccent)
                case .breast:
                    Text("Baby’s age").font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(Color.rafeSub)
                    HStack(spacing: 8) {
                        ForEach(["0–6 m", "6–12 m", "12 m+"], id: \.self) { opt in
                            Button(opt) { data.babyAge = opt }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(data.babyAge == opt ? Color.rafeOnBrand : Color.rafeSub)
                                .padding(.horizontal, 13).padding(.vertical, 8)
                                .background(Capsule().fill(data.babyAge == opt ? Color.rafeBrand : .clear))
                                .overlay(Capsule().strokeBorder(
                                    data.babyAge == opt ? Color.rafeBrand : Color.rafeTrack,
                                    lineWidth: 1.4))
                        }
                    }
                    feeder
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeSurf))
            .padding(.top, 12)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
    private var dots: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(10), spacing: 4), count: 14), spacing: 4) {
            ForEach(1...28, id: \.self) { i in
                Circle()
                    .fill(data.estimatedCycleDay == i ? Color.rafeAccent : Color.rafeTrack)
                    .frame(width: 8, height: 8)
                    .shadow(color: data.estimatedCycleDay == i ? Color.rafeAccentSoft : .clear, radius: 3)
            }
        }
    }
    private var feeder: some View {
        let opts = ["Breast", "Formula", "Mixed"]
        let idx = opts.firstIndex(of: data.feed) ?? 0
        return ZStack(alignment: .leading) {
            Capsule().fill(Color.rafeLinen)
            Capsule().fill(Color.rafeAccentSoft)
                .padding(4)
                .frame(maxWidth: .infinity)
                .scaleEffect(x: 1.0/3.0, y: 1, anchor: .leading)
                .offset(x: CGFloat(idx) * 0 ) // position handled below
                .opacity(0) // placeholder pill; real pill:
            GeometryReader { g in
                Capsule().fill(Color.rafeAccentSoft)
                    .frame(width: (g.size.width - 8) / 3, height: g.size.height - 8)
                    .offset(x: 4 + CGFloat(idx) * (g.size.width - 8) / 3)
                    .animation(.rafeSpring, value: idx)
            }
            HStack(spacing: 0) {
                ForEach(opts, id: \.self) { opt in
                    Button(opt) { data.feed = opt }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(data.feed == opt ? Color.rafeStroke : Color.rafeSub)
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 40)
    }
}