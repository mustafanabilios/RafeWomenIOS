import SwiftUI
struct OnboardingPlaceholderView: View {
    let step: OnboardingStep
    let phase: Int
    var onNext: () -> Void
    var onBack: () -> Void
    var laterTitle: String? = nil
    var onLater: () -> Void = {}
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Text(step.title)
                .font(.system(size: 30, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
            Text("This screen arrives in Phase \(phase).")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeSub)
            Spacer()
            Button(action: onNext) {
                Text("Continue").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            if let laterTitle {
                Button(laterTitle, action: onLater)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
                    .padding(.top, 10)
            }
        }
        .padding(.bottom, 30)
    }
}