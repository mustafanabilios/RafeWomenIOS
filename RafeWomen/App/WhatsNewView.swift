import SwiftUI

struct WhatsNewView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RafeLogoStatic(variant: .mono, size: 38)
                Spacer()
                Text("WHAT’S NEW")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.bottom, 24)

            VStack(alignment: .leading, spacing: 10) {
                Text(WhatsNewContent.title)
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(WhatsNewContent.subtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 22)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ForEach(WhatsNewContent.highlights) { highlight in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: highlight.symbol)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 42, height: 42)
                                .background(Theme.accent.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 5) {
                                Text(highlight.title)
                                    .font(.system(size: 15, weight: .bold, design: .serif))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(highlight.detail)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Theme.hairline, lineWidth: 1))
                    }
                }
                .padding(.bottom, 12)
            }

            Button(action: onContinue) {
                Text("Lovely, let’s go").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.onScrim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.rafePress)
            .padding(.top, 12)
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .background(Theme.background.ignoresSafeArea())
        .rafeCenteredContent()
        .interactiveDismissDisabled()
    }
}
