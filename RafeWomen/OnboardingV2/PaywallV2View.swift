import SwiftUI
import StoreKit

enum Plan: String, CaseIterable, Identifiable {
    case weekly, monthly, yearly
    var id: String { rawValue }
    var storeProductId: String { "rafe." + rawValue }
    var price: String { switch self { case .weekly: "$4.99"; case .monthly: "$9.99"; case .yearly: "$59.99" } }
    var per: String { switch self { case .weekly: "per week"; case .monthly: "per month"; case .yearly: "per year" } }
    var seed: String { switch self { case .weekly: "🌱"; case .monthly: "🌿"; case .yearly: "💐" } }
    var title: String { rawValue.capitalized }
    var tagline: String { switch self {
        case .weekly: "flexibility first"; case .monthly: "a gentle monthly rhythm"
        case .yearly: "≈ $5.00 / month · SAVE 50%" } }
    var reframe: String { switch self {
        case .weekly: "≈ a falafel a week — flexibility first, cancel anytime."
        case .monthly: "≈ two coffees a month — a gentle, steady rhythm."
        case .yearly: "≈ the price of one coffee a month — the whole garden, all seasons." } }
    var blooms: Int { switch self { case .weekly: 1; case .monthly: 2; case .yearly: 3 } }
    var butterfly: Bool { self != .weekly }
    var ribbon: Bool { self == .yearly }
}

struct PaywallV2View: View {
    var onBack: () -> Void
    var onFinish: () -> Void
    var stats: (() -> GateStats)? = nil
    @EnvironmentObject private var data: RafeOnboardingData
    @ObservedObject private var gk = Gatekeeper.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @StateObject private var store = RafeStore()
    @State private var plan: Plan = .yearly
    @State private var peek = false
    @State private var ctaPop = false

    init(onBack: @escaping () -> Void, onFinish: @escaping () -> Void,
         stats: (() -> GateStats)? = nil) {
        self.onBack = onBack
        self.onFinish = onFinish
        self.stats = stats
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.rafeLinen.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HStack {
                        Button(action: onBack) {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.rafeStroke)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Color.rafeSurf))
                        }
                        .accessibilityLabel("Close")
                        Spacer()
                    }
                    .padding(.top, 8)

                    Text("\(YouLogic.displayName(data)), your garden\nis ready to open.")
                        .font(.system(size: 25, weight: .bold, design: .serif))
                        .foregroundStyle(Color.rafeStroke)
                        .multilineTextAlignment(.center)
                    Text(mirrorLine)
                        .font(.system(size: 12.5, weight: .medium, design: .serif).italic())
                        .foregroundStyle(Color.rafeSub)
                        .padding(.top, 6)

                    if let stats {
                        let current = stats()
                        Text("\(current.flowers) flowers · \(current.bouquets) bouquets · \(gk.seedDay) days seeding")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.2)
                            .foregroundStyle(Color.rafeSub.opacity(0.75))
                            .padding(.top, 4)
                    }

                    GardenPreview(peek: peek, plan: plan, reduce: reduce,
                                  hold: holdHandlers)
                        .frame(width: 230, height: 230)
                        .padding(.top, 14)

                    HStack(spacing: 8) {
                        Image(systemName: "square.on.square.squared")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.rafeAccent)
                        Text("Your whole garden, on your home screen.")
                            .font(.system(size: 12.5, weight: .medium, design: .serif).italic())
                            .foregroundStyle(Color.rafeSub)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.rafeOat))
                    .padding(.top, 8)

                    VStack(spacing: 9) {
                        ForEach(Plan.allCases) { option in packet(option) }
                    }
                    .padding(.top, 18)

                    Text(plan.reframe)
                        .font(.system(size: 13, weight: .semibold, design: .serif).italic())
                        .foregroundStyle(Color.rafeClay)
                        .padding(.top, 12)
                        .id(plan)
                        .transition(.opacity)

                    Button {
                        Task {
                            await store.purchase(plan.storeProductId)
                            if store.isSubscribed { onFinish() }
                        }
                    } label: {
                        Text("Unlock my whole garden — \(plan.price)")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(Color.rafeOnBrand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 17)
                            .background(Capsule().fill(Color.rafeBrand))
                    }
                    .padding(.top, 10)
                    .scaleEffect(ctaPop ? 1.03 : 1)
                    .animation(reduce ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: ctaPop)

                    if let error = store.lastError {
                        Text(error)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.rafeBerry)
                            .padding(.top, 8)
                            .id(error)
                    }

                    Text("You already seeded 14 days free — this is the whole garden, yours to keep.\nBilled once via Apple · cancel anytime in Settings · if it doesn’t feel gentler in a week, Apple’s refund is two taps — no forms, no guilt.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .multilineTextAlignment(.center)
                        .padding(.top, 9)

                    HStack(spacing: 7) {
                        Button("Restore") {
                            Task {
                                await store.restore()
                                if store.isSubscribed { onFinish() }
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                        Text("·").opacity(0.5)
                        Button("Terms") { }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                        Text("·").opacity(0.5)
                        Button("Privacy") { }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 22)
            }
        }
        .animation(reduce ? nil : .rafeFade, value: plan)
    }

    private var mirrorLine: String {
        let count = gk.knocksAll()
        return count > 0
            ? "You knocked on the gate \(count) times — it opens whenever you’re ready."
            : "Your seed days are yours forever — this is everything beyond them."
    }

    private var holdHandlers: (begin: () -> Void, end: () -> Void) {
        (
            {
                guard !reduce else { return }
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                withAnimation(.rafeSpring) { peek = true }
            },
            {
                guard !reduce else { return }
                withAnimation(.rafeFade) { peek = false }
            }
        )
    }

    private func packet(_ option: Plan) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.3)
            withAnimation(reduce ? nil : .rafeSpring) {
                plan = option
                ctaPop = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                withAnimation(reduce ? nil : .rafeSpring) { ctaPop = false }
            }
        } label: {
            HStack(spacing: 11) {
                Text(option.seed)
                    .font(.system(size: 15))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.rafeAccentSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(option.tagline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(option.price)
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(Color.rafeStroke)
                    Text(option.per)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(plan == option ? Color.rafeSurf : Color.rafeOat))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(plan == option ? Color.rafeBrand : .clear, lineWidth: 1.6))
            .overlay(alignment: .topTrailing) {
                if option == .yearly {
                    Text("BEST VALUE · 2 MONTHS FREE")
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.rafeAccent))
                        .offset(x: -10, y: -9)
                }
            }
            .overlay(alignment: .bottom) {
                if option == .yearly {
                    Capsule()
                        .fill(Color.rafeAccent)
                        .frame(width: 120, height: 3)
                        .scaleEffect(x: plan == .yearly ? 1 : 0.2, y: 1)
                        .opacity(plan == .yearly ? 1 : 0)
                        .offset(y: 5)
                }
            }
            .offset(y: plan == option ? -2 : 0)
            .animation(reduce ? nil : .rafeSpring, value: plan == option)
        }
        .buttonStyle(.plain)
    }
}

struct GardenPreview: View {
    var peek: Bool
    var plan: Plan
    var reduce: Bool
    var hold: (begin: () -> Void, end: () -> Void)
    @State private var fly = false
    private let colors = [Color.rafeBrand, Color.rafeAccent, Color.rafeButter]
    private var bloomCount: Int { peek ? 3 : plan.blooms }
    private var showButterfly: Bool { peek ? true : plan.butterfly }
    private var showRibbon: Bool { peek ? true : plan.ribbon }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.rafeTrack, style: .init(lineWidth: 2, dash: [4, 7]))
                .frame(width: 172, height: 172)
            RibbonShape().trim(from: 0, to: showRibbon ? 1 : 0)
                .stroke(Color.rafeAccent, style: .init(lineWidth: 5, lineCap: .round))
                .frame(width: 120, height: 26)
                .offset(y: 74)
                .animation(reduce ? nil : .easeInOut(duration: 0.6).delay(0.2), value: showRibbon)
            ForEach(0..<8, id: \.self) { index in
                let angle = Double(index) / 8 * 2 * .pi - .pi / 2
                flower(index, locked: index >= 5, bloom: index - 5 < bloomCount)
                    .offset(x: cos(angle) * 86, y: sin(angle) * 86)
            }
            butterfly
                .opacity(showButterfly ? 1 : 0)
                .offset(x: fly ? 46 : -10, y: fly ? -18 : 0)
                .rotationEffect(.degrees(fly ? 8 : -6))
                .animation(reduce ? nil : .easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: fly)
            Text(reduce ? "tap to peek the unlocked garden" : "hold to peek the unlocked garden")
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Color.rafeSub.opacity(0.7))
                .offset(y: 104)
        }
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: 0.15, maximumDistance: 80,
                            perform: {}, onPressingChanged: { pressing in
            pressing ? hold.begin() : hold.end()
        })
        .onTapGesture {
            guard reduce else { return }
            hold.begin()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { hold.end() }
        }
        .onAppear {
            if !reduce {
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                    fly = true
                }
            }
        }
    }

    private func flower(_ index: Int, locked: Bool, bloom: Bool) -> some View {
        ZStack {
            ForEach(0..<5, id: \.self) { petal in
                Ellipse()
                    .fill(colors[index % colors.count])
                    .frame(width: 9, height: 15)
                    .offset(y: -8)
                    .rotationEffect(.degrees(Double(petal) * 72))
                    .opacity(locked ? (bloom ? 1 : 0) : 1)
                    .animation(reduce ? nil : .easeOut(duration: 0.5)
                        .delay(Double(max(index - 5, 0)) * 0.12), value: bloom)
                if locked {
                    Ellipse()
                        .stroke(Color.rafeSub.opacity(0.5), style: .init(lineWidth: 1, dash: [2, 3]))
                        .frame(width: 9, height: 15)
                        .offset(y: -8)
                        .rotationEffect(.degrees(Double(petal) * 72))
                        .opacity(bloom ? 0 : 1)
                }
            }
            Circle()
                .fill(locked && !bloom ? Color.rafeTrack : Color.rafeSurf)
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(locked && !bloom ? Color.rafeSub.opacity(0.5) : colors[index % colors.count], lineWidth: 1.4))
        }
    }

    private var butterfly: some View {
        ZStack {
            Ellipse().fill(Color.rafeAccent).frame(width: 12, height: 16).offset(x: -6)
            Ellipse().fill(Color.rafeButter).frame(width: 12, height: 16).offset(x: 6)
            Capsule().fill(Color.rafeStroke).frame(width: 2.5, height: 12)
        }
        .offset(x: -40, y: -55)
    }
}

struct RibbonShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .init(x: rect.minX, y: rect.minY + rect.height * 0.3))
        path.addCurve(to: .init(x: rect.maxX, y: rect.minY + rect.height * 0.3),
                      control1: .init(x: rect.width * 0.3, y: rect.maxY),
                      control2: .init(x: rect.width * 0.7, y: rect.maxY))
        return path
    }
}
