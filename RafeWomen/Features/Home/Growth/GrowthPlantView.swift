//
//  GrowthPlantView.swift
//  RafeWomen
//
//  The first-meal plant as it appears on Home: a tap target with a gentle
//  idle sway, and the one drop that plays for the very first meal.
//

import SwiftUI

// MARK: - Band alignment

/// Lets the plant hang from the bottom (and the toast from the top) of the
/// meadow band without hard-coding the header's height.
enum GrowthBandBottomID: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.bottom] }
}

enum GrowthBandTopID: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
}

extension VerticalAlignment {
    static let growthBandBottom = VerticalAlignment(GrowthBandBottomID.self)
    static let growthBandTop = VerticalAlignment(GrowthBandTopID.self)
}

extension Alignment {
    /// Trailing edge of the card, soil line of the meadow band.
    static let growthPlant = Alignment(horizontal: .trailing, vertical: .growthBandBottom)
}

// MARK: - Plant

struct GrowthPlantView: View {
    let stage: GrowthPlantStage
    var reduceMotion = false
    var isDropping = false
    var accessibilityText = ""
    var onLanded: () -> Void = {}
    var onTap: () -> Void = {}

    @State private var sway: CGFloat = 0
    @Environment(\.rafeIsScrolling) private var isScrolling
    @State private var settleScale: CGFloat = 1
    @State private var dropOffset: CGFloat

    init(
        stage: GrowthPlantStage,
        reduceMotion: Bool = false,
        isDropping: Bool = false,
        accessibilityText: String = "",
        onLanded: @escaping () -> Void = {},
        onTap: @escaping () -> Void = {}
    ) {
        self.stage = stage
        self.reduceMotion = reduceMotion
        self.isDropping = isDropping
        self.accessibilityText = accessibilityText
        self.onLanded = onLanded
        self.onTap = onTap
        // Start already above the card so the first frame never flashes the
        // seed sitting on the hill before it falls.
        _dropOffset = State(initialValue: isDropping ? -GrowthPlantMetrics.height * 1.15 : 0)
    }

    var body: some View {
        Button(action: onTap) {
            GrowthPlantArtwork(stage: stage)
                .frame(width: GrowthPlantMetrics.width, height: GrowthPlantMetrics.height)
                .rotationEffect(.degrees(Double(sway)), anchor: .bottom)
                .scaleEffect(settleScale, anchor: .bottom)
                .offset(y: dropOffset)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
        .accessibilityLabel(Text(labelText))
        .accessibilityAddTraits(.isButton)
        .task(id: isDropping) { await playDropIfNeeded() }
        .onAppear { startSwayIfNeeded() }
        .onDisappear { sway = 0 }
        // Hold still while Home scrolls, so every frame goes to the scroll;
        // the breath resumes once it settles.
        .onChange(of: isScrolling) { _, scrolling in
            if scrolling {
                withAnimation(.easeOut(duration: 0.2)) { sway = 0 }
            } else {
                startSwayIfNeeded()
            }
        }
    }

    private var labelText: String {
        accessibilityText.isEmpty ? "Your plant. Open card." : accessibilityText
    }

    /// A very slow ±1° breath. Off entirely under Reduce Motion, and a seed
    /// on the hill has nothing to sway.
    @MainActor
    private func startSwayIfNeeded() {
        guard !reduceMotion, stage != .seed else { return }
        sway = 0
        withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
            sway = 1
        }
    }

    @MainActor
    private func playDropIfNeeded() async {
        guard isDropping, stage == .seed else { return }

        guard !reduceMotion else {
            dropOffset = 0
            RafeFeedback.haptic(.soft())
            onLanded()
            return
        }

        withAnimation(.spring(response: 0.72, dampingFraction: 0.62)) {
            dropOffset = 0
        }
        try? await Task.sleep(nanoseconds: 600_000_000)
        guard !Task.isCancelled else { return }

        RafeFeedback.haptic(.soft())
        withAnimation(.easeOut(duration: 0.16)) { settleScale = 1.06 }

        try? await Task.sleep(nanoseconds: 170_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(.rafeSnap) { settleScale = 1 }
        // Announced last: the store's toast is what retires the drop, and
        // that cancels this task.
        onLanded()
    }
}

// MARK: - Previews

#Preview("Plant, five stages") {
    ZStack(alignment: .bottomTrailing) {
        HomeMeadowBackdrop()
        GrowthPlantView(stage: .tree)
            .frame(width: GrowthPlantMetrics.width, height: GrowthPlantMetrics.height)
    }
    .frame(height: GrowthPlantMetrics.bandHeight)
    .padding(20)
    .background(Theme.surface)
}

#Preview("Plant, dark, seed") {
    ZStack(alignment: .bottomTrailing) {
        HomeMeadowBackdrop()
        GrowthPlantView(stage: .seed, accessibilityText: "Your seed, planted November 19. Open card.")
            .frame(width: GrowthPlantMetrics.width, height: GrowthPlantMetrics.height)
    }
    .frame(height: GrowthPlantMetrics.bandHeight)
    .padding(20)
    .background(Theme.surface)
    .environment(\.colorScheme, .dark)
}
