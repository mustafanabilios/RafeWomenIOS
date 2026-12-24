//
//  PaywallView.swift
//  RafeWomen
//
//  The paywall: weekly, monthly and annual plans with display prices
//  read live from RevenueCat, purchase and restore actions returning
//  SubscriptionResult, and a premium-active state. Presented from the
//  premium status card in Profile; the free experience stays complete
//  either way.
//

import SwiftUI

// MARK: - Entry point

/// The Profile row that opens the paywall and reflects premium state.
struct PremiumStatusCard: View {
    @ObservedObject private var gk = Gatekeeper.shared
    @State private var isPaywallPresented = false

    var body: some View {
        Button {
            guard !gk.premium else { return }
            isPaywallPresented = true
        } label: {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: gk.premium ? "checkmark.seal.fill" : "sparkles")
                    .font(.title3)
                    .foregroundStyle(RafeColor.coral)
                    .frame(width: 44, height: 44)
                    .background(RafeColor.coralSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Rafe Premium")
                        .font(.rafeCardTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text(gk.premium
                         ? "Active — thank you for supporting Rafe."
                         : "Support Rafe's gentle mission and unlock premium extras.")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: RafeSpacing.s)

                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RafeColor.border)
            }
            .rafeCard()
        }
        .buttonStyle(.plain)
        .disabled(gk.premium)
        .task {
            await Gatekeeper.shared.refresh()
        }
        .onChange(of: gk.premium) { _, isPremium in
            if isPremium { isPaywallPresented = false }
        }
        .rafePageSheet(isPresented: $isPaywallPresented) {
            PaywallView()
        }
    }
}

// MARK: - Paywall

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gk = Gatekeeper.shared

    @State private var offering: SubscriptionOffering?
    @State private var isLoadingOffering = true
    @State private var isCheckingPremium = true
    @State private var loadErrorMessage: String?
    @State private var selectedPackageID: String?
    @State private var isPurchasing = false
    @State private var isRestoring = false
    @State private var statusMessage: String?
    @State private var isStatusError = false

    private var selectedPackage: SubscriptionPackage? {
        offering?.packages.first { $0.productIdentifier == selectedPackageID }
    }

    private var isBusy: Bool { isPurchasing || isRestoring }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "Rafe Premium",
                subtitle: "Support Rafe's gentle mission. Prices come straight from the App Store."
            ) {
                dismiss()
            }

            ScrollView {
                VStack(spacing: RafeSpacing.m) {
                    if gk.premium {
                        activeCard
                    } else if isLoadingOffering {
                        VStack(spacing: RafeSpacing.s) {
                            ProgressView()
                                .tint(RafeColor.coral)
                            Text("Loading plans…")
                                .font(.rafeFootnote)
                                .foregroundStyle(RafeColor.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, RafeSpacing.xl)
                    } else if let offering {
                        benefitsCard

                        ForEach(offering.packages) { package in
                            packageRow(package)
                        }

                        RafePrimaryButton(
                            title: purchaseButtonTitle,
                            iconName: "lock.open"
                        ) {
                            purchaseSelected()
                        }
                        .disabled(isBusy || selectedPackageID == nil)

                        RafeSecondaryButton(title: "Restore purchases") {
                            restore()
                        }
                        .disabled(isBusy)

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.rafeFootnote)
                                .foregroundStyle(isStatusError ? RafeColor.coral : RafeColor.sage)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                        }

                        RafeInfoNote(
                            iconName: "arrow.triangle.2.circlepath",
                            text: "Subscriptions renew automatically until cancelled. You can manage or cancel any time in your App Store settings."
                        )
                    } else {
                        RafeEmptyState(
                            iconName: "sparkles",
                            title: "Plans unavailable",
                            message: loadErrorMessage ?? "We couldn't load plans right now. Check your connection and try again shortly."
                        )

                        RafeSecondaryButton(title: "Try again") {
                            Task { await loadOffering() }
                        }
                    }
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.xl)
            }
        }
        .background(RafeColor.background.ignoresSafeArea())
        .task {
            await Gatekeeper.shared.refresh()
            isCheckingPremium = false
            guard !Gatekeeper.shared.premium else {
                dismiss()
                return
            }
            await loadOffering()
        }
        .onChange(of: gk.premium) { _, isPremium in
            if isPremium { dismiss() }
        }
        .overlay {
            if isCheckingPremium {
                ZStack {
                    RafeColor.background.ignoresSafeArea()
                    ProgressView("Checking subscription…")
                        .tint(RafeColor.coral)
                }
            }
        }
    }

    // MARK: Cards

    private var activeCard: some View {
        VStack(spacing: RafeSpacing.s) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle.weight(.light))
                .foregroundStyle(RafeColor.sage)
                .frame(width: 64, height: 64)
                .background(RafeColor.sageSoft)
                .clipShape(Circle())

            Text("Premium is active")
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)

            Text("Thank you for supporting Rafe's gentle, ad-free mission. Everything is already unlocked for you.")
                .font(.rafeSubheadline)
                .foregroundStyle(RafeColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RafeSpacing.l)
        .padding(.horizontal, RafeSpacing.l)
        .background(RafeColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(RafeColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
    }

    private var benefitsCard: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.s) {
            benefitRow("sparkles", "Every feature in Rafe, unlocked")
            benefitRow("heart", "Direct support for Rafe's calm, ad-free mission")
            benefitRow("gift", "New stage-aware extras as they arrive")
        }
        .rafeCard()
    }

    private func benefitRow(_ iconName: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: RafeSpacing.s) {
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(RafeColor.sage)
                .frame(width: 24)
            Text(text)
                .font(.rafeSubheadline)
                .foregroundStyle(RafeColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func packageRow(_ package: SubscriptionPackage) -> some View {
        let isSelected = package.productIdentifier == selectedPackageID
        return Button {
            selectedPackageID = package.productIdentifier
        } label: {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: periodIcon(package.period))
                    .font(.title3)
                    .foregroundStyle(isSelected ? RafeColor.coral : RafeColor.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(isSelected ? RafeColor.coralSoft : RafeColor.sageSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(package.title)
                        .font(.rafeHeadline)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text(periodCaption(package.period))
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                }

                Spacer(minLength: RafeSpacing.s)

                if !package.displayPrice.isEmpty {
                    Text(package.displayPrice)
                        .font(.rafeHeadline)
                        .foregroundStyle(RafeColor.textPrimary)
                }

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(isSelected ? RafeColor.coral : RafeColor.border)
            }
            .padding(RafeSpacing.m)
            .background(RafeColor.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                    .stroke(isSelected ? RafeColor.coral : RafeColor.border,
                            lineWidth: isSelected ? 1.5 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        }
        .buttonStyle(.rafePress)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Actions

    private func loadOffering() async {
        isLoadingOffering = true
        loadErrorMessage = nil
        defer { isLoadingOffering = false }
        do {
            let loaded = try await SubscriptionCenter.shared.service.currentOffering()
            offering = loaded
            // Default to the annual plan when present, else the first.
            selectedPackageID = loaded.packages.first { $0.period == .annual }?.productIdentifier
                ?? loaded.packages.first?.productIdentifier
        } catch {
            offering = nil
            loadErrorMessage = error.localizedDescription
        }
    }

    private func purchaseSelected() {
        guard let package = selectedPackage else { return }
        Task {
            isPurchasing = true
            defer { isPurchasing = false }
            do {
                let result = try await SubscriptionCenter.shared.service.purchase(package)
                await refreshSubscriptionAndGatekeeper()
                handle(result, successMessage: "Welcome to Rafe Premium — thank you for your support.")
            } catch {
                await refreshSubscriptionAndGatekeeper()
                showStatus(error.localizedDescription, isError: true)
            }
        }
    }

    private func restore() {
        Task {
            isRestoring = true
            defer { isRestoring = false }
            do {
                _ = try? await ThemePurchaseStore.shared.restorePurchases()
                let result = try await SubscriptionCenter.shared.service.restorePurchases()
                await refreshSubscriptionAndGatekeeper()
                handle(result, successMessage: "Purchases restored — access has been refreshed.")
            } catch {
                await refreshSubscriptionAndGatekeeper()
                showStatus(error.localizedDescription, isError: true)
            }
        }
    }

    private func refreshSubscriptionAndGatekeeper() async {
        await SubscriptionCenter.shared.refresh()
        await Gatekeeper.shared.refresh()
    }

    private func handle(_ result: SubscriptionResult, successMessage: String) {
        switch result {
        case .success:
            Task {
                await Gatekeeper.shared.refresh()
                showStatus(successMessage, isError: false)
                try? await Task.sleep(for: .seconds(1.4))
                dismiss()
            }
        case .cancelled:
            break
        case .failed(let message):
            showStatus(message, isError: true)
        }
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusMessage = message
        isStatusError = isError
    }

    // MARK: Copy helpers

    private var purchaseButtonTitle: String {
        guard let selectedPackage, !selectedPackage.displayPrice.isEmpty else { return "See plans" }
        return "Continue — \(selectedPackage.displayPrice)"
    }

    private func periodIcon(_ period: SubscriptionPeriod) -> String {
        switch period {
        case .weekly: return "calendar.badge.clock"
        case .monthly: return "calendar"
        case .annual: return "leaf"
        }
    }

    private func periodCaption(_ period: SubscriptionPeriod) -> String {
        switch period {
        case .weekly: return "Billed every week"
        case .monthly: return "Billed every month"
        case .annual: return "Best value — billed yearly"
        }
    }
}

#Preview {
    PaywallView()
        .tint(RafeColor.coral)
}
