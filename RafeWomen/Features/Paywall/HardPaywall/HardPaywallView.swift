//
//  HardPaywallView.swift
//  RafeWomen
//
//  Hard paywall test, screen 2: the plans. Two plans only: yearly with a
//  free trial (preselected) and monthly with no trial. A timeline says
//  exactly what happens and when. Switching plans morphs the timeline:
//  the rows that stay crossfade their words, the reminder row folds in or
//  out, and the card's height springs to fit. Nothing cuts.
//
//  Honest by design: no fake discount, no countdown timer, no hidden
//  close. Prices, trial length and renewal terms are read live from the
//  App Store, never typed in.
//

import SwiftUI
import StoreKit
import UserNotifications

struct HardPaywallView: View {
    enum Plan: String { case yearly, monthly }

    /// Where it was opened, for the events: "onboarding", "resting" or
    /// "diagnostics".
    let source: String
    let name: String
    /// In onboarding, going back first asks once ("Not ready today?").
    var asksBeforeLeaving = true
    var onLeave: () -> Void
    var onFinish: () -> Void

    @StateObject private var store = RafeStore()
    @Environment(\.rafeStage) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.openURL) private var openURL
    @State private var plan: Plan = .yearly
    @State private var trialEligible = true
    @State private var busy = false
    @State private var showDecline = false
    @State private var viewedAt = Date()

    private var yearly: Product? { store.products[HardPaywallProducts.yearlyTrial] }
    private var monthly: Product? { store.products[HardPaywallProducts.monthly] }
    private var selected: Product? { plan == .yearly ? yearly : monthly }

    /// The Diagnostics preview shows the trial even to an Apple ID that has
    /// already used one (a tester usually has), and says so on screen.
    private var isPreview: Bool { source == "diagnostics" }

    /// The free trial's length in days, when the yearly plan has one and
    /// she can still use it.
    private var trialDays: Int? {
        guard trialEligible || isPreview else { return nil }
        return offerDays
    }

    /// The free trial set on the yearly product in App Store Connect.
    private var offerDays: Int? {
        guard let offer = yearly?.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        let period = offer.period
        switch period.unit {
        case .day: return period.value
        case .week: return period.value * 7
        case .month: return period.value * 30
        case .year: return period.value * 365
        @unknown default: return nil
        }
    }

    private var showsTrial: Bool { plan == .yearly && trialDays != nil }

    var body: some View {
        ZStack {
            Color.rafeLinen.ignoresSafeArea()
            RafeBookSpread {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                        if isPreview, let note = previewNote {
                            Text(note)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.rafeSub)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.rafeButter.opacity(0.25)))
                                .padding(.top, 6)
                        }
                        Text("\(name), your garden\nis ready to open")
                            .font(.themeSerif(size: 27, weight: .bold))
                            .foregroundStyle(Color.rafeStroke)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                        Text("Photo, voice and barcode logging, your season-aware plan and every Insights card. All of Rafe, from your first meal.")
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color.rafeSub)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                            .padding(.horizontal, 6)

                        PaywallTimeline(steps: steps)
                            .padding(.top, 18)

                        if !stage.isBook {
                            planPicker
                                .padding(.top, 14)
                                .padding(.bottom, 12)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, stage.topClearance)
                }
                .scrollBounceBehavior(.basedOnSize)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !stage.isBook { footer }
                }
            } second: {
                // The same two pieces, in the same order, beside the promise.
                ScrollView(showsIndicators: false) {
                    planPicker
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.center)
                .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            }
        }
        .rafeSheet(isPresented: $showDecline) { declineSheet }
        .task {
            viewedAt = .now
            RafeAnalytics.capture("paywall_viewed", ["screen": "hard_paywall", "source": source])
            await store.load()
            if let subscription = yearly?.subscription {
                trialEligible = await subscription.isEligibleForIntroOffer
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Button(action: leaveTapped) {
                Image(systemName: asksBeforeLeaving ? "chevron.backward" : "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.rafeSurf))
                    .overlay(Circle().strokeBorder(Color.rafeHairline, lineWidth: 1))
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel(asksBeforeLeaving ? "Back" : "Close")
            Spacer()
            PaywallFlowers()
                .frame(width: 96, height: 36)
                .accessibilityHidden(true)
            Spacer()
            Button("Restore") { restore() }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .frame(minWidth: 44, minHeight: 44)
                .disabled(busy)
        }
        .padding(.top, 8)
    }

    /// What the Diagnostics preview needs to say about the trial.
    private var previewNote: String? {
        guard yearly != nil else { return nil }
        if offerDays == nil { return "Preview · no free trial is set on rafe.yearly.trial yet" }
        if !trialEligible { return "Preview · this Apple ID already used a Rafe trial, so buying here starts the yearly plan" }
        return nil
    }

    // MARK: - Timeline content

    private var steps: [PaywallTimeline.Step] {
        let yearPrice = yearly?.displayPrice ?? "—"
        let monthPrice = monthly?.displayPrice ?? "—"
        if plan == .yearly, let days = trialDays {
            let ends = Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now
            let endDay = ends.formatted(.dateTime.weekday(.wide))
            return [
                .init(id: "today", symbol: "leaf.fill", style: .brand,
                      title: "Today",
                      detail: "Your whole garden opens. No payment now."),
                .init(id: "reminder", symbol: "bell.fill", style: .butter,
                      title: days > 1 ? "In \(days - 1) day\(days - 1 == 1 ? "" : "s")" : "Before it ends",
                      detail: "Rafe reminds you that your free trial ends tomorrow."),
                .init(id: "end", symbol: "sparkle", style: .petal,
                      title: "In \(days) days · \(endDay)",
                      detail: "Your yearly plan begins at \(yearPrice). Cancel before then and you pay nothing."),
            ]
        }
        if plan == .yearly {
            return [
                .init(id: "today", symbol: "leaf.fill", style: .brand,
                      title: "Today",
                      detail: "Your whole garden opens, and your year begins."),
                .init(id: "end", symbol: "arrow.clockwise", style: .petal,
                      title: "Every year",
                      detail: "It renews at \(yearPrice) on the same day. Cancel anytime in Settings."),
            ]
        }
        return [
            .init(id: "today", symbol: "leaf.fill", style: .brand,
                  title: "Today",
                  detail: "Your whole garden opens, and your first month begins."),
            .init(id: "end", symbol: "arrow.clockwise", style: .petal,
                  title: "Every month",
                  detail: "It renews at \(monthPrice) on the same day. Cancel anytime in Settings."),
        ]
    }

    // MARK: - Plans

    private var planPicker: some View {
        VStack(spacing: 10) {
            planRow(
                .yearly,
                title: "Yearly",
                detail: yearly.map { "about \(($0.price / 12).formatted($0.priceFormatStyle)) a month" } ?? " ",
                price: yearly?.displayPrice,
                badge: trialDays.map { "\($0) days free" }
            )
            planRow(
                .monthly,
                title: "Monthly",
                detail: "no free trial · cancel anytime",
                price: monthly?.displayPrice,
                badge: nil
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plans")
    }

    private func planRow(_ option: Plan, title: String, detail: String, price: String?, badge: String?) -> some View {
        let isOn = plan == option
        return Button {
            guard plan != option else { return }
            RafeFeedback.haptic(.soft(0.5))
            RafeAnalytics.capture("paywall_plan_selected", ["plan": option.rawValue, "source": source])
            withAnimation(reduce ? nil : .rafeSpring) { plan = option }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .strokeBorder(isOn ? Color.rafeBrand : Color.rafeSub.opacity(0.5), lineWidth: isOn ? 7 : 2)
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.rafeSub)
                }
                Spacer(minLength: 8)
                if let price {
                    Text(price)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeBrand)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 62)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isOn ? Color.rafeBrand.opacity(0.09) : Color.rafeSurf)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isOn ? Color.rafeBrand : Color.rafeHairline, lineWidth: isOn ? 2 : 1)
            )
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.rafeOnPetal)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(Color.rafeAccent))
                        .offset(x: -14, y: -11)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityHint(badge ?? "")
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 0) {
            Button(action: purchase) {
                ZStack {
                    if busy {
                        ProgressView().tint(Color.rafeOnBrand)
                    } else {
                        Text(ctaTitle).lineLimit(1).minimumScaleFactor(0.8)
                            .contentTransition(.opacity)
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(Color.rafeBrand))
            }
            .buttonStyle(.plain)
            .disabled(busy || selected == nil)
            .opacity(selected == nil ? 0.6 : 1)

            if let error = store.lastError {
                Text(error)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.rafeBerry)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }

            Text(finePrint)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .padding(.top, 9)

            HStack(spacing: 6) {
                Button("Terms of Use") { openURL(RafeLegal.termsURL) }
                Text("·").accessibilityHidden(true)
                Button("Privacy Policy") { openURL(RafeLegal.privacyURL) }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.rafeSub)
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Color.rafeLinen.ignoresSafeArea(edges: .bottom))
    }

    private var ctaTitle: String {
        if showsTrial { return "Start my free trial" }
        return plan == .yearly ? "Continue with yearly" : "Continue with monthly"
    }

    private var finePrint: String {
        guard let product = selected else { return "Plan details are loading…" }
        if showsTrial, let days = trialDays {
            return "\(days) days free, then \(product.displayPrice) a year. Payment is charged to your Apple ID when the trial ends. Cancel at least 24 hours before it ends in Settings › Apple ID › Subscriptions, and you won’t be charged."
        }
        return RafeLegal.renewalDisclosure(price: product.displayPrice, period: plan == .yearly ? "year" : "month")
    }

    // MARK: - Decline

    private var declineSheet: some View {
        RafeSheetCard(
            title: Text("Not ready today?"),
            icon: { RafeSheetSymbol(systemName: "leaf") }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                RafeSheetMessage(Text("Every photo, voice note and barcode Rafe reads uses AI that costs us something, so the garden opens with a plan. The free trial lets you try all of it first."))
                VStack(alignment: .leading, spacing: 8) {
                    declineCheck(trialDays.map { "No payment for \($0) days" } ?? "Monthly, cancel anytime")
                    declineCheck("A reminder the day before it ends")
                    declineCheck("Cancel in Settings in two taps")
                }
            }
        } actions: {
            Button(trialDays == nil ? "See the plans" : "See my free trial") {
                RafeAnalytics.capture("paywall_decline_resumed", ["source": source])
                showDecline = false
            }
            .buttonStyle(RafeSheetPrimaryButtonStyle())
            Button("Leave for now") {
                RafeAnalytics.capture("paywall_left", [
                    "source": source,
                    "seconds_open": Int(Date().timeIntervalSince(viewedAt)),
                ])
                showDecline = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onLeave() }
            }
            .buttonStyle(RafeSheetSecondaryButtonStyle())
        }
    }

    private func declineCheck(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.rafeBrand)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 14.5))
                .foregroundStyle(Color.rafeStroke)
        }
    }

    // MARK: - Actions

    private func leaveTapped() {
        RafeAnalytics.capture("paywall_back_tapped", ["source": source])
        if asksBeforeLeaving {
            showDecline = true
        } else {
            onLeave()
        }
    }

    private func purchase() {
        guard let product = selected, !busy else { return }
        let startsTrial = showsTrial
        busy = true
        Task {
            await store.purchase(product.id, source: "hard_paywall_\(source)")
            if store.isSubscribed {
                if startsTrial {
                    // The reminder was promised on this page: ask now.
                    if await ReminderScheduler.authorizationStatus() == .notDetermined {
                        _ = await ReminderScheduler.requestAuthorization()
                    }
                }
                await RafeSubscriptionPulse.refresh()
                busy = false
                onFinish()
            } else {
                busy = false
            }
        }
    }

    private func restore() {
        busy = true
        Task {
            await store.restore()
            busy = false
            if store.isSubscribed {
                RafeAnalytics.capture("paywall_restored", ["source": source])
                onFinish()
            }
        }
    }
}

// MARK: - Timeline

/// The "what happens when" card. Rows keep their identity across plans, so
/// switching plans crossfades their words and folds rows in and out
/// instead of swapping the whole card.
struct PaywallTimeline: View {
    enum DotStyle { case brand, butter, petal }

    struct Step: Identifiable, Equatable {
        let id: String
        let symbol: String
        let style: DotStyle
        let title: String
        let detail: String
    }

    let steps: [Step]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                row(step, isLast: index == steps.count - 1)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.94, anchor: .top))
                        )
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.rafeSurf)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.rafeHairline, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func row(_ step: Step, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(dotFill(step.style))
                    Image(systemName: step.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(step.style == .brand ? Color.rafeOnBrand : Color.rafeStroke)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 28, height: 28)
                if !isLast {
                    Capsule()
                        .fill(Color.rafeHairline)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 3)
                        .transition(.opacity)
                }
            }
            .frame(width: 28)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                    .contentTransition(.opacity)
                Text(step.detail)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.rafeSub)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            .padding(.top, 4)
            .padding(.bottom, isLast ? 2 : 14)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func dotFill(_ style: DotStyle) -> Color {
        switch style {
        case .brand: Color.rafeBrand
        case .butter: Color.rafeButter.opacity(0.55)
        case .petal: Color.rafeAccent.opacity(0.45)
        }
    }
}

/// Three small flowers over the title.
struct PaywallFlowers: View {
    var body: some View {
        Canvas { context, size in
            let stems: [(x: CGFloat, top: CGFloat, r: CGFloat)] = [
                (size.width * 0.2, size.height * 0.45, 5.5),
                (size.width * 0.5, size.height * 0.28, 7.5),
                (size.width * 0.8, size.height * 0.45, 5.5),
            ]
            for stem in stems {
                var path = Path()
                path.move(to: CGPoint(x: stem.x, y: size.height))
                path.addLine(to: CGPoint(x: stem.x, y: stem.top))
                context.stroke(path, with: .color(Color.rafeBrand), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                let bloom = CGRect(x: stem.x - stem.r, y: stem.top - stem.r * 1.6, width: stem.r * 2, height: stem.r * 2)
                context.fill(Path(ellipseIn: bloom), with: .color(Color.rafeAccent))
                let heart = bloom.insetBy(dx: stem.r * 0.62, dy: stem.r * 0.62)
                context.fill(Path(ellipseIn: heart), with: .color(Color.rafeButter))
            }
        }
    }
}
