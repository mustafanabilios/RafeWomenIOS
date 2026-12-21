import SwiftUI

@MainActor
struct AppearancePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var themeStore = ThemeStore.shared
    @ObservedObject private var levelStore = LevelStore.shared
    @ObservedObject private var themePurchases = ThemePurchaseStore.shared
    @State private var purchaseMessage: String?
    /// The palette centered in the carousel. It only previews: nothing is
    /// applied until the reader taps "Use this palette" or the centered card.
    @State private var focusedTheme: RafeThemeID?
    @AppStorage("appearance") private var appearanceRaw = AppearanceOption.system.rawValue
    @AppStorage(GrowthPlantStore.Key.enabled) private var gardenEnabled = true
    @AppStorage(WinterTouch.enabledKey) private var winterEnabled = true

    private let themes: [RafeThemeID] = [.meadowLinen, .pearlPeony, .velvetVerdigris, .ivoryOnyx]

    /// The centered palette, falling back to the applied one before the
    /// carousel has laid out.
    private var focus: RafeThemeID {
        focusedTheme ?? (themes.contains(themeStore.selectedThemeID) ? themeStore.selectedThemeID : .meadowLinen)
    }

    /// A color from the centered palette in the current light or dark mode,
    /// so the whole page wears the palette being previewed.
    private func tone(_ token: ThemeColorToken, _ theme: RafeThemeID? = nil) -> Color {
        ThemeStore.palette(theme ?? focus, dark: colorScheme == .dark).color(for: token)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    intro
                    colorModeSection
                    paletteSection
                    gardenSection
                    winterSection
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background {
                // Scoped crossfade: only this color layer animates when the
                // centered palette changes.
                tone(.background)
                    .ignoresSafeArea()
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: focus)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Appearance")
                        .font(.rafeHeadline)
                        .foregroundStyle(tone(.textPrimary))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.rafeHeadline)
                        .foregroundStyle(tone(.accent))
                }
            }
            .overlay(alignment: .bottom) {
                if let whisper = themeStore.activeWhisper {
                    Text(whisper)
                        .font(.rafeFootnote.weight(.semibold).italic())
                        .foregroundStyle(Theme.onScrim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Theme.textPrimary))
                        .padding(.horizontal, 24)
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .onChange(of: themeStore.activeWhisper) { _, whisper in
                guard let whisper else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    if themeStore.activeWhisper == whisper {
                        themeStore.dismissWhisper()
                    }
                }
            }
        }
        .task { await themePurchases.prepare() }
        .onAppear {
            focusedTheme = focus
            // The scroll view can lay out after the first assignment, so the
            // applied palette is asserted once more on the next runloop turn.
            DispatchQueue.main.async { focusedTheme = focus }
        }
        .sensoryFeedback(trigger: focusedTheme) { old, _ in
            old != nil && RafeFeedback.isEnabled ? .selection : nil
        }
        .rafeCenteredContent()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "paintpalette.fill")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(tone(.accent))
                .frame(width: 48, height: 48)
                .background(Circle().fill(tone(.accent).opacity(0.12)))
                .accessibilityHidden(true)
            Text("A space that feels like you.")
                .font(.rafeDisplay)
                .foregroundStyle(tone(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
            Text("Choose a palette and a light that feels comfortable.")
                .font(.rafeSubheadline)
                .foregroundStyle(tone(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var colorModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Color mode")
                .font(.rafeHeadline)
                .foregroundStyle(tone(.textPrimary))
            Picker("Color mode", selection: $appearanceRaw) {
                ForEach(AppearanceOption.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Color mode")
        }
    }

    // MARK: Palettes carousel

    private var paletteSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your palettes")
                .font(.rafeCardTitle)
                .foregroundStyle(tone(.textPrimary))
            Text("Swipe to see Rafe in each palette.")
                .font(.rafeFootnote)
                .foregroundStyle(tone(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
            carousel
            RafeCarouselDots(
                items: themes,
                selection: focus,
                activeColor: tone(.accent),
                inactiveColor: tone(.textSecondary).opacity(0.3),
                reduceMotion: reduceMotion
            )
            paletteDetails(focus)
            if let purchaseMessage {
                Text(purchaseMessage)
                    .font(.rafeFootnote)
                    .foregroundStyle(tone(.textSecondary))
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            Button {
                restoreThemePurchases()
            } label: {
                Text(themePurchases.isBusy ? "Restoring…" : "Restore purchases")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(tone(.accent))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .disabled(themePurchases.isBusy)
        }
    }

    private var carousel: some View {
        let reduce = reduceMotion
        let dark = colorScheme == .dark
        return RafeSnapCarousel(
            items: themes,
            selection: $focusedTheme,
            itemSize: ThemePhoneMockup.size,
            spacing: 14,
            verticalPadding: 18,
            edgeToEdgeInset: 22,
            reduceMotion: reduce
        ) { theme in
            ThemePhoneMockup(theme: theme, dark: dark, parallax: !reduce)
                .contentShape(Rectangle())
                .onTapGesture { cardTapped(theme) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(theme.title))
                .accessibilityValue(Text(accessibilityStatus(theme)))
                .accessibilityHint(Text(theme == focus ? "Double tap to use this palette. Swipe up or down for other palettes." : "Double tap to preview this palette."))
                .accessibilityAddTraits(theme == themeStore.selectedThemeID ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { cardTapped(theme) }
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: moveFocus(by: 1)
                    case .decrement: moveFocus(by: -1)
                    @unknown default: break
                    }
                }
        }
    }

    private func paletteDetails(_ theme: RafeThemeID) -> some View {
        let palette = theme.palette
        let levelUnlocks = Set(levelStore.progress.unlockedThemes)
        let unlocked = theme.isUnlocked(verifiedPurchase: themePurchases.owns(theme), levelUnlocks: levelUnlocks)
        let earned = levelUnlocks.contains(theme.rawValue)
        let selected = themeStore.selectedThemeID == theme
        let requiredMeals = ThemeProductCatalog.requiredMeals(for: theme)
        let price = themePurchases.price(for: theme)
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text(theme.title)
                    .font(.rafeCardTitle)
                    .foregroundStyle(tone(.textPrimary))
                if selected {
                    Text("CURRENT").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(tone(.accent))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(tone(.accent).opacity(0.12)))
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(theme.subtitle)
                .font(.rafeFootnote)
                .foregroundStyle(tone(.textSecondary))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if let namedSwatches = palette.namedSwatches {
                    ForEach(namedSwatches) { swatch in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(swatch.color.color(for: colorScheme))
                                .frame(width: 12, height: 12)
                                .overlay(Circle().strokeBorder(tone(.hairline), lineWidth: 0.7))
                            Text(swatch.name)
                                .font(.themeSans(size: 9, weight: .medium))
                                .foregroundStyle(tone(.textSecondary))
                        }
                    }
                } else {
                    ForEach(Array(palette.swatches.enumerated()), id: \.offset) { _, token in
                        Circle()
                            .fill(palette.color(for: token, scheme: colorScheme))
                            .frame(width: 15, height: 15)
                            .overlay(Circle().strokeBorder(tone(.hairline), lineWidth: 0.7))
                    }
                }
                Text(theme == .meadowLinen ? "Free · Light & dark" : (earned ? "Earned" : (unlocked ? "Purchased" : lockedLevelLabel(theme))) )
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(tone(.textSecondary).opacity(0.82))
                    .padding(.leading, 3)
            }
            .accessibilityElement(children: .combine)

            if !unlocked, let requiredMeals, ThemeProductCatalog.productID(for: theme) != nil {
                VStack(spacing: 2) {
                    Text("\(max(0, requiredMeals - levelStore.count)) meals to earn free")
                        .font(.rafeFootnote.weight(.medium))
                        .foregroundStyle(tone(.textSecondary))
                    if !price.isEmpty {
                        Text("Or buy once · \(price)")
                            .font(.rafeFootnote.weight(.semibold))
                            .foregroundStyle(tone(.accent))
                    }
                }
                .multilineTextAlignment(.center)
                primaryCapsule(
                    price.isEmpty ? "Buy" : "Buy · \(price)",
                    busy: themePurchases.isBusy,
                    action: { buyTheme(theme) }
                )
            } else if selected {
                Label("In use", systemImage: "checkmark.circle.fill")
                    .font(.rafeHeadline)
                    .foregroundStyle(tone(.accent))
                    .padding(.vertical, 8)
            } else if unlocked {
                primaryCapsule("Use this palette", busy: false, action: { applyTheme(theme) })
                    .accessibilityHint("Applies this color palette")
            } else if let whisper = theme.lockedWhisper {
                Text(whisper)
                    .font(.rafeFootnote.weight(.medium))
                    .foregroundStyle(tone(.textSecondary))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The one filled button under the carousel, painted with the centered
    /// palette so it matches the preview above it.
    private func primaryCapsule(_ title: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if busy {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(tone(.onPrimary))
                }
                Text(busy ? "Please wait…" : title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .font(.rafeHeadline)
            .foregroundStyle(tone(.onPrimary))
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Capsule().fill(tone(.primaryFill)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(busy ? "Purchase in progress" : title)
    }

    /// Same call the old list rows made: applies an unlocked palette, or
    /// shows the locked whisper for one that isn't.
    private func applyTheme(_ theme: RafeThemeID) {
        withAnimation(.easeInOut(duration: 0.35)) {
            themeStore.select(theme)
        }
    }

    /// A side card scrolls to the center; the centered card applies.
    private func cardTapped(_ theme: RafeThemeID) {
        if theme != focus {
            if reduceMotion {
                focusedTheme = theme
            } else {
                withAnimation(.snappy) { focusedTheme = theme }
            }
        } else {
            applyTheme(theme)
        }
    }

    private func moveFocus(by step: Int) {
        guard let index = themes.firstIndex(of: focus) else { return }
        let next = min(max(index + step, 0), themes.count - 1)
        guard next != index else { return }
        if reduceMotion {
            focusedTheme = themes[next]
        } else {
            withAnimation(.snappy) { focusedTheme = themes[next] }
        }
    }

    private func accessibilityStatus(_ theme: RafeThemeID) -> String {
        let levelUnlocks = Set(levelStore.progress.unlockedThemes)
        let unlocked = theme.isUnlocked(verifiedPurchase: themePurchases.owns(theme), levelUnlocks: levelUnlocks)
        let position = "\((themes.firstIndex(of: theme) ?? 0) + 1) of \(themes.count)"
        if themeStore.selectedThemeID == theme { return "Selected, \(position)" }
        if unlocked { return "Available, \(position)" }
        return "Locked, \(lockedLevelLabel(theme)), \(position)"
    }

    /// The one switch for the first-meal plant on Home. Off, the summary
    /// card is exactly what it was before the plant existed.
    private var gardenSection: some View {
        Toggle(isOn: $gardenEnabled) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Garden")
                    .font(.rafeHeadline)
                    .foregroundStyle(tone(.textPrimary))
                Text("Show your plant growing on Home since your first meal.")
                    .font(.rafeFootnote)
                    .foregroundStyle(tone(.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(tone(.accent))
        .padding(.top, 4)
        .accessibilityLabel(Text("Garden"))
        .accessibilityHint(Text("Show your plant growing on Home since your first meal."))
    }

    /// The winter touch, shown only while it is winter where she lives.
    @ViewBuilder
    private var winterSection: some View {
        if WinterTouch.isAvailable {
            Toggle(isOn: $winterEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Winter garden")
                        .font(.rafeHeadline)
                        .foregroundStyle(tone(.textPrimary))
                    Text("Snow on your garden from December to February. It falls once, then rests.")
                        .font(.rafeFootnote)
                        .foregroundStyle(tone(.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(tone(.accent))
            .accessibilityLabel(Text("Winter garden"))
            .accessibilityHint(Text("Snow on your garden from December to February."))
        }
    }

    private func lockedLevelLabel(_ theme: RafeThemeID) -> String {
        switch theme {
        case .pearlPeony: "Level 4"
        case .ivoryOnyx: "Level 5"
        case .velvetVerdigris: "Level 7"
        case .lavenderDusk: "Unavailable"
        case .meadowLinen: "Light & dark"
        }
    }

    private func buyTheme(_ theme: RafeThemeID) {
        Task { @MainActor in
            switch await themePurchases.purchase(theme) {
            case .purchased:
                themeStore.select(theme)
                purchaseMessage = "\(theme.title) is ready for your garden."
            case .cancelled:
                break
            case .pending:
                purchaseMessage = "Your purchase is waiting for approval."
            case .unavailable:
                purchaseMessage = "That palette is not available for purchase right now."
            case .unverified:
                purchaseMessage = "The purchase could not be verified. Please try again."
            case .failed:
                purchaseMessage = "The purchase could not be completed. Please try again."
            }
        }
    }

    private func restoreThemePurchases() {
        Task { @MainActor in
            do {
                let restored = try await themePurchases.restorePurchases()
                purchaseMessage = restored ? "Your purchased palettes are restored." : "No previous palette purchases were found."
            } catch {
                purchaseMessage = "Restore couldn't complete. Please try again."
            }
        }
    }
}
