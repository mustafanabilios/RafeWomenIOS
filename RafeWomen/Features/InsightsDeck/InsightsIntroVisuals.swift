//
//  InsightsIntroVisuals.swift
//  RafeWomen
//
//  The optional muted video wall and its low-cost, static poster fallback.
//  The fallback applies camera movement and perspective once to the whole grid.
//

import AVFoundation
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class InsightsWallPlayback {
    private(set) var player: AVPlayer?
    private(set) var isUsingVideo = false
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?

    func start() {
        stop()
        guard let url = Bundle.main.url(forResource: "insights_wall", withExtension: "mp4") else {
            #if DEBUG
            InsightsIntroDiagnostics.wallPath("video asset missing")
            #endif
            return
        }

        #if DEBUG
        InsightsIntroDiagnostics.wallPath("video asset available; fallback remains visible while loading")
        #endif
        let item = AVPlayerItem(url: url)
        let nextPlayer = AVPlayer(playerItem: item)
        nextPlayer.isMuted = true
        nextPlayer.actionAtItemEnd = .none
        player = nextPlayer
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self, weak nextPlayer] item, _ in
            let status = item.status
            Task { @MainActor in
                guard let self, let nextPlayer, self.player === nextPlayer else { return }
                switch status {
                case .readyToPlay:
                    self.isUsingVideo = true
                    #if DEBUG
                    InsightsIntroDiagnostics.wallPath("video playback")
                    #endif
                    nextPlayer.play()
                case .failed:
                    #if DEBUG
                    InsightsIntroDiagnostics.wallPath("video failed; using poster or grid")
                    #endif
                    self.stop()
                case .unknown:
                    break
                @unknown default:
                    #if DEBUG
                    InsightsIntroDiagnostics.wallPath("video status unknown; using poster or grid")
                    #endif
                    self.stop()
                }
            }
        }
    }

    func pause() {
        player?.pause()
    }

    func stop() {
        statusObservation?.invalidate()
        statusObservation = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        isUsingVideo = false
    }
}

enum InsightsWallFallbackPolicy {
    static func shouldUseFallback(hasVideoAsset: Bool, playbackFailed: Bool) -> Bool {
        !hasVideoAsset || playbackFailed
    }
}

struct InsightsPlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> InsightsPlayerLayerHost {
        InsightsPlayerLayerHost(player: player)
    }

    func updateUIView(_ view: InsightsPlayerLayerHost, context: Context) {
        view.setPlayer(player)
    }
}

@MainActor
final class InsightsPlayerLayerHost: UIView {
    private let playerLayer = AVPlayerLayer()

    init(player: AVPlayer) {
        super.init(frame: .zero)
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.player = player
        layer.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    func setPlayer(_ player: AVPlayer) {
        playerLayer.player = player
    }
}

struct InsightsWallFallback: View {
    let isAnimating: Bool
    let cameraStep: Int

    @State private var drifts = false
    @State private var posterImage: UIImage?
    @State private var cameraOffset = CGSize.zero
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 9)

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                if let posterImage {
                    Image(uiImage: posterImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .clipped()
                } else {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(0..<81, id: \.self) { index in
                            poster(at: index)
                                .aspectRatio(0.68, contentMode: .fit)
                        }
                    }
                    .frame(width: size.width * 2.25)
                    .drawingGroup()
                }
            }
            .frame(width: size.width, height: size.height)
            .rotation3DEffect(.degrees(13), axis: (x: 1, y: 0, z: 0), perspective: 0.35)
            .scaleEffect(drifts ? 1.08 : 1.03)
            .offset(
                x: cameraOffset.width + (drifts ? -13 : 13),
                y: cameraOffset.height + (drifts ? 9 : -9)
            )
            .position(x: size.width / 2, y: size.height / 2)
            .onAppear {
                loadPoster()
                cameraOffset = offset(for: cameraStep, size: size)
                updateDrift(isAnimating)
            }
            .onChange(of: isAnimating) { _, newValue in updateDrift(newValue) }
            .onChange(of: cameraStep) { _, newValue in
                withAnimation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 1.2)) {
                    cameraOffset = offset(for: newValue, size: size)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func offset(for step: Int, size: CGSize) -> CGSize {
        switch step {
        case 1: CGSize(width: size.width * 0.16, height: -size.height * 0.04)
        case 2: CGSize(width: -size.width * 0.15, height: size.height * 0.08)
        case 3: CGSize(width: size.width * 0.12, height: -size.height * 0.12)
        case 4: CGSize(width: -size.width * 0.10, height: 0)
        case 5: CGSize(width: size.width * 0.18, height: -size.height * 0.08)
        default: .zero
        }
    }

    private func loadPoster() {
        guard posterImage == nil else { return }
        guard let url = Bundle.main.url(forResource: "insights_wall_poster", withExtension: "jpg"),
              let image = UIImage(contentsOfFile: url.path) else {
            #if DEBUG
            InsightsIntroDiagnostics.wallPath("grid fallback; poster unavailable")
            #endif
            return
        }
        posterImage = image
        #if DEBUG
        InsightsIntroDiagnostics.wallPath("poster fallback")
        #endif
    }

    private func poster(at index: Int) -> some View {
        let card = cardForPoster(index)
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(
                colors: InsightsDeckPalette.gradient(for: card),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(InsightsDeckPalette.ink(for: card).opacity(0.24))
                    .frame(width: 18, height: 18)
                    .padding(7)
            }
            .overlay {
                Image(systemName: symbol(for: card))
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(InsightsDeckPalette.ink(for: card).opacity(0.7))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(InsightsDeckPalette.cream.opacity(0.18), lineWidth: 0.7)
            }
    }

    private func cardForPoster(_ index: Int) -> InsightsCardID {
        switch index % 5 {
        case 0: .summary
        case 1: .garden
        case 2: .macros
        case 3: .weight
        default: .rhythm
        }
    }

    private func symbol(for card: InsightsCardID) -> String {
        switch card {
        case .summary: "sun.max"
        case .garden: "sparkle"
        case .macros: "circle.grid.2x2"
        case .weight: "point.topleft.down.to.point.bottomright.curvepath"
        case .rhythm: "moon.stars"
        }
    }

    private func updateDrift(_ enabled: Bool) {
        guard drifts != enabled else { return }
        withAnimation(enabled
            ? .easeInOut(duration: 12).repeatForever(autoreverses: true)
            : .linear(duration: 0.01)) {
                drifts = enabled
            }
    }
}

struct InsightsIntroOverlay: View {
    @Bindable var director: InsightsIntroDirector
    let playback: InsightsWallPlayback
    let reduceMotion: Bool
    let isAppActive: Bool
    let isPro: Bool
    let safeAreaTopInset: CGFloat

    private let title = "Insights"

    private func bundledFontName(familyContaining fragment: String, fallback: String) -> String {
        guard let family = UIFont.familyNames.first(where: {
            $0.localizedCaseInsensitiveContains(fragment)
        }) else { return fallback }
        let names = UIFont.fontNames(forFamilyName: family)
        return names.first(where: { $0.localizedCaseInsensitiveContains("Regular") })
            ?? names.first
            ?? fallback
    }

    private var frauncesFontName: String {
        bundledFontName(familyContaining: "Fraunces", fallback: "Fraunces-Regular")
    }

    private var dmSansFontName: String {
        bundledFontName(familyContaining: "DM Sans", fallback: "DMSans-Regular")
    }

    @State private var openingVeilVisible = true
    @State private var measuredTitleWidth: CGFloat = 0
    @State private var titleTravelStarted = false
    @State private var titleHandoffFaded = false
    @State private var blurOverlayOpacity: Double = 0
    @State private var wallBlurRadius: CGFloat = 0
    @State private var wallOpacity: Double = 1
    @State private var wallScale: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                if director.mode == .full {
                    wall(isAnimating: isAppActive && director.phase != .handoff, cameraStep: cameraStep)
                        .frame(width: size.width, height: size.height)
                        .blur(radius: wallBlurRadius)
                        .scaleEffect(wallScale)
                        .opacity(wallOpacity)
                        .accessibilityHidden(true)

                    Rectangle()
                        .fill(InsightsDeckPalette.introTint)
                        .opacity(blurOverlayOpacity)
                        .allowsHitTesting(false)

                    RadialGradient(
                        colors: [.clear, InsightsDeckPalette.introVignetteEdge],
                        center: .center,
                        startRadius: size.width * 0.18,
                        endRadius: size.height * 0.65
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    InsightsDeckPalette.nightPine
                        .opacity(openingVeilVisible ? 1 : 0)
                        .allowsHitTesting(false)
                } else {
                    InsightsDeckPalette.nightPine.opacity(0.28)
                }

                Button(action: director.skip) {
                    Color.clear
                }
                .frame(width: size.width, height: size.height)
                .buttonStyle(.rafePress)
                .accessibilityLabel("Skip intro")
                .accessibilityHint("Skips to your Insights cards")

                titleView(size: size, safeAreaTopInset: safeAreaTopInset)
                supportingCopy(size: size)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: director.isShowing) {
                guard director.isShowing, director.mode == .full else { return }
                openingVeilVisible = true
                wallBlurRadius = 0
                blurOverlayOpacity = 0
                wallOpacity = 1
                wallScale = 1
                titleTravelStarted = false
                titleHandoffFaded = false
                withAnimation(.easeOut(duration: 1)) {
                    openingVeilVisible = false
                }
            }
            .task(id: director.isTitleTravelling) {
                guard director.isTitleTravelling, director.mode == .full else {
                    titleTravelStarted = false
                    titleHandoffFaded = false
                    return
                }
                withAnimation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.9)) {
                    titleTravelStarted = true
                }
                do {
                    try await Task.sleep(for: InsightsIntroLetterPolicy.handoffFadeDelay)
                    try Task.checkCancellation()
                    withAnimation(.easeOut(duration: 0.25)) {
                        titleHandoffFaded = true
                    }
                } catch {
                    return
                }
            }
            .onChange(of: director.phase) { _, phase in
                switch phase {
                case .blur:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        wallBlurRadius = 11
                        blurOverlayOpacity = 1
                    }
                case .handoff:
                    withAnimation(.easeOut(duration: 0.9)) {
                        wallOpacity = 0
                        wallBlurRadius = 16
                    }
                    withAnimation(.timingCurve(0.5, 0, 0.2, 1, duration: 1.3)) {
                        wallScale = 1.12
                    }
                default:
                    break
                }
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private func wall(isAnimating: Bool, cameraStep: Int) -> some View {
        if playback.isUsingVideo, let player = playback.player {
            InsightsPlayerLayer(player: player)
                .accessibilityHidden(true)
        } else {
            InsightsWallFallback(isAnimating: isAnimating && !reduceMotion, cameraStep: cameraStep)
        }
    }

    private func titleView(size: CGSize, safeAreaTopInset: CGFloat) -> some View {
        let scale = max(size.width, 1) / 390
        let isShort = director.mode == .short
        let titleIsVisible = isShort ? director.shortTitleVisible : director.titleOn
        let handoff = InsightsDeckHeaderGeometry.introHandoffOrigin(
            canvas: size,
            safeAreaTopInset: safeAreaTopInset
        )
        let isTravellingToHeader = titleTravelStarted && !isShort
        let titleX = isTravellingToHeader
            ? handoff.x
            : max((size.width - measuredTitleWidth) / 2, 0)
        let titleY = isTravellingToHeader
            ? handoff.y
            : size.height * 372 / 844

        return HStack(spacing: -1.64 * scale) {
            ForEach(Array(title.enumerated()), id: \.offset) { index, character in
                let characterIsVisible = isShort
                    ? director.shortTitleVisible
                    : index < director.titleCharacterCount
                Text(String(character))
                    .font(.custom(frauncesFontName, size: 82 * scale, relativeTo: .largeTitle).weight(.semibold))
                    .foregroundStyle(InsightsDeckPalette.cream)
                    .opacity(characterIsVisible ? 1 : 0)
                    .offset(y: characterIsVisible ? 0 : 46 * scale)
                    .blur(radius: characterIsVisible ? 0 : 14 * scale)
                    .animation(
                        reduceMotion ? .easeInOut(duration: 0.22) : .easeOut(duration: 0.55),
                        value: characterIsVisible
                    )
            }
        }
        // Letters of one Latin word: always in reading order.
        .environment(\.layoutDirection, .leftToRight)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measuredTitleWidth = $0 }
        .scaleEffect(isTravellingToHeader ? 32 / 82 : 1, anchor: .topLeading)
        .offset(x: titleX, y: titleY)
        .opacity(titleIsVisible && !titleHandoffFaded ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Insights")
        .accessibilityAddTraits(.isHeader)
        .allowsHitTesting(false)
    }

    private func supportingCopy(size: CGSize) -> some View {
        let scale = max(size.width, 1) / 390
        let kickerIsVisible = director.mode == .short
            ? director.shortTitleVisible
            : director.titleOn && !director.isTitleTravelling
        let subtitleVisible = director.mode == .short
            ? director.shortTitleVisible
            : director.subOn && !director.isTitleTravelling
        let kicker = isPro ? "RAFE · PRO" : "RAFE"

        return ZStack {
            Text(kicker)
                .font(.custom(dmSansFontName, size: 13 * scale, relativeTo: .caption).weight(.bold))
                .tracking(2.86 * scale)
                .foregroundStyle(InsightsDeckPalette.summaryButter)
                .frame(width: size.width, height: 28 * scale)
                .position(x: size.width / 2, y: size.height * 334 / 844 + 14 * scale)
                .opacity(kickerIsVisible ? 1 : 0)
                .offset(y: kickerIsVisible ? 0 : 12 * scale)
                .animation(.easeOut(duration: 0.7), value: kickerIsVisible)

            Text("Five stories, drawn from your own days.")
                .font(.custom(frauncesFontName, size: 22 * scale, relativeTo: .title3).italic())
                .foregroundStyle(InsightsDeckPalette.cream)
                .multilineTextAlignment(.center)
                .frame(width: max(size.width - 40 * scale, 1), height: 68 * scale)
                .position(x: size.width / 2, y: size.height * 468 / 844 + 34 * scale)
                .opacity(subtitleVisible ? 1 : 0)
                .offset(y: subtitleVisible ? 0 : 14 * scale)
                .animation(.easeOut(duration: 0.8), value: subtitleVisible)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(!kickerIsVisible && !subtitleVisible)
        .allowsHitTesting(false)
    }

    private var cameraStep: Int {
        switch director.phase {
        case .veil: 0
        case .glide1: 1
        case .glide2: 2
        case .glide3: 3
        case .pullback, .blur, .title, .subtitle: 4
        case .handoff, .done: 5
        }
    }
}
