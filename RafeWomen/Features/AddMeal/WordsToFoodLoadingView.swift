import SwiftUI

struct WordsToFoodLoadingView: View {
    let text: String
    let isFinished: Bool
    let onHandOffComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var phase: Phase = .lifting
    @State private var tokenFrames: [Int: CGRect] = [:]
    @State private var tokenLayoutReady = false
    @State private var glowOpacity = 0.0
    @State private var glowScale = 0.7
    @State private var bowlVisible = false
    @State private var bowlProgress: CGFloat = 0
    @State private var bowlScale: CGFloat = 0.85
    @State private var bowlOpacity = 0.0
    @State private var breathScale: CGFloat = 1
    @State private var steamActive = false
    @State private var captionOpacity = 0.0
    @State private var didPlayStrokeHaptic = false

    private let canvasName = "WordsToFoodCanvas"
    private let maximumAnimatedTokens = 28

    private enum Phase {
        case lifting
        case gathering
        case bowl
        case waiting
        case handingOff
    }

    private var segments: [String] { Self.segments(in: text) }
    private var animatedCount: Int { min(segments.count, maximumAnimatedTokens) }
    private var textDirection: LayoutDirection { Self.direction(for: text, fallback: layoutDirection) }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if !reduceMotion && (phase == .lifting || phase == .gathering) {
                    tokenLayer(in: geometry.size)
                        .transition(.opacity)
                        .zIndex(1)
                }

                if glowOpacity > 0 {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 10, height: 10)
                        .blur(radius: 7)
                        .scaleEffect(glowScale)
                        .opacity(glowOpacity)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                        .allowsHitTesting(false)
                }

                if bowlVisible {
                    bowlContent
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2 - 5)
                        .zIndex(2)
                }

                if captionOpacity > 0 {
                    // In the language she typed in. Rafe's interface is
                    // English-only, so this is not a bundle translation:
                    // an Arabic one would turn the whole app right-to-left.
                    Text(verbatim: textDirection == .rightToLeft ? "عم نجهّز وجبتك…" : "Preparing your meal…")
                        .font(.rafeFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .opacity(captionOpacity)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2 + 43)
                        .zIndex(3)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .coordinateSpace(name: canvasName)
            .environment(\.layoutDirection, textDirection)
            .onPreferenceChange(TokenFramePreferenceKey.self, perform: captureTokenFrames)
            .task(id: isFinished) {
                await runAnimation()
            }
            .task(id: phase == .waiting) {
                await breatheWhileWaiting()
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var bowlContent: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    SteamWisp(index: index, isActive: steamActive, reduceMotion: reduceMotion)
                        .frame(width: 8, height: 23)
                }
            }
            .frame(height: 24)

            MonolineBowlShape()
                .trim(from: 0, to: bowlProgress)
                .stroke(
                    Theme.accent,
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 56, height: 30)
        }
        .scaleEffect(bowlScale * breathScale)
        .opacity(bowlOpacity)
        .accessibilityHidden(true)
    }

    private func tokenLayer(in size: CGSize) -> some View {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let visibleSegments = Array(segments.prefix(maximumAnimatedTokens))
        let tail = segments.dropFirst(visibleSegments.count).joined()
        let animating = phase == .lifting || phase == .gathering

        return WordFlowLayout(direction: textDirection, rowSpacing: 1) {
            ForEach(Array(visibleSegments.enumerated()), id: \.offset) { index, segment in
                let frame = tokenFrames[index] ?? .zero
                FlyingMealToken(
                    text: segment,
                    index: index,
                    delay: Double(max(0, animatedCount - 1 - index)) * 0.018,
                    rotation: Double((index * 19 % 51) - 25),
                    destination: CGSize(width: center.x - frame.midX, height: center.y - frame.midY),
                    shouldAnimate: tokenLayoutReady && animating,
                    isLifting: phase == .lifting,
                    coordinateSpace: canvasName
                )
            }

            if !tail.isEmpty {
                Text(tail)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(phase == .lifting ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: phase)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    private func captureTokenFrames(_ incoming: [Int: CGRect]) {
        guard !tokenLayoutReady else { return }
        for (index, frame) in incoming where frame.width > 0 && frame.height > 0 {
            if tokenFrames[index] == nil { tokenFrames[index] = frame }
        }
        if tokenFrames.count >= animatedCount {
            tokenLayoutReady = true
        }
    }

    private func runAnimation() async {
        if isFinished {
            await handOff()
        } else if reduceMotion {
            await showReducedMotionBowl()
        } else {
            await liftAndGatherWords()
        }
    }

    private func liftAndGatherWords() async {
        let startedAt = Date()
        guard await pause(for: 0.55) else { return }

        phase = .gathering
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            glowOpacity = 0.35
            glowScale = 1.15
        }
        guard await pause(for: 0.16) else { return }

        phase = .bowl
        bowlVisible = true
        withAnimation(.easeOut(duration: 0.18)) {
            glowOpacity = 0
            glowScale = 1.45
        }
        withAnimation(.easeInOut(duration: 0.45)) {
            bowlProgress = 1
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) {
            bowlScale = 1
            bowlOpacity = 1
        }
        guard await pause(for: 0.45) else { return }
        completeBowlStroke()

        phase = .waiting
        steamActive = true
        let timeUntilCaption = max(0, 1.2 - Date().timeIntervalSince(startedAt))
        guard await pause(for: timeUntilCaption) else { return }
        withAnimation(.easeInOut(duration: 0.2)) { captionOpacity = 1 }
        await waitUntilFinishedOrCancelled()
    }

    private func showReducedMotionBowl() async {
        let startedAt = Date()
        phase = .bowl
        bowlVisible = true
        withAnimation(.easeInOut(duration: 0.3)) {
            bowlProgress = 1
            bowlScale = 1
            bowlOpacity = 1
        }
        guard await pause(for: 0.3) else { return }
        completeBowlStroke()
        phase = .waiting
        steamActive = true
        let timeUntilCaption = max(0, 1.2 - Date().timeIntervalSince(startedAt))
        guard await pause(for: timeUntilCaption) else { return }
        withAnimation(.easeInOut(duration: 0.2)) { captionOpacity = 1 }
        await waitUntilFinishedOrCancelled()
    }

    private func handOff() async {
        guard !Task.isCancelled else { return }
        if phase == .lifting {
            phase = .gathering
            withAnimation(.spring(response: 0.12, dampingFraction: 0.9)) {
                glowOpacity = 0.3
                glowScale = 1.2
            }
            guard await pause(for: 0.025) else { return }
        }

        phase = .handingOff
        steamActive = false
        breathScale = 1
        withAnimation(.easeOut(duration: 0.12)) {
            captionOpacity = 0
            glowOpacity = 0
        }

        let needsStroke = bowlProgress < 0.999
        if needsStroke {
            bowlVisible = true
            withAnimation(.easeOut(duration: 0.18)) { bowlProgress = 1 }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.9)) {
                bowlScale = 1
                bowlOpacity = 1
            }
            guard await pause(for: 0.18) else { return }
        }
        completeBowlStroke()

        withAnimation(.spring(response: 0.1, dampingFraction: 0.9)) { bowlScale = 0.96 }
        guard await pause(for: 0.035) else { return }
        withAnimation(.spring(response: 0.15, dampingFraction: 0.92)) {
            bowlScale = 0.9
            bowlOpacity = 0
        }
        guard await pause(for: 0.11), !Task.isCancelled else { return }
        onHandOffComplete()
    }

    private func breatheWhileWaiting() async {
        guard phase == .waiting, !reduceMotion else { return }
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 1)) { breathScale = 1.03 }
            guard await pause(for: 1) else { return }
            withAnimation(.easeInOut(duration: 1)) { breathScale = 1 }
            guard await pause(for: 1) else { return }
        }
    }

    private func waitUntilFinishedOrCancelled() async {
        while !Task.isCancelled {
            guard await pause(for: 60) else { return }
        }
    }

    private func pause(for seconds: TimeInterval) async -> Bool {
        do {
            try await Task.sleep(for: .seconds(seconds))
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    @MainActor
    private func completeBowlStroke() {
        guard !didPlayStrokeHaptic else { return }
        didPlayStrokeHaptic = true
        RafeFeedback.haptic(.soft(0.6))
    }

    private static func segments(in text: String) -> [String] {
        let containsArabic = text.unicodeScalars.contains { isArabic($0.value) }
        if !text.contains(where: \.isWhitespace), !containsArabic {
            return text.map(String.init)
        }

        var result: [String] = []
        var current = ""
        for character in text {
            current.append(character)
            if character.isWhitespace {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    private static func direction(for text: String, fallback: LayoutDirection) -> LayoutDirection {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x1EE00...0x1EEFF:
                return .rightToLeft
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x052F:
                return .leftToRight
            default:
                continue
            }
        }
        return fallback
    }

    private static func isArabic(_ value: UInt32) -> Bool {
        (0x0600...0x06FF).contains(value) ||
        (0x0750...0x077F).contains(value) ||
        (0x08A0...0x08FF).contains(value) ||
        (0xFB50...0xFDFF).contains(value) ||
        (0xFE70...0xFEFF).contains(value) ||
        (0x1EE00...0x1EEFF).contains(value)
    }
}

private struct FlyingMealToken: View {
    let text: String
    let index: Int
    let delay: TimeInterval
    let rotation: Double
    let destination: CGSize
    let shouldAnimate: Bool
    let isLifting: Bool
    let coordinateSpace: String

    @State private var lifted = false
    @State private var gathered = false

    private var offset: CGSize {
        if gathered { return destination }
        if lifted { return CGSize(width: destination.width * 0.18, height: -9) }
        return .zero
    }

    var body: some View {
        Text(text)
            .font(.title3.weight(.medium))
            .foregroundStyle(Theme.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: TokenFramePreferenceKey.self,
                        value: [index: geometry.frame(in: .named(coordinateSpace))]
                    )
                }
            }
            .opacity(gathered ? 0 : (isLifting || shouldAnimate ? 1 : 0))
            .offset(offset)
            .rotationEffect(.degrees(gathered ? rotation : (lifted ? rotation * 0.25 : 0)))
            .scaleEffect(gathered ? 0.2 : (lifted ? 0.92 : 1))
            .animation(.easeOut(duration: 0.25), value: isLifting)
            .task(id: shouldAnimate) {
                guard shouldAnimate else { return }
                do {
                    if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
                    guard !Task.isCancelled else { return }
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.9)) { lifted = true }
                    try await Task.sleep(for: .seconds(0.1))
                    guard !Task.isCancelled else { return }
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { gathered = true }
                } catch {
                    return
                }
            }
    }
}

private struct WordFlowLayout: Layout {
    let direction: LayoutDirection
    var rowSpacing: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposedWidth = proposal.width ?? subviews.reduce(CGFloat.zero) {
            $0 + $1.sizeThatFits(.unspecified).width
        }
        let availableWidth = max(proposedWidth, 1)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: availableWidth, height: nil))
            if x > 0, x + size.width > availableWidth {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            x += size.width
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: availableWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = direction == .leftToRight ? bounds.minX : bounds.maxX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if direction == .leftToRight {
                if x > bounds.minX, x + size.width > bounds.maxX {
                    x = bounds.minX
                    y += rowHeight + rowSpacing
                    rowHeight = 0
                }
                subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
                x += size.width
            } else {
                if x < bounds.maxX, x - size.width < bounds.minX {
                    x = bounds.maxX
                    y += rowHeight + rowSpacing
                    rowHeight = 0
                }
                subview.place(at: CGPoint(x: x, y: y), anchor: .topTrailing, proposal: ProposedViewSize(size))
                x -= size.width
            }
            rowHeight = max(rowHeight, size.height)
        }
    }
}

private struct TokenFramePreferenceKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { current, _ in current })
    }
}

struct MonolineBowlShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.06, y: rect.minY + rect.height * 0.24))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - rect.width * 0.06, y: rect.minY + rect.height * 0.24),
            control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.34)
        )
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.37, y: rect.maxY - rect.height * 0.03))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.37, y: rect.maxY - rect.height * 0.03))
        return path
    }
}

struct SteamLineShape: Shape {
    var variation: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let x = rect.minX + rect.width * (0.5 + variation * 0.18)
        var path = Path()
        path.move(to: CGPoint(x: x, y: rect.maxY))
        path.addCurve(
            to: CGPoint(x: x + variation * rect.width * 0.1, y: rect.minY),
            control1: CGPoint(x: x - variation * rect.width * 0.35, y: rect.minY + rect.height * 0.68),
            control2: CGPoint(x: x + variation * rect.width * 0.35, y: rect.minY + rect.height * 0.32)
        )
        return path
    }
}

private struct SteamWisp: View {
    let index: Int
    let isActive: Bool
    let reduceMotion: Bool

    @State private var progress: CGFloat = 0
    @State private var opacity = 0.0
    @State private var drift: CGFloat = 0

    var body: some View {
        SteamLineShape(variation: CGFloat(index - 1))
            .trim(from: 0, to: reduceMotion ? 1 : progress)
            .stroke(
                Theme.textSecondary.opacity(opacity * 0.6),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            )
            .offset(y: drift)
            .task(id: isActive) {
                guard isActive else {
                    progress = 0
                    opacity = 0
                    drift = 0
                    return
                }
                guard await pause(for: Double(index) * 0.4) else { return }

                if reduceMotion {
                    progress = 1
                    opacity = 0.45
                    while !Task.isCancelled {
                        withAnimation(.easeInOut(duration: 1.2)) { opacity = 0.7 }
                        guard await pause(for: 1.2) else { return }
                        withAnimation(.easeInOut(duration: 1.2)) { opacity = 0.45 }
                        guard await pause(for: 1.2) else { return }
                    }
                } else {
                    while !Task.isCancelled {
                        withAnimation(.easeOut(duration: 0.8)) {
                            progress = 1
                            opacity = 1
                            drift = -5
                        }
                        guard await pause(for: 0.8) else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            progress = 0
                            opacity = 1
                            drift = 0
                        }
                        guard await pause(for: 0.8) else { return }
                    }
                }
            }
    }

    private func pause(for seconds: TimeInterval) async -> Bool {
        do {
            try await Task.sleep(for: .seconds(seconds))
            return !Task.isCancelled
        } catch {
            return false
        }
    }
}

#Preview("Words become food") {
    VStack(spacing: 18) {
        WordsToFoodLoopPreview(text: "صحن كبسة مع زبادي وبيبسي وصحن مرق")
        WordsToFoodLoopPreview(text: "Grilled chicken, pita, salad and a little hummus")
    }
    .padding(20)
    .background(Theme.background)
}

private struct WordsToFoodLoopPreview: View {
    let text: String
    @State private var isFinished = false
    @State private var cycle = 0

    var body: some View {
        WordsToFoodLoadingView(text: text, isFinished: isFinished) {
            isFinished = false
            cycle += 1
        }
        .id(cycle)
        .frame(height: 132)
        .task {
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(2.7))
                    isFinished = true
                    try await Task.sleep(for: .seconds(0.5))
                } catch {
                    return
                }
            }
        }
    }
}
