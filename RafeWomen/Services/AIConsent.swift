import SwiftUI

private let aiConsentDefaultsKey = "rafe.ai.consent.v1"

enum AIConsent {
    static var granted: Bool {
        get { UserDefaults.standard.bool(forKey: aiConsentDefaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: aiConsentDefaultsKey) }
    }
}

struct AIConsentSheet: View {
    var onAllow: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color.rafeTrack.opacity(0.55))
                .frame(width: 34, height: 4)
                .padding(.top, 9)

            VStack(spacing: 10) {
                Text("Before Rafe estimates your meal")
                    .font(.themeSerif(size: 24, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .multilineTextAlignment(.center)
                Text("To estimate nutrition, Rafe sends the meal description or photo you choose to Google's Gemini AI service. It is used only to return an estimate. Nothing else about you is sent.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                // The public privacy page must carry the same fact: live
                // voice is streamed to Gemini only to estimate the meal and
                // is not stored by Rafe. Update it when that page moves.
                Text("If you talk to log, your voice is streamed to the same service only to estimate the meal. Rafe never keeps the audio or a transcript.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                Link("Privacy Policy", destination: RafeLegal.privacyURL)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 24)

            Button {
                AIConsent.granted = true
                onAllow()
                dismiss()
            } label: {
                Text("Allow").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .padding(.horizontal, 24)

            Button("Not now") { dismiss() }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.rafeLinen.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color.rafeLinen)
    }
}
