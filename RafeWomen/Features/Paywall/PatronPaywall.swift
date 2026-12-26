//
//  PatronPaywall.swift
//  RafeWomen
//
//  The Pro invitation shown once after the first bloom ceremony (and on
//  fallback triggers). Prices are NEVER hardcoded: the view reads displayPrice
//  from the app's existing subscription offering, preserving its products,
//  entitlement and localized currency as the source of truth.
//

import SwiftUI

// MARK: - Store (existing subscription service, shared prices & entitlement)

@MainActor
final class PatronStore: ObservableObject {
    static let shared = PatronStore()

    @Published var products: [SubscriptionPackage] = []
    @Published var isPro = false
    @Published var busy = false
    @Published var isLoading = true
    @Published var loadError: String?

    private var listener: NSObjectProtocol?

    private init() {
        listener = NotificationCenter.default.addObserver(
            forName: .rafePremiumChanged,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let isPremium = notification.object as? Bool else { return }
            Task { @MainActor in self?.isPro = isPremium }
        }
        Task { await load(); await refresh() }
    }

    deinit {
        if let listener { NotificationCenter.default.removeObserver(listener) }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        let center = SubscriptionCenter.shared
        await center.configureOnce()
        do {
            let offering = try await center.service.currentOffering()
            products = offering.packages.sorted { rank($0) < rank($1) }
            loadError = nil
        } catch {
            products = []
            loadError = error.localizedDescription
        }
    }

    private func rank(_ package: SubscriptionPackage) -> Int {
        switch package.period {
        case .weekly: return 0
        case .monthly: return 1
        case .annual: return 2
        }
    }

    func product(_ id: String) -> SubscriptionPackage? {
        products.first { $0.productIdentifier == id }
    }

    func refresh() async {
        await SubscriptionCenter.shared.refresh()
        isPro = SubscriptionCenter.shared.isPremium
        EntitlementStore.shared.syncPro()
    }

    @discardableResult
    func purchase(_ package: SubscriptionPackage) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            let result = try await SubscriptionCenter.shared.service.purchase(package)
            await refresh()
            await Gatekeeper.shared.refresh()
            let succeeded = result == .success && isPro
            RafePurchaseEvents.send(
                productID: package.productIdentifier,
                result: succeeded ? "success" : (result == .cancelled ? "cancelled" : "failed"),
                source: "patron"
            )
            return succeeded
        } catch {
            RafePurchaseEvents.send(productID: package.productIdentifier, result: "failed", source: "patron")
            await refresh()
            await Gatekeeper.shared.refresh()
            return false
        }
    }

    @discardableResult
    func restore() async -> Bool {
        _ = try? await ThemePurchaseStore.shared.restorePurchases()
        do {
            let result = try await SubscriptionCenter.shared.service.restorePurchases()
            await refresh()
            await Gatekeeper.shared.refresh()
            return result == .success && isPro
        } catch {
            await refresh()
            await Gatekeeper.shared.refresh()
            return isPro
        }
    }
}

// MARK: - Trigger coordinator (when the page may appear)

enum PaywallTrigger: String, Identifiable {
    /// The first mention of Pro. RootView shows it as the soft bottom sheet
    /// (FirstPaywallPolicy), never as the full-screen page.
    case firstBloom
    case weeklyLimit, historyCap, gardenHistory, exportReport
    /// A locked card in the Insights Deck. Like every trigger except
    /// .firstBloom, it opens the app's full plans page (RootView).
    case insights
    /// She tapped "See Rafe Pro" on the soft sheet: the full plans page.
    case upgradeFromSoftAsk
    var id: String { rawValue }
}

@MainActor
final class PaywallCoordinator: ObservableObject {
    @AppStorage("rafe.paywall.firstBloomShown") private var firstBloomShown = false
    @AppStorage("rafe.paywall.lastDeclineEpoch") private var lastDeclineEpoch: Double = 0
    @Published var activeTrigger: PaywallTrigger?

    func evaluate(_ trigger: PaywallTrigger, isPro: Bool) {
        guard !isPro, activeTrigger == nil else { return }
        switch trigger {
        case .firstBloom:
            guard !firstBloomShown else { return }
            firstBloomShown = true
            activeTrigger = trigger
        default:
            let quietDays = (Date().timeIntervalSince1970 - lastDeclineEpoch) / 86400
            guard quietDays > 14 else { return }
            activeTrigger = trigger
        }
    }

    /// An explicit tap on Pro — "unlock" on a locked Insights card. She
    /// asked for the page, so the 14-day quiet period does not apply.
    /// It still never stacks a second page and never shows for a Pro user.
    func present(_ trigger: PaywallTrigger) {
        guard !Gatekeeper.shared.premium, activeTrigger == nil else { return }
        activeTrigger = trigger
    }

    func declined() {
        lastDeclineEpoch = Date().timeIntervalSince1970
        activeTrigger = nil
    }

    func consumed() { activeTrigger = nil }
}

// MARK: - Drawing shapes (logo draws itself beside the bloom)

private struct RafeMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY)
        let radius = min(r.width, r.height) / 2
        p.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
        p.addArc(center: CGPoint(x: c.x, y: c.y + radius * 0.15), radius: radius * 0.62,
                 startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        p.move(to: CGPoint(x: c.x + radius * 0.15, y: c.y - radius * 0.15))
        p.addQuadCurve(to: CGPoint(x: c.x + radius * 0.75, y: c.y - radius * 0.75),
                       control: CGPoint(x: c.x + radius * 0.15, y: c.y - radius * 0.75))
        p.addQuadCurve(to: CGPoint(x: c.x + radius * 0.15, y: c.y - radius * 0.15),
                       control: CGPoint(x: c.x + radius * 0.62, y: c.y - radius * 0.28))
        return p
    }
}

private struct StemCurve: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   control1: CGPoint(x: r.midX - 6, y: r.maxY * 0.66),
                   control2: CGPoint(x: r.midX + 4, y: r.maxY * 0.34))
        return p
    }
}

private struct Swoosh: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: r.midX, y: r.midY + 4), radius: r.width * 0.30,
                 startAngle: .degrees(150), endAngle: .degrees(20), clockwise: false)
        return p
    }
}

private struct LeafShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY), control: CGPoint(x: r.maxX * 0.45, y: r.maxY * 0.45))
        return p
    }
}

struct RafeMarkFull: View {
    var revealed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            Circle().stroke(Color.rafeInk.opacity(0.25),
                            style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            Text("ر")
                .font(.system(size: 30, weight: .bold, design: .serif))
                .foregroundStyle(Color(red: 0.36, green: 0.17, blue: 0.24))
                .offset(x: -2, y: -3)
                .opacity(revealed ? 1 : 0)
                .scaleEffect(revealed ? 1 : 0.7)
                .animation(reduce ? nil : .spring(response: 0.5, dampingFraction: 0.75).delay(0.05), value: revealed)
            Swoosh()
                .trim(from: 0, to: revealed ? 1 : 0)
                .stroke(Color(red: 0.80, green: 0.42, blue: 0.38),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .animation(reduce ? nil : .easeInOut(duration: 0.5).delay(0.15), value: revealed)
            LeafShape()
                .fill(Color(red: 0.63, green: 0.72, blue: 0.60))
                .frame(width: 16, height: 16)
                .offset(x: 15, y: -15)
                .scaleEffect(revealed ? 1 : 0)
                .rotationEffect(.degrees(revealed ? 0 : -30))
                .animation(reduce ? nil : .spring(response: 0.45, dampingFraction: 0.65).delay(0.4), value: revealed)
            Circle().fill(Color.rafeMint).frame(width: 4, height: 4)
                .offset(x: -15, y: -17)
                .opacity(revealed ? 1 : 0)
                .animation(reduce ? nil : .easeOut.delay(0.55), value: revealed)
            Circle().fill(Color.rafeBerry).frame(width: 5, height: 5)
                .offset(x: 5, y: 19)
                .opacity(revealed ? 1 : 0)
                .animation(reduce ? nil : .easeOut.delay(0.6), value: revealed)
        }
    }
}

// MARK: - The page

struct PatronPaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var store = PatronStore.shared
    var coordinator: PaywallCoordinator

    @State private var bloomed = false
    @State private var markProgress: CGFloat = 0
    @State private var sketchVisible = true
    @State private var markRevealed = false
    @State private var mode = 0                       // 0 free, 1 pro
    @State private var selectedID = ""
    @State private var listSeed = UUID()
    @State private var burst: [BurstPetal] = []
    @State private var purchased = false
    @State private var premiumChecked = false
    @State private var toast: String?

    private struct BurstPetal: Identifiable {
        let id = UUID()
        let angle: Double
        let distance: CGFloat
        let spin: Double
        let color: Color
    }

    private var freeList: [(String, String)] {
        let weeklyLimit = WeeklyModelAnalysisLimit.maximumSuccessfulAnalyses
        let analysisWord = weeklyLimit == 1 ? "estimate" : "estimates"
        return [
            ("\(weeklyLimit) meal \(analysisWord) a week", "describe your plate in words"),
            ("3 photo & barcode scans to try", "then they're part of Pro"),
            ("30-day meadow memory", "your recent blooms, safe"),
            ("200+ familiar foods", "quick matches for everyday meals"),
            ("\(GateConfig.savedMeals) saved meals", "keep your favourite plates close"),
            ("Meadow, bouquet & whispers", "the whole soul of Rafe"),
            ("Privacy, free forever", "no ads, no tracing, no selling")
        ]
    }
    /// The Pro column reads the catalogue, so a new ProFeature appears here with
    /// no paywall edit.
    private var proList: [(String, String)] {
        Gate.proBenefits.map { ($0.title, $0.whisper) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.rafeLinen.ignoresSafeArea()
            AmbientPetals().allowsHitTesting(false)

            RafeBookSpread {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                        segControl
                        listSection
                        if !stage.isBook { choice }
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 40)
                    .padding(.bottom, 34)
                }
            } second: {
                // Short enough to sit in the middle of its page.
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) { choice }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 34)
                        .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.center)
            }

            if let toast {
                Text(toast)
                    .font(.themeSerif(size: 12, weight: .semibold).italic())
                    .foregroundStyle(Color.rafeLinen)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(Capsule().fill(Color.rafeStroke))
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            burstLayer
        }
        .onAppear {
            selectDefaultPlanIfNeeded()
            Task {
                await store.refresh()
                if store.isPro { dismiss() }
                else { premiumChecked = true }
            }
            if reduce {
                bloomed = true
                sketchVisible = false
                markRevealed = true
                markProgress = 1
            } else {
                withAnimation(.easeOut(duration: 0.7).delay(0.2)) { bloomed = true }
                withAnimation(.easeInOut(duration: 1.3).delay(0.35)) { markProgress = 1 }
            }
        }
        .onChange(of: store.products.map(\.id)) { _, _ in
            selectDefaultPlanIfNeeded()
        }
        .onChange(of: store.isPro) { _, isPro in
            if isPro { dismiss() }
        }
        .overlay {
            if !premiumChecked {
                ZStack {
                    Color.rafeLinen.ignoresSafeArea()
                    ProgressView().tint(Color.rafeBrand)
                }
            }
        }
    }

    // MARK: header (bloom + self-drawing logo)

    /// The plans, the button and the way to stay free: under the list on a
    /// phone, beside it with two pages.
    @ViewBuilder
    private var choice: some View {
        plans
        ctaButton
        renewalDisclosure
        stayFree
        footer
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 18) {
                ZStack {
                    RafeMark()
                        .trim(from: 0, to: markProgress)
                        .stroke(Color.rafeInk.opacity(0.55),
                                style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3, 4]))
                        .opacity(sketchVisible ? 1 : 0)
                    RafeMarkFull(revealed: markRevealed)
                }
                .frame(width: 62, height: 62)
                .onChange(of: markProgress) { _, progress in
                    guard progress >= 1, !reduce else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        withAnimation(.smooth(duration: 0.45)) { sketchVisible = false }
                        markRevealed = true
                    }
                }
                bloom
            }
            .frame(height: 150)

            Text("YOUR FIRST BLOOM IS PLANTED")
                .font(.system(size: 10, weight: .bold))
                .tracking(2.5)
                .foregroundStyle(Color.rafeBrand)
                .rise(1.5)
            Text("The garden remembers\nyou now.")
                .font(.themeSerif(size: 29, weight: .heavy))
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.rafeStroke)
                .rise(1.65)
            Text("Minutes ago Rafe didn't know your kitchen. Now she holds your first plate — and a flower grew exactly where your honesty landed.")
                .font(.themeSerif(size: 13.5, weight: .semibold).italic())
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.rafeStroke.opacity(0.6))
                .frame(maxWidth: 300)
                .rise(1.8)
        }
    }

    private var bloom: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.rafeButter.opacity(0.5), .clear],
                                     center: .center, startRadius: 0, endRadius: 60))
                .frame(width: 120, height: 120)
                .scaleEffect(bloomed ? 1 : 0.6)
                .opacity(bloomed ? 1 : 0)
            StemCurve()
                .trim(from: 0, to: bloomed ? 1 : 0)
                .stroke(Color.rafeBrand, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 40, height: 86)
                .offset(y: 34)
            ForEach(0..<5, id: \.self) { i in
                Ellipse()
                    .fill(Color.rafeButter)
                    .frame(width: 26, height: 44)
                    .offset(y: -21)
                    .rotationEffect(.degrees(Double(i) * 72))
                    .scaleEffect(bloomed ? 1 : 0)
                    .animation(reduce ? nil : .spring(response: 0.55, dampingFraction: 0.7).delay(0.85 + Double(i) * 0.1), value: bloomed)
            }
            Circle()
                .fill(Color.rafeBerry)
                .frame(width: 18, height: 18)
                .scaleEffect(bloomed ? 1 : 0)
                .animation(reduce ? nil : .spring(response: 0.45, dampingFraction: 0.6).delay(1.35), value: bloomed)
        }
        .frame(width: 130, height: 150)
    }

    // MARK: segmented comparison

    private var segControl: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.rafeOat)
            GeometryReader { bar in
                Capsule()
                    .fill(Color.rafeBrand)
                    .padding(4)
                    .frame(width: bar.size.width / 2)
                    .offset(x: mode == 1 ? bar.size.width / 2 : 0)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: mode)
            }
            HStack(spacing: 0) {
                segButton("Free keeps", 0)
                segButton("Pro keeps forever", 1)
            }
        }
        .frame(height: 44)
        .padding(.top, 18)
        .rise(1.95)
    }

    private func segButton(_ title: String, _ index: Int) -> some View {
        Button {
            mode = index
            listSeed = UUID()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(mode == index ? Color.rafeLinen : Color.rafeStroke.opacity(0.6))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.rafePress)
    }

    private var listSection: some View {
        let items = mode == 0 ? freeList : proList
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.rafeBrand)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.rafeBrand.opacity(0.12)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.0).font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Text(item.1).font(.system(size: 10.5))
                            .foregroundStyle(Color.rafeStroke.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
                .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .id(listSeed)
        .frame(minHeight: 158, alignment: .top)
        .animation(.smooth(duration: 0.35), value: listSeed)
    }

    // MARK: plans (prices and purchases use the existing subscription service)

    private var plans: some View {
        VStack(spacing: 9) {
            ForEach(store.products) { product in
                planCard(product)
            }
            if store.products.isEmpty {
                if store.isLoading {
                    ProgressView().padding(.vertical, 20)
                } else {
                    VStack(spacing: 8) {
                        Text(store.loadError ?? "Plans are unavailable right now.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.rafeStroke.opacity(0.65))
                            .multilineTextAlignment(.center)
                        Button("Try again") { Task { await store.load() } }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.rafeBrand)
                    }
                    .padding(.vertical, 16)
                }
            }
        }
        .padding(.top, 14)
        .rise(2.1)
    }

    private func planCard(_ product: SubscriptionPackage) -> some View {
        let selected = selectedID == product.id
        return Button {
            selectedID = product.id
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title(for: product))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(tagline(for: product))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.rafeStroke.opacity(0.55))
                }
                Spacer(minLength: 0)
                // UNIFIED PRICE: read from the current subscription offering.
                Text(product.displayPrice)
                    .font(.themeSerif(size: 17, weight: .heavy))
                    .foregroundStyle(Color.rafeStroke)
            }
            .padding(.horizontal, 15).padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.rafeLinen)
                    .shadow(color: Color.rafeBrand.opacity(selected ? 0.16 : 0), radius: 14, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(selected ? Color.rafeBrand : Color.clear, lineWidth: 2)
            )
            .overlay(alignment: .topLeading) {
                if let badge = badge(for: product) {
                    Text(badge.text).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(badge.color))
                        .offset(x: 16, y: -9)
                }
            }
            .scaleEffect(selected ? 1.02 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: selectedID)
        }
        .buttonStyle(.rafePress)
    }

    private func selectDefaultPlanIfNeeded() {
        guard store.product(selectedID) == nil,
              let package = store.products.first(where: { $0.period == .annual }) ?? store.products.first else { return }
        selectedID = package.id
    }

    private func title(for package: SubscriptionPackage) -> String {
        switch package.period {
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .annual: return "Yearly"
        }
    }

    private func tagline(for package: SubscriptionPackage) -> String {
        switch package.period {
        case .weekly: return "try the soil"
        case .monthly: return "grow month by month"
        case .annual: return "grow with the seasons"
        }
    }

    private func badge(for package: SubscriptionPackage) -> (text: String, color: Color)? {
        if package.period == .annual { return ("YEARLY PLAN", Color.rafeButter) }
        if package.period == .weekly { return ("GENTLE START", Color.rafeBerry.opacity(0.7)) }
        return nil
    }

    // MARK: CTA + footer

    private var ctaButton: some View {
        Button(action: purchase) {
            VStack(spacing: 3) {
                Text(purchased ? "Welcome, patron 🌿" : "Begin my Pro season")
                    .font(.system(size: 15, weight: .bold))
                Text(subline)
                    .font(.system(size: 10, weight: .medium))
                    .opacity(0.85)
            }
            .foregroundStyle(Color.rafeLinen)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Capsule().fill(Color.rafeBrand))
        }
        .disabled(store.busy || purchased || store.isPro || store.product(selectedID) == nil)
        .padding(.top, 16)
        .rise(2.25)
    }

    private var subline: String {
        guard let package = store.product(selectedID) else { return "cancel anytime, keep the garden" }
        let unit: String
        switch package.period {
        case .weekly: unit = "week"
        case .monthly: unit = "month"
        case .annual: unit = "year"
        }
        return purchased ? "your meadow now remembers everything"
                         : "billed per \(unit) · cancel anytime"
    }

    private var stayFree: some View {
        Button {
            coordinator.declined()
            showToast("the garden stays open — always 🌿")
            dismiss()
        } label: {
            Text("Stay free — the garden still opens its arms.")
                .font(.themeSerif(size: 12, weight: .semibold).italic())
                .foregroundStyle(Color.rafeStroke.opacity(0.6))
                .padding(.top, 12)
        }
        .buttonStyle(.rafePress)
        .rise(2.4)
    }

    private var renewalDisclosure: some View {
        Group {
            if let package = store.product(selectedID) {
                switch package.period {
                case .weekly:
                    Text(RafeLegal.renewalDisclosure(price: package.displayPrice, period: "week"))
                case .monthly:
                    Text(RafeLegal.renewalDisclosure(price: package.displayPrice, period: "month"))
                case .annual:
                    Text(RafeLegal.renewalDisclosure(price: package.displayPrice, period: "year"))
                }
            }
        }
        .font(.system(size: 9.5, weight: .medium))
        .foregroundStyle(Color.rafeStroke.opacity(0.55))
        .multilineTextAlignment(.center)
        .lineSpacing(2)
        .padding(.top, 8)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button("Restore purchases") {
                Task { await store.restore(); showToast(store.isPro ? "welcome back, patron 🌿" : "no previous purchases found") }
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(Color.rafeStroke.opacity(0.6))

            HStack(spacing: 18) {
                Link("Terms of Use", destination: RafeLegal.termsURL)
                Link("Privacy Policy", destination: RafeLegal.privacyURL)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(Color.rafeStroke.opacity(0.6))
        }
        .padding(.top, 10)
        .rise(2.4)
    }

    // MARK: actions

    private func purchase() {
        guard let product = store.product(selectedID) else { return }
        Task {
            let ok = await store.purchase(product)
            if ok {
                purchased = true
                fireBurst()
                coordinator.consumed()
                showToast("the garden bows to its patron 🌿")
                try? await Task.sleep(for: .seconds(1.6))
                dismiss()
            } else {
                showToast("no charge made — the garden waits patiently")
            }
        }
    }

    private func fireBurst() {
        guard !reduce else { return }
        let colors: [Color] = [.rafeButter, .rafeBerry, .rafeBrand.opacity(0.7), Color(rafe: .lilac)]
        burst = (0..<16).map { _ in
            BurstPetal(angle: .random(in: 0...(2 * .pi)),
                       distance: .random(in: 90...210),
                       spin: .random(in: -540...540),
                       color: colors.randomElement()!)
        }
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            burst = []
        }
    }

    private var burstLayer: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(burst) { petal in
                    Capsule()
                        .fill(petal.color)
                        .frame(width: 10, height: 14)
                        .position(x: geo.size.width / 2, y: geo.size.height - 150)
                        .modifier(BurstMotion(angle: petal.angle, distance: petal.distance, spin: petal.spin))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            withAnimation { toast = nil }
        }
    }
}

// MARK: - Burst motion

private struct BurstMotion: ViewModifier {
    let angle: Double
    let distance: CGFloat
    let spin: Double
    @State private var go = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(go ? 1 : 0.4)
            .offset(x: go ? cos(angle) * distance : 0,
                    y: go ? sin(angle) * distance - 60 : 0)
            .rotationEffect(.degrees(go ? spin : 0))
            .opacity(go ? 0 : 1)
            .onAppear {
                withAnimation(.interpolatingSpring(stiffness: 55, damping: 14)) { go = true }
            }
    }
}

// MARK: - Ambient petals

private struct AmbientPetals: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                for i in 0..<8 {
                    let seed = Double(i) * 1.7
                    let x = (sin(seed * 3.1) * 0.5 + 0.5) * size.width
                    let progress = ((t * 0.045) + seed * 0.13).truncatingRemainder(dividingBy: 1)
                    let y = progress * (size.height + 60) - 30
                    let sway = sin(t * 0.8 + seed) * 22
                    var rect = CGRect(x: x + sway, y: y, width: 9, height: 13)
                    rect.origin.x = rect.origin.x.truncatingRemainder(dividingBy: size.width)
                    let color: Color = [Color.rafeButter, Color.rafeBerry, Color.rafeBrand][i % 3]
                    context.opacity = 0.28
                    context.fill(Ellipse().path(in: rect), with: .color(color))
                }
            }
        }
    }
}

// MARK: - Helpers

private extension View {
    func rise(_ delay: Double) -> some View {
        modifier(RiseModifier(delay: delay))
    }
}

private struct RiseModifier: ViewModifier {
    let delay: Double
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : 14)
            .onAppear {
                if reduce { on = true }
                else {
                    withAnimation(.easeOut(duration: 0.7).delay(delay)) { on = true }
                }
            }
    }
}

private extension Color {
    enum rafe { case lilac }
    init(rafe: rafe) { self = Color(red: 0.72, green: 0.75, blue: 0.91) }
}

// MARK: - Preview

#Preview {
    PatronPaywallView(coordinator: PaywallCoordinator())
}
