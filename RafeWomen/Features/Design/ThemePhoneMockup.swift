import SwiftUI

/// A small, static picture of Rafe's Home painted with one palette, used by
/// the Appearance carousel. It reads no stores, observes nothing and runs no
/// timers: every color comes straight from `ThemeStore.palette(_:dark:)` for
/// the theme it is given, and the numbers are fixed sample values, never the
/// user's own data. VoiceOver skips it; the carousel card describes it.
struct ThemePhoneMockup: View {
    let theme: RafeThemeID
    let dark: Bool
    /// Off under Reduce Motion: the screen content then never drifts.
    var parallax: Bool = true

    static let size = CGSize(width: 168, height: 340)
    private static let radius: CGFloat = 30

    var body: some View {
        let p = ThemeStore.palette(theme, dark: dark)
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        let drift = parallax
        ZStack {
            p.color(for: .background)
            screen(p)
                // Window-like parallax: the screen slides a little against
                // the scroll while the frame stays put.
                .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                    view.offset(x: drift ? -phase.value * 14 : 0)
                }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(bezel(p), lineWidth: 5)
        }
        .overlay(alignment: .top) {
            Capsule()
                .fill(bezel(p))
                .frame(width: 46, height: 13)
                .padding(.top, 11)
        }
        .shadow(color: p.color(for: .shadow), radius: 14, y: 8)
        // A picture, not text the reader resizes: the carousel card carries
        // the name and status at full Dynamic Type below it.
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }

    private func bezel(_ p: ResolvedThemePalette) -> Color {
        dark ? p.color(for: .hairline) : p.color(for: .textPrimary).opacity(0.9)
    }

    private func screen(_ p: ResolvedThemePalette) -> some View {
        let fonts = p.palette.fonts
        let cardRadius = theme.shapes.cardRadius * 0.55
        return VStack(alignment: .leading, spacing: 8) {
            Color.clear.frame(height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text("Today")
                    .font(.custom(fonts.serifFontName, fixedSize: 19))
                    .foregroundStyle(p.color(for: .textPrimary))
                Text("A gentle day of meals")
                    .font(.custom(fonts.sansFontName, fixedSize: 7.5))
                    .foregroundStyle(p.color(for: .textSecondary))
            }
            summaryCard(p, fonts: fonts, radius: cardRadius)
            mealRow(p, fonts: fonts, radius: cardRadius, title: "Breakfast", detail: "Oats & berries", kcal: "320")
            mealRow(p, fonts: fonts, radius: cardRadius, title: "Lunch", detail: "Lentil soup", kcal: "410")
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(p.color(for: .onPrimary))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(p.color(for: .primaryFill)))
                Spacer()
            }
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 13)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }

    private func summaryCard(_ p: ResolvedThemePalette, fonts: ThemeFonts, radius: CGFloat) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(p.color(for: .track), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: 0.68)
                    .stroke(
                        AngularGradient(
                            colors: [p.color(for: .accent), p.color(for: .aquaMist)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("1,240")
                        .font(.custom(fonts.serifFontName, fixedSize: 15))
                        .foregroundStyle(p.color(for: .textPrimary))
                    Text("kcal left")
                        .font(.custom(fonts.sansFontName, fixedSize: 6.5))
                        .foregroundStyle(p.color(for: .textSecondary))
                }
            }
            .frame(width: 72, height: 72)
            HStack(spacing: 4) {
                chip("Protein", fill: p.color(for: .protein), ink: p.color(for: .onPrimary), fonts: fonts)
                chip("Carbs", fill: p.color(for: .butter), ink: p.color(for: .onSupport), fonts: fonts)
                chip("Fat", fill: p.color(for: .periwinkle), ink: p.color(for: .onSupport), fonts: fonts)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(p.color(for: .surface)))
    }

    private func chip(_ title: String, fill: Color, ink: Color, fonts: ThemeFonts) -> some View {
        Text(title)
            .font(.custom(fonts.sansFontName, fixedSize: 6.5).weight(.semibold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(fill))
    }

    private func mealRow(
        _ p: ResolvedThemePalette,
        fonts: ThemeFonts,
        radius: CGFloat,
        title: String,
        detail: String,
        kcal: String
    ) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(p.color(for: .petal))
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.custom(fonts.sansFontName, fixedSize: 7.5).weight(.semibold))
                    .foregroundStyle(p.color(for: .textPrimary))
                Text(detail)
                    .font(.custom(fonts.sansFontName, fixedSize: 6.5))
                    .foregroundStyle(p.color(for: .textSecondary))
            }
            Spacer(minLength: 0)
            Text(kcal)
                .font(.custom(fonts.sansFontName, fixedSize: 7.5).weight(.semibold))
                .foregroundStyle(p.color(for: .accent))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(p.color(for: .surfaceInset)))
    }
}
