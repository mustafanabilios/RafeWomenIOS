import SwiftUI

struct SeedStartView: View {
    var onStart: () -> Void
    var onSeePlans: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RafeLogoStatic(variant: .full, size: 84)
                .frame(maxWidth: .infinity)
                .padding(.top, 26)
            Text("Plant your first 14 days")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .frame(maxWidth: .infinity)
            Text("with Rafe, free.")
                .font(.system(size: 28, weight: .bold, design: .serif).italic())
                .foregroundStyle(Color.rafeClay)
                .frame(maxWidth: .infinity)
            Text("Log meals in words · grow your meadow · tie weekly bouquets.\nThe premium rituals wait behind the gate until you’re ready.")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
                .padding(.horizontal, 30)
            VStack(spacing: 9) {
                row("sparkles", "AI meal logging", "describe your plate — Rafe estimates it")
                row("leaf", "Your meadow", "every logged day grows a flower on your cycle ring")
                row("gift", "Weekly bouquets", "seven stems, tied every Sunday")
            }
            .padding(.top, 18)
            .padding(.horizontal, 24)
            Spacer(minLength: 16)
            Button(action: onStart) {
                Text("Start my 14-day seed")
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            Button(action: onSeePlans) {
                Text("See plans")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
                    .padding(.vertical, 10)
            }
            Text("No card. No countdown. Your garden stays yours.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub.opacity(0.7))
                .padding(.top, 6)
                .padding(.bottom, 22)
        }
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.rafeAccentSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.rafeSurf))
    }
}
