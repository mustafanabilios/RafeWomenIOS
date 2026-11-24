//
//  FirstPlateCard.swift
//  RafeWomen
//
//  "Your first plate": the one clear thing to do on an empty Home. Three
//  big doors into Rafe's three ways of logging (Type, Snap, Say). Home
//  shows it on Today until her first meal is logged, then it's gone for
//  good.
//
//  Motion: one entrance on first appear, a one-shot monoline draw-on
//  for the three icons (Type, then Snap, then Say, all done under a
//  second), and a single bounce on tap. No timers, no repeating
//  animation, no implicit animation on a big container. Reduce Motion
//  skips the draw-on and the bounce; the icons are static and visible
//  from the first frame.
//
//  Important: do not drive Draw On with symbolEffect(isActive:). In
//  iOS 26 that flag behaves like Apple's WWDC "isHidden" sample — the
//  active state is undrawn — and symbols without draw annotations can
//  stay invisible. Entrance is a view transition; rest is a plain
//  visible symbol.
//

import SwiftUI

struct FirstPlateCard: View {
    var onType: () -> Void
    var onSnap: () -> Void
    var onSay: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.rafeBrand)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.rafeAccentSoft))
                    .accessibilityHidden(true)
                Text("YOUR FIRST PLATE")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(Color.rafeSub.opacity(0.85))
            }

            Text("What did you eat today?")
                .font(.themeSerif(size: 24, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
                .accessibilityAddTraits(.isHeader)

            Text("Tell Rafe however feels easiest. Your first estimate takes a few seconds.")
                .font(.themeSerif(size: 14, weight: .medium).italic())
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            HStack(spacing: 10) {
                door("Type", "in words", symbol: "character.cursor.ibeam",
                     label: "Type your meal", drawDelay: 0.10, action: onType)
                door("Snap", "a photo", symbol: "camera",
                     label: "Snap a photo of your meal", drawDelay: 0.28, action: onSnap)
                door("Say", "your voice", symbol: "waveform",
                     label: "Say your meal out loud", drawDelay: 0.46, action: onSay)
            }
            .padding(.top, 16)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.rafeOat)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.rafeBrand.opacity(0.14), lineWidth: 1)
        )
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .onAppear(perform: reveal)
        .accessibilityElement(children: .contain)
    }

    private func reveal() {
        guard !appeared else { return }
        if reduceMotion {
            appeared = true
        } else {
            withAnimation(.rafeSpring.delay(0.12)) { appeared = true }
        }
    }

    private func door(_ title: String, _ subtitle: String, symbol: String,
                      label: String, drawDelay: Double,
                      action: @escaping () -> Void) -> some View {
        FirstPlateDoor(title: title, subtitle: subtitle, symbol: symbol,
                       label: label, drawDelay: drawDelay,
                       reduceMotion: reduceMotion, action: action)
    }
}

/// One Type / Snap / Say door. Owns the tap-bounce token so a press
/// only bounces this icon.
private struct FirstPlateDoor: View {
    let title: String
    let subtitle: String
    let symbol: String
    let label: String
    let drawDelay: Double
    let reduceMotion: Bool
    let action: () -> Void

    @State private var bounceToken = 0

    var body: some View {
        Button {
            if !reduceMotion { bounceToken += 1 }
            RafeFeedback.haptic(.light(0.8))
            action()
        } label: {
            VStack(spacing: 8) {
                FirstPlateIcon(symbol: symbol, drawDelay: drawDelay,
                               bounceToken: bounceToken, reduceMotion: reduceMotion)
                Text(title)
                    .font(.themeSerif(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 124)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.rafeSurf)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(FirstPlateDoorStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(Text(label))
    }
}

/// Monoline outline icon in Rafe's brand color.
///
/// Final behavior (this is the contract, even if the surrounding file
/// was written differently):
/// - At rest the glyph is always a plain, fully visible SF Symbol
///   (`Color.rafeBrand`, light monoline, opacity 1). Draw On is never
///   left attached as an indefinite `isActive` effect.
/// - Reduce Motion: the glyph is visible on the first frame. No
///   draw-on, no bounce.
/// - Motion: after `drawDelay` the icon is inserted with a one-shot
///   Draw On *transition* (plus opacity, so symbols without draw
///   annotations still fade in). Then, with animations disabled, it
///   is swapped for the plain resting symbol so a failed draw cannot
///   leave a blank circle.
/// - A change in `bounceToken` plays one bounce on this icon only.
/// - No Timer, TimelineView, repeatForever, or root `.animation`.
///   The stagger is a one-shot `.task` that cancels if the view
///   goes away.
private struct FirstPlateIcon: View {
    let symbol: String
    let drawDelay: Double
    let bounceToken: Int
    let reduceMotion: Bool

    @State private var revealed = false
    @State private var settled = false

    var body: some View {
        ZStack {
            Circle().fill(Color.rafeAccentSoft)
            if reduceMotion || settled {
                monolineImage
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : bounceToken)
            } else if revealed {
                monolineImage
                    .transition(drawOnEntrance)
            }
        }
        .frame(width: 50, height: 50)
        .accessibilityHidden(true)
        .task { await revealIcon() }
    }

    private var monolineImage: some View {
        Image(systemName: symbol)
            .font(.system(size: 24, weight: .light))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(Color.rafeBrand)
    }

    private var drawOnEntrance: some Transition {
        SymbolEffectTransition.symbolEffect(.drawOn.byLayer,
                                            options: .nonRepeating.speed(2.0))
            .combined(with: .opacity)
    }

    @MainActor
    private func revealIcon() async {
        if reduceMotion {
            settled = true
            return
        }
        if drawDelay > 0 {
            try? await Task.sleep(for: .seconds(drawDelay))
        }
        withAnimation(.easeOut(duration: 0.40)) {
            revealed = true
        }
        // Let the entrance finish, then pin a plain visible symbol
        // so Draw On cannot remain in the undrawn state.
        try? await Task.sleep(for: .seconds(0.45))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            settled = true
        }
    }
}

/// A small press response on each door only.
private struct FirstPlateDoorStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(reduceMotion ? nil : .rafeSnap, value: configuration.isPressed)
    }
}

#Preview("First plate") {
    FirstPlateCard(onType: {}, onSnap: {}, onSay: {})
        .padding(20)
        .background(Color.rafeLinen)
}
