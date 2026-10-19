import SwiftUI

struct PaywallV2View: View {
    var onBack: () -> Void
    var onFinish: () -> Void
    @StateObject private var store = RafeStore()
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var plan: Plan = .yearly
    @State private var entered = false

    enum Plan: String, CaseIterable {
        case weekly, monthly, yearly
        var storeProductId: String {
            switch self {
            case .weekly: "rafe.weekly"
            case .monthly: "rafe.monthly"
            case .yearly: "rafe.yearly"
            }
        }
        var price: String { switch self { case .weekly: "$4.99"; case .monthly: "$9.99"; case .yearly: "$59.99" } }
        var per: String { switch self { case .weekly: "per week"; case .monthly: "per month"; case .yearly: "per year" } }
        var cta: String { self == .yearly ? "Start my 7-day free trial" : "Continue with \(rawValue)" }
        var micro: String {
            switch self {
            case .weekly:  return "$4.99/week · cancel anytime in Settings"
            case .monthly: return "$9.99/month · cancel anytime in Settings"
            case .yearly:  return "Then $59.99/year · cancel anytime in Settings · trial reminds you 24h before"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button("Maybe later") { onFinish() }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            RafeLogoStatic(variant: .full, size: 96)
                .frame(maxWidth: .infinity).padding(.top, 4)
            Text("Your whole journey,")
                .font(.system(size: 29, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .frame(maxWidth: .infinity)
            Text("gently guided.")
                .font(.system(size: 29, weight: .bold, design: .serif).italic())
                .foregroundStyle(Color.rafeClay)
                .frame(maxWidth: .infinity)
            Text(persuasion)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, 8)

            values.padding(.top, 16)
            plans.padding(.top, 14)
            Spacer(minLength: 10)
            ctaBlock
        }
        .onAppear { withAnimation(.rafeFade.delay(0.1)) { entered = true } }
    }

    private var persuasion: String {
        let n = data.name.trimmingCharacters(in: .whitespaces)
        let who = n.isEmpty ? "Your" : "\(n), your"
        return "\(who) \(data.stage?.title.lowercased() ?? "personal") plan is ready —\nunlock everything Rafe can be."
    }
private var values: some View {
        VStack(spacing: 9) {
            valueRow("AI meal logging in words", "Describe your plate — Rafe estimates it instantly.",
                     "sparkles", Color.rafeAccentSoft, Color.rafeStroke)
            valueRow("Targets that listen to your season", "Cycle, pregnancy, nursing — never one-size-fits-all.",
                     "moon", Color.rafeSelCard, Color.rafeBrand)
            valueRow("Insights that explain, never judge", "Patterns across weeks, cycles and cravings.",
                     "chart.line.uptrend.xyaxis", Color.rafeButter.opacity(0.35), Color.rafeClay)
        }
    }
    private func valueRow(_ t: String, _ s: String, _ icon: String, _ bg: Color, _ fg: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                .foregroundStyle(fg).frame(width: 36, height: 36)
                .background(Circle().fill(bg))
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.rafeStroke)
                Text(s).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.rafeSub)
            }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeSurf))
        .opacity(entered ? 1 : 0).offset(y: entered ? 0 : 12)
    }

    private var plans: some View {
        VStack(spacing: 10) {
            planRow(.weekly, eq: "Flexibility first")
            planRow(.monthly, eq: "A gentle monthly rhythm")
            planRow(.yearly, eq: "≈ $5.00 / month", badge: "BEST VALUE · 2 MONTHS FREE", save: true)
        }
    }
private func planRow(_ p: Plan, eq: String, badge: String? = nil, save: Bool = false) -> some View {
        let sel = plan == p
        return Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.rafeSpring) { plan = p }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().strokeBorder(sel ? Color.rafeBrand : Color.rafeTrack, lineWidth: 1.8)
                        .frame(width: 22, height: 22)
                    if sel {
                        Circle().fill(Color.rafeBrand).frame(width: 22, height: 22)
                        CheckSmall().stroke(Color.rafeOnBrand,
                            style: .init(lineWidth: 2.4, lineCap: .round))
                            .frame(width: 14, height: 14)
                            .transition(.scale)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.rawValue.capitalized).font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                    HStack(spacing: 5) {
                        Text(eq).font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.rafeSub)
                        if save {
                            Text("SAVE 50%").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.rafeStroke)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Color.rafeAccentSoft))
                        }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(p.price).font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(Color.rafeStroke)
                    Text(p.per).font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.7))
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(sel ? Color.rafeSurf : Color.rafeOat))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(sel ? Color.rafeBrand : .clear, lineWidth: 1.6))
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge).font(.system(size: 9.5, weight: .bold)).tracking(1)
                        .foregroundStyle(Color(hex: 0x1F3A34))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Color.rafeAccent))
                        .offset(x: -14, y: -9)
                }
            }
        }
        .buttonStyle(.plain)
        .opacity(entered ? 1 : 0).offset(y: entered ? 0 : 14)
    }
private var ctaBlock: some View {
        VStack(spacing: 9) {
            Button {
                Task {
                    await store.purchase(plan.storeProductId)
                    if store.isSubscribed { onFinish() }
                }
            } label: {
                Text(plan.cta).font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            Group {
                if let error = store.lastError {
                    Text(error)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeBerry)
                        .multilineTextAlignment(.center)
                } else {
                    Text(plan.micro)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub.opacity(0.8))
                        .multilineTextAlignment(.center)
                }
            }
            .id(plan)
            .transition(.opacity)
            HStack(spacing: 14) {
                Button("Restore") {
                    Task {
                        await store.restore()
                        if store.isSubscribed { onFinish() }
                    }
                }
                Text("·"); Button("Terms") { }
                Text("·"); Button("Privacy") { }
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Color.rafeSub.opacity(0.7))
            .padding(.bottom, 20)
        }
        .animation(.rafeFade, value: plan)
        .animation(.rafeFade, value: store.lastError)
    }
}
private struct CheckSmall: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 6*s, y: r.minY + 12.5*s))
        p.addLine(to: CGPoint(x: r.minX + 10*s, y: r.minY + 16.5*s))
        p.addLine(to: CGPoint(x: r.minX + 18*s, y: r.minY + 8*s))
        return p
    }
}