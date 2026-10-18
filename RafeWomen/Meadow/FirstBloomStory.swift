import SwiftUI
import UIKit

/// Persistence for the first-visit story and its explicit replay action.
enum BloomStory {
    private static let key = "rafe.story.seen"

    static func shouldShow() -> Bool {
        !UserDefaults.standard.bool(forKey: key)
    }

    static func markSeen() {
        UserDefaults.standard.set(true, forKey: key)
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

struct FirstBloomStory: View {
    let day: MeadowDay
    var onSeeMeadow: () -> Void
    var onOpenBook: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0

    var body: some View {
        ZStack {
            Theme.background.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    Spacer()
                    Button {
                        withAnimation(reduceMotion ? nil : MeadowMotion.slow) { phase = 4 }
                    } label: {
                        Text("Skip")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .accessibilityLabel("Skip the story")
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)

                Spacer()
                scene
                    .frame(width: 260, height: 260)
                    .contentShape(Rectangle())
                Text(caption)
                    .font(.system(size: 19, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                    .id(phase)
                    .transition(.opacity)
                Text(phase < 4 ? "Tap anywhere to grow the story" : "")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary.opacity(0.65))

                Spacer()
                if phase >= 4 {
                    endCard
                        .padding(.horizontal, 28)
                        .padding(.bottom, 104)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard phase < 4 else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(reduceMotion ? nil : MeadowMotion.spring) { phase += 1 }
        }
        .onAppear {
            BloomStory.markSeen()
            if reduceMotion { phase = 4 }
        }
        .onChange(of: reduceMotion) { _, enabled in
            if enabled { phase = 4 }
        }
        .accessibilityAddTraits(.isModal)
    }

    private var caption: String {
        switch phase {
        case 0: return "Every day in Rafe starts as a seed. You plant it by telling Rafe what you ate."
        case 1: return "One meal, one petal. You logged \(day.petals) — count them."
        case 2: return "The colors are your plate: moss = strong · butter = energy · periwinkle = cozy."
        case 3: return "And it takes its place on your wreath. Week by week, your garden tells your story — only yours."
        default: return "That’s all of it."
        }
    }

    private var scene: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, style: StrokeStyle(lineWidth: 3, dash: [4, 7]))
                .frame(width: 236, height: 236)
                .opacity(phase >= 3 ? 1 : 0)

            ForEach(0..<6, id: \.self) { index in
                let angle = Double(index) / 6 * 2 * .pi - .pi / 2
                StoryMiniFlower(tint: index.isMultiple(of: 2) ? Theme.aquaMist : Theme.petal)
                    .frame(width: 26, height: 26)
                    .offset(x: cos(angle) * 118, y: sin(angle) * 118)
                    .opacity(phase >= 3 ? 1 : 0)
            }

            ZStack {
                if phase == 0 {
                    Circle()
                        .stroke(Theme.petal, lineWidth: 2)
                        .frame(width: 54, height: 54)
                    Text("seed")
                        .font(.system(size: 11, weight: .medium, design: .serif))
                        .foregroundStyle(Theme.textSecondary)
                        .offset(y: 39)
                } else {
                    ForEach(0..<max(day.petals, 1), id: \.self) { index in
                        Ellipse()
                            .fill(phase >= 2 ? day.color : Theme.track)
                            .frame(width: 34, height: 58)
                            .offset(y: -24)
                            .rotationEffect(.degrees(phase >= 1 ? Double(index) * 360 / Double(max(day.petals, 1)) : 0))
                            .scaleEffect(phase >= 1 ? 1 : 0.12, anchor: .bottom)
                            .opacity(phase >= 1 ? 0.92 : 0)
                            .animation(reduceMotion ? nil : MeadowMotion.grow.delay(Double(index) * MeadowMotion.bloomPetalStagger), value: phase)
                    }
                    Circle()
                        .fill(Theme.surface)
                        .overlay(Circle().strokeBorder(day.color, lineWidth: 2))
                        .frame(width: 24, height: 24)
                    if day.water {
                        Circle()
                            .fill(Theme.aquaMist)
                            .frame(width: 9, height: 9)
                            .offset(x: 29, y: -22)
                    }
                    if phase >= 2 {
                        Text("\(day.kcal.formatted()) kcal")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .offset(y: 58)
                            .transition(.opacity)
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : MeadowMotion.spring, value: phase)
    }

    private var endCard: some View {
        VStack(spacing: 10) {
            Button {
                BloomStory.markSeen()
                onSeeMeadow()
            } label: {
                Text("See my meadow")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(Theme.primaryFill))
            }
            Button {
                BloomStory.markSeen()
                onOpenBook()
            } label: {
                Text("Open the picture book")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
    }
}

private struct StoryMiniFlower: View {
    let tint: Color

    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                Ellipse()
                    .fill(tint.opacity(0.9))
                    .frame(width: 8, height: 13)
                    .offset(y: -5)
                    .rotationEffect(.degrees(Double(index) * 72))
            }
            Circle().fill(Theme.surface).frame(width: 5, height: 5)
        }
    }
}
