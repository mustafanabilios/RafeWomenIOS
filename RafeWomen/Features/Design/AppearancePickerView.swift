import SwiftUI

struct AppearancePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var themeStore = ThemeStore.shared
    @AppStorage("appearance") private var appearanceRaw = AppearanceOption.system.rawValue

    private let themes: [RafeThemeID] = [.meadowLinen, .pearlPeony, .velvetVerdigris, .ivoryOnyx]

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    intro
                    colorModeSection
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Your palettes")
                            .font(.rafeCardTitle)
                            .foregroundStyle(Theme.textPrimary)
                        Text("A small change of color can make this space feel like yours.")
                            .font(.rafeFootnote)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(themes) { theme in
                            themeCard(theme)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Appearance")
                        .font(.rafeHeadline)
                        .foregroundStyle(Theme.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.rafeHeadline)
                        .foregroundStyle(Theme.accent)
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
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "paintpalette.fill")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.accent.opacity(0.12)))
                .accessibilityHidden(true)
            Text("A space that feels like you.")
                .font(.rafeDisplay)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Choose a palette and a light that feels comfortable.")
                .font(.rafeSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var colorModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Color mode")
                .font(.rafeHeadline)
                .foregroundStyle(Theme.textPrimary)
            Picker("Color mode", selection: $appearanceRaw) {
                ForEach(AppearanceOption.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Color mode")
        }
    }

    private func themeCard(_ theme: RafeThemeID) -> some View {
        let palette = theme.palette
        let unlocked = theme.isUnlocked(gardenerTier: themeStore.gardenerTierUnlocked)
        let selected = themeStore.selectedThemeID == theme
        return Button {
            withAnimation(.easeInOut(duration: 0.35)) {
                themeStore.select(theme)
            }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 8) {
                        Text(theme.title)
                            .font(.rafeHeadline)
                            .foregroundStyle(Theme.textPrimary)
                        if selected {
                            Text("CURRENT")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .tracking(0.7)
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Theme.accent.opacity(0.12)))
                        }
                    }
                    Text(theme.subtitle)
                        .font(.rafeFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let namedSwatches = palette.namedSwatches {
                            ForEach(namedSwatches) { swatch in
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(swatch.color.color(for: colorScheme))
                                        .frame(width: 12, height: 12)
                                        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 0.7))
                                    Text(swatch.name)
                                        .font(.themeSans(size: 9, weight: .medium))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        } else {
                            ForEach(Array(palette.swatches.enumerated()), id: \.offset) { _, token in
                                Circle()
                                    .fill(palette.color(for: token, scheme: colorScheme))
                                    .frame(width: 15, height: 15)
                                    .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 0.7))
                            }
                        }
                        Text(unlocked ? "Light & dark" : (theme == .ivoryOnyx ? "Gardener tier" : "Coming soon"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Theme.textSecondary.opacity(0.82))
                            .padding(.leading, 3)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : (unlocked ? "circle" : "lock.fill"))
                    .font(.system(size: selected ? 23 : 18, weight: .medium))
                    .foregroundStyle(selected ? Theme.accent : Theme.textSecondary.opacity(unlocked ? 0.42 : 0.72))
                    .accessibilityHidden(true)
            }
            .padding(15)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? Theme.accent.opacity(0.7) : Theme.hairline.opacity(0.75), lineWidth: selected ? 1.5 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.title)
        .accessibilityValue(selected ? "Selected" : (unlocked ? "Available" : "Locked"))
        .accessibilityHint(unlocked ? "Applies this color palette" : "Shows a short note about the Gardener tier palette")
    }
}
