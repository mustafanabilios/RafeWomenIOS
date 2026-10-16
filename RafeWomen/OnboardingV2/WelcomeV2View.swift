import SwiftUI

struct WelcomeV2View: View {
    var onNext: () -> Void

    var body: some View {
        ZStack {
            Color.rafeLinen

            // Static, low-cost decoration avoids continuous blur and
            // particle animations on the first screen after launch.
            Circle()
                .fill(Color.rafeAccent.opacity(0.16))
                .frame(width: 260, height: 260)
                .offset(x: -150, y: -300)
            Circle()
                .fill(Color.rafeBrand.opacity(0.10))
                .frame(width: 280, height: 280)
                .offset(x: 150, y: 300)

            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                RafeLogo(size: 110)
                HStack(spacing: 1) {
                    ForEach(Array("Rafe".enumerated()), id: \.offset) { _, character in
                        Text(String(character))
                            .font(.system(size: 58, weight: .heavy, design: .serif))
                            .foregroundStyle(Color.rafeStroke)
                    }
                }
                Text("W O M E N")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(6)
                    .foregroundStyle(Color.rafeSub)
                Text("Your calm nutrition companion —\nthrough every season of you.")
                    .font(.system(size: 19, weight: .medium, design: .serif).italic())
                    .foregroundStyle(Color.rafeSub)
                    .padding(.top, 16)

                Button(action: onNext) {
                    Text("Get Started")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Capsule().fill(Color.rafeBrand))
                }
                .padding(.top, 30)

                Button {} label: {
                    Text("Sign in with Apple · optional")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(Color.rafeOat))
                }
                .padding(.top, 12)

                Text("Everything stays on your device unless you choose to sync.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 9)
                Spacer()
            }
        }
    }
}
