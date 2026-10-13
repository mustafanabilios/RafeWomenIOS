//
//  MealAnalyzingView.swift
//  RafeWomen
//
//  The animated "working on it" experience shown while a meal is being
//  analyzed: a gently pulsing spark with orbiting dots and rotating
//  status messages, so waiting never feels dead. Used by describe,
//  camera and scan flows.
//

import SwiftUI

struct MealAnalyzingView: View {

    var headline: String = "Reading your meal…"
    /// White-on-dark styling for the camera capture overlay.
    var dark: Bool = false
    /// Shown under the rotating messages when the analyzer reports a
    /// real busy hour (recent overload signals), so a long wait feels
    /// explained rather than stuck. Never shown otherwise.
    var busyNotice: String? = nil

    @State private var pulse = false
    @State private var spin = false
    @State private var messageIndex = 0

    private let messages = [
        "Reading your plate…",
        "Weighing each part…",
        "Balancing the macros…",
        "Almost there…"
    ]

    private let messageTimer = Timer.publish(every: 1.9, on: .main, in: .common).autoconnect()

    private var foreground: Color { dark ? Theme.onScrim : RafeColor.textPrimary }
    private var softForeground: Color { dark ? Theme.onScrim.opacity(0.75) : RafeColor.textSecondary }
    private var dotColor: Color { dark ? Theme.onScrim.opacity(0.9) : RafeColor.coral }

    var body: some View {
        VStack(spacing: RafeSpacing.l) {
            ZStack {
                // Soft breathing halo behind the spark.
                Circle()
                    .fill(dark ? Color.white.opacity(0.08) : RafeColor.coralSoft)
                    .frame(width: 128, height: 128)
                    .scaleEffect(pulse ? 1.18 : 0.92)
                    .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: pulse)

                Circle()
                    .fill(dark ? Color.white.opacity(0.05) : RafeColor.plumSoft)
                    .frame(width: 96, height: 96)
                    .scaleEffect(pulse ? 0.9 : 1.12)
                    .animation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: pulse)

                // Three dots orbiting the spark.
                ZStack {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7, height: 7)
                            .offset(y: -52)
                            .rotationEffect(.degrees(Double(index) * 120 + (spin ? 360 : 0)))
                            .animation(.linear(duration: 2.6).repeatForever(autoreverses: false), value: spin)
                    }

                    Image(systemName: "sparkles")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(dark ? Color.white : RafeColor.coral)
                        .scaleEffect(pulse ? 1.08 : 0.98)
                        .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: pulse)
                }
            }
            .frame(width: 150, height: 150)

            VStack(spacing: RafeSpacing.xs) {
                Text(headline)
                    .font(.rafeCardTitle)
                    .foregroundStyle(foreground)

                Text(messages[messageIndex])
                    .font(.rafeSubheadline)
                    .foregroundStyle(softForeground)
                    .id(messageIndex)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if let busyNotice {
                HStack(spacing: 6) {
                    Image(systemName: "hourglass")
                        .font(.footnote.weight(.semibold))
                    Text(busyNotice)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(Theme.onPetal)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.petal))
                .accessibilityElement(children: .combine)
            }

            Text("You'll review everything before it's saved.")
                .font(.rafeFootnote)
                .foregroundStyle(softForeground.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(RafeSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius + 6)
                .fill(dark ? Color.clear : RafeColor.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            Group {
                if !dark {
                    RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius + 6)
                        .stroke(RafeColor.border, lineWidth: 1)
                }
            }
        )
        .onAppear {
            pulse = true
            spin = true
        }
        .onReceive(messageTimer) { _ in
            withAnimation(.easeInOut(duration: 0.4)) {
                messageIndex = (messageIndex + 1) % messages.count
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(headline) \(messages[messageIndex])"))
    }
}

#Preview {
    VStack(spacing: 24) {
        MealAnalyzingView(headline: "Reading your description…")
        MealAnalyzingView(headline: "Estimating your meal…", dark: true)
            .background(Theme.scrim)
    }
    .padding()
    .background(RafeColor.background)
}
