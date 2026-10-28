//
//  CameraCaptureView.swift
//  RafeWomen
//
//  In-app camera capture, restyled to be one uniform scan experience
//  with the barcode scanner: always-dark system-camera chrome (dim layer
//  with a viewfinder cutout, breathing corner brackets, Liquid Glass
//  controls), then the same skeleton waiting card and the same
//  found-card language (Home-style ring + macro bars + Petal badge)
//  while the photo is analyzed. The photo is stored locally and
//  temporarily through ImageStorageService; nothing is uploaded.
//

import SwiftUI
import UIKit

// MARK: - State machine

enum CameraScanState: Equatable {
    case framing
    case analyzing
    case estimate(MealDraft)
    case failed(String)
    case cameraDenied
    case unavailable
}

// MARK: - Screen

struct CameraCaptureView: View {

    let service: AIService
    var onAnalyzed: (MealDraft) -> Void
    /// Optional escape hatch to the natural-language composer, wired
    /// exactly like the barcode screen's "Describe it instead".
    var onDescribe: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var userScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var state: CameraScanState = .framing
    @State private var isTorchOn = false
    @State private var capturePulse = 0
    @State private var showStageLine = false
    @State private var showLongWait = false
    @State private var analyzeTask: Task<Void, Never>?
    /// Light poll so the busy-hour stage line tracks the analyzer's
    /// real signals while an analysis is in flight.
    @State private var busyPoll = 0
    private let busyPollTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private let imageStorage = ImageStorageService()
    @StateObject private var session = CameraSessionController()

    /// Honest busy-hour stage line: derived only from the analyzer's
    /// recent-overload signals, shown only while analyzing.
    private var busyAnalyzerNoticeText: String? {
        guard case .analyzing = state, service.isBusyHour else { return nil }
        return "The analyzer is busy right now — racing every model for the fastest answer."
    }

    /// A generous frame for a plate, slightly above center like the
    /// barcode viewfinder.
    private var viewfinderRect: CGRect {
        CGRect(x: 0, y: -30, width: 300, height: 220)
    }

    var body: some View {
        ScannerScreenChrome(
            state: state,
            viewfinderRect: viewfinderRect,
            isTorchOn: $isTorchOn,
            capturePulse: capturePulse,
            showStageLine: $showStageLine,
            showLongWait: $showLongWait,
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency,
            userScheme: userScheme,
            busyAnalyzerNotice: busyAnalyzerNoticeText,
            session: session,
            onClose: close,
            onToggleTorch: toggleTorch,
            onShutter: capturePhoto,
            onDescribe: describeInstead,
            onRetake: retake,
            onOpenSettings: openSettings,
            onReviewDraft: onAnalyzed
        )
        // Camera chrome is always dark like the system camera; result
        // cards re-apply the user's own scheme inside.
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(weight: .light), trigger: capturePulse)
        .onChange(of: session.isDenied) { _, denied in
            if denied { state = .cameraDenied }
        }
        .onChange(of: session.isUnavailable) { _, unavailable in
            if unavailable { state = .unavailable }
        }
        .onAppear { session.start() }
        .onReceive(busyPollTimer) { _ in
            if case .analyzing = state { busyPoll += 1 }
        }
        .onDisappear {
            analyzeTask?.cancel()
            session.stop()
        }
    }

    private var stateBindingProxy: CameraScanState {
        get { state }
        nonmutating set { state = newValue }
    }

    // MARK: Flow actions

    private func close() {
        analyzeTask?.cancel()
        session.setTorch(false)
        dismiss()
    }

    private func toggleTorch() {
        isTorchOn.toggle()
        session.setTorch(isTorchOn)
    }

    private func capturePhoto() {
        guard case .framing = state else { return }
        capturePulse += 1
        session.capture { data in
            guard let data else {
                state = .failed("The camera could not take the photo. Try again.")
                return
            }
            analyze(data: data)
        }
    }

    private func analyze(data: Data) {
        showStageLine = false
        showLongWait = false
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) {
            state = .analyzing
        }
        UIAccessibility.post(notification: .announcement, argument: "Estimating your meal")
        let startTime = Date()
        analyzeTask = Task {
            do {
                let identifier = try? imageStorage.store(imageData: data)
                let result = try await service.analyzeMealImage(data)
                var draft = MealDraft(analysis: result, source: .camera)
                draft.imageLocalIdentifier = identifier
                // The skeleton stays visible at least 350 ms so the
                // reveal never flickers.
                let elapsed = Date().timeIntervalSince(startTime)
                if elapsed < 0.35 {
                    try? await Task.sleep(for: .seconds(0.35 - elapsed))
                }
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    state = .estimate(draft)
                }
                UIAccessibility.post(
                    notification: .announcement,
                    argument: "Estimated: \(draft.title), \(Int(draft.calories)) calories"
                )
                session.setTorch(false)
            } catch {
                try? await Task.sleep(for: .seconds(0.35))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    state = .failed(error.localizedDescription)
                }
                UIAccessibility.post(notification: .announcement, argument: "The estimate failed")
            }
        }
    }

    private func describeInstead() {
        analyzeTask?.cancel()
        onDescribe?()
        dismiss()
    }

    private func retake() {
        analyzeTask?.cancel()
        showStageLine = false
        showLongWait = false
        withAnimation(.easeInOut(duration: 0.2)) {
            state = .framing
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Camera chrome and controls

private struct ScannerScreenChrome: View {

    var state: CameraScanState
    var viewfinderRect: CGRect
    @Binding var isTorchOn: Bool
    var capturePulse: Int
    @Binding var showStageLine: Bool
    @Binding var showLongWait: Bool
    var reduceMotion: Bool
    var reduceTransparency: Bool
    var userScheme: ColorScheme
    /// Shown on the waiting stage line when the analyzer reports a real
    /// busy hour (recent overload signals) — honest copy, never invented.
    var busyAnalyzerNotice: String? = nil
    @ObservedObject var session: CameraSessionController
    var onClose: () -> Void
    var onToggleTorch: () -> Void
    var onShutter: () -> Void
    var onDescribe: () -> Void
    var onRetake: () -> Void
    var onOpenSettings: () -> Void
    var onReviewDraft: (MealDraft) -> Void

    private var isFraming: Bool {
        if case .framing = state { return true }
        return false
    }

    private var cardTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .move(edge: .bottom))
    }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                ZStack {
                    if state != .unavailable, state != .cameraDenied {
                        CameraPreviewLayerView(session: session.session)
                            .ignoresSafeArea()
                            .overlay(
                                Theme.background.opacity(0.55)
                                    .reverseMask(cutout: viewfinderRect)
                                    .ignoresSafeArea()
                            )
                    }

                    VStack {
                        topControls
                        Spacer()
                        viewfinder(containerSize: proxy.size)
                            .padding(.bottom, 8)
                        guidanceText
                        Spacer()
                        bottomControls
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }

            if case .analyzing = state {
                waitingCard
            }
            switch state {
            case .estimate(let draft):
                CameraEstimateCard(
                    draft: draft,
                    userScheme: userScheme,
                    reduceMotion: reduceMotion,
                    onReview: onReviewDraft,
                    onRetake: onRetake
                )
                .transition(cardTransition)
            case .failed(let message):
                CameraFailedCard(
                    message: message,
                    onRetake: onRetake,
                    onDescribe: onDescribe
                )
                .transition(cardTransition)
            case .cameraDenied:
                CameraDeniedCard(onOpenSettings: onOpenSettings, onDescribe: onDescribe)
            case .unavailable:
                unavailableCard
            default:
                EmptyView()
            }
        }
        .background(Color.black.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.25), value: state)
    }

    // MARK: Viewfinder effects (same components the barcode screen uses)

    private func viewfinder(containerSize: CGSize) -> some View {
        ZStack {
            ViewfinderBrackets(
                reduceMotion: reduceMotion,
                detectedRect: nil,
                containerSize: containerSize,
                wobble: false
            )
            if isFraming {
                ScanLine(reduceMotion: reduceMotion)
                    .reverseMaskClip(cutout: viewfinderRect)
            }
            if capturePulse > 0, case .analyzing = state {
                RippleRing(reduceMotion: reduceMotion)
            }
        }
        .frame(width: viewfinderRect.width, height: viewfinderRect.height)
        .offset(y: viewfinderRect.origin.y)
    }

    private var topControls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack {
                glassCircleButton(icon: "xmark", label: "Close") {
                    onClose()
                }
                Spacer()
                if session.hasTorch {
                    glassCircleButton(
                        icon: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                        label: isTorchOn ? "Torch on" : "Torch"
                    ) {
                        onToggleTorch()
                    }
                }
            }
            .padding(.horizontal, 24)
        }
    }

    @ViewBuilder
    private var guidanceText: some View {
        switch state {
        case .framing, .analyzing:
            Text(isFraming ? "Frame your meal inside the frame" : "Estimating your meal…")
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.onScrim)
        default:
            EmptyView()
        }
    }

    private var bottomControls: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 12) {
                Button {
                    onShutter()
                } label: {
                    Image(systemName: "circle.inset.filled")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(Theme.onScrim)
                        .frame(width: 72, height: 72)
                        .contentShape(Circle())
                }
                .glassEffect(glass, in: .circle)
                .disabled(!isFraming)
                .accessibilityLabel(Text("Take photo"))

                Button {
                    onDescribe()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "character.cursor.ibeam")
                        Text("Describe it instead")
                    }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.onScrim)
                    .padding(.horizontal, 20)
                    .frame(height: 50)
                    .contentShape(Capsule())
                }
                .glassEffect(glass, in: .capsule)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var glass: Glass {
        reduceTransparency ? .regular.tint(Theme.surface) : .regular.interactive()
    }

    private func glassCircleButton(
        icon: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .glassEffect(glass, in: .circle)
        .accessibilityLabel(Text(label))
    }

    // MARK: Waiting (same skeleton card as the barcode flow)

    private var waitingCard: some View {
        VStack(spacing: 12) {
            RafeLogoAnimated(size: 44, autoPlay: .spinner)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            if showStageLine {
                Text(busyAnalyzerNotice ?? "Reading your plate…")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .transition(.opacity)
            }
            if showLongWait {
                HStack(spacing: 16) {
                    Text("Taking a little longer…")
                        .font(.footnote.weight(.medium))
                    Button("Keep waiting") { showLongWait = false }
                        .font(.footnote.weight(.semibold))
                    Button("Describe instead") { onDescribe() }
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Theme.textSecondary)
                .font(.footnote)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
        .environment(\.colorScheme, userScheme)
        .transition(cardTransition)
        .task {
            // Stage line only after 600 ms to avoid flicker; honest
            // escape hatch at 4 s.
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation { showStageLine = true }
            try? await Task.sleep(for: .seconds(3.4))
            withAnimation { showLongWait = true }
        }
    }

    // MARK: Unavailable

    private var unavailableCard: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeEmptyState(
                iconName: "camera.on.rectangle",
                title: "Camera unavailable",
                message: "This device has no camera available right now. You can describe your meal instead."
            )
            RafeSecondaryButton(title: "Describe instead") { onDescribe() }
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Estimate card (uniform with BarcodeFoundCard)

/// The "found" card for an AI-estimated meal: same surface, same ring
/// mapped to the arc, same macro bars with their 1pt trackEdge outline,
/// Petal badge, and a solid primaryFill action into the shared review.
struct CameraEstimateCard: View {

    var draft: MealDraft
    var userScheme: ColorScheme
    var reduceMotion: Bool
    var onReview: (MealDraft) -> Void
    var onRetake: () -> Void

    @State private var animatedFraction: Double = 0
    @State private var animatedMacros: Double = 0
    @State private var badgeVisible = false

    /// Ring fraction against the same 900 kcal ceiling the barcode
    /// card uses, so both rings read the same way.
    private var ringFraction: Double {
        min(max(draft.calories, 0) / 900, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            ringAndMacros
            portionNote
            reviewButton
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
        .environment(\.colorScheme, userScheme)
        .sensoryFeedback(.success, trigger: badgeVisible)
        .task {
            // Reveal: ring and bars animate 0 → values with a spring.
            withAnimation(.spring(duration: 0.6, bounce: 0.12)) {
                animatedFraction = ringFraction
                animatedMacros = 1
            }
            try? await Task.sleep(for: .milliseconds(250))
            badgeVisible = true
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(draft.title.isEmpty ? "Your meal" : draft.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            if let summary = draft.analysisSummary, !summary.isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if badgeVisible {
                Text("Estimated by AI")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.onPetal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.petal))
                    .transition(.opacity)
            }
        }
    }

    private var ringAndMacros: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().stroke(Theme.track, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: animatedFraction)
                    .stroke(
                        AngularGradient(
                            colors: Theme.ringGradientLight,
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360 * animatedFraction)
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                VStack(spacing: 0) {
                    Text("\(Int(draft.calories))")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                    Text("kcal")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 84, height: 84)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(Int(draft.calories)) calories for this meal"))

            VStack(alignment: .leading, spacing: 8) {
                macroBar(name: "Protein", value: draft.proteinGrams, color: Theme.protein, iconColor: Theme.onPrimary)
                macroBar(name: "Carbs", value: draft.carbohydrateGrams, color: Theme.butter, iconColor: Theme.onSupport)
                macroBar(name: "Fat", value: draft.fatGrams, color: Theme.periwinkle, iconColor: Theme.onSupport)
                if let fiber = draft.fiberGrams {
                    macroBar(name: "Fibre", value: fiber, color: Theme.aquaMist, iconColor: Theme.onSupport)
                }
            }
        }
    }

    /// Same bar anatomy as the barcode found card: name + number always
    /// printed, 1pt trackEdge outline over the track in light mode.
    private func macroBar(name: String, value: Double, color: Color, iconColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(String(format: "%.1f g", value))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule()
                        .fill(color)
                        .frame(width: max(0, proxy.size.width * min(value / 50, 1) * animatedMacros))
                        .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                }
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name): \(String(format: "%.1f grams", value))"))
    }

    private var portionNote: some View {
        Text("Every value is an estimate you can adjust on the next screen.")
            .font(.footnote)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var reviewButton: some View {
        HStack(spacing: 10) {
            Button {
                onReview(draft)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("Review this meal")
                }
                .font(.body.weight(.bold))
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .contentShape(Capsule())
            }
            .background(Capsule().fill(Theme.primaryFill))
            .accessibilityLabel(Text("Review this meal"))
        }
    }
}

// MARK: - Failed + denied (uniform card language)

struct CameraFailedCard: View {
    var message: String
    var onRetake: () -> Void
    var onDescribe: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.berryAlert)
                VStack(alignment: .leading, spacing: 4) {
                    Text("The estimate didn't finish")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                RafePrimaryButton(title: "Try again", iconName: "arrow.clockwise") {
                    onRetake()
                }
                RafeSecondaryButton(title: "Describe instead", action: onDescribe)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
}

struct CameraDeniedCard: View {
    var onOpenSettings: () -> Void
    var onDescribe: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "camera.badge.ellipsis")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.berryAlert)
            Text("Camera access needed")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("Rafe uses the camera only when you choose to snap your plate, so the meal can be estimated for your review. You can allow it in Settings, or describe the meal instead.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                RafePrimaryButton(title: "Open Settings", iconName: "gear") {
                    onOpenSettings()
                }
                RafeSecondaryButton(title: "Describe instead", action: onDescribe)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Previews (states × Light/Dark)

private struct CameraStatePreview: View {
    var state: CameraScanState

    @State private var showStageLine = true
    @State private var showLongWait = false
    @State private var isTorchOn = false
    @StateObject private var session = CameraSessionController()

    var body: some View {
        ScannerScreenChrome(
            state: state,
            viewfinderRect: CGRect(x: 0, y: -30, width: 300, height: 220),
            isTorchOn: $isTorchOn,
            capturePulse: 0,
            showStageLine: $showStageLine,
            showLongWait: $showLongWait,
            reduceMotion: false,
            reduceTransparency: false,
            userScheme: .light,
            session: session,
            onClose: {}, onToggleTorch: {}, onShutter: {}, onDescribe: {},
            onRetake: {}, onOpenSettings: {}, onReviewDraft: { _ in }
        )
        .environment(\.colorScheme, .dark)
    }
}

#Preview("Framing") {
    CameraStatePreview(state: .framing)
}

#Preview("Analyzing") {
    CameraStatePreview(state: .analyzing)
}

#Preview("Estimate") {
    CameraStatePreview(state: .estimate(sampleDraft(withFiber: true)))
}

#Preview("Failed") {
    CameraStatePreview(state: .failed("The estimate service can't be reached."))
}

#Preview("Camera denied") {
    CameraStatePreview(state: .cameraDenied)
}

#Preview("Estimate, dark card") {
    CameraEstimateCard(
        draft: sampleDraft(withFiber: false),
        userScheme: .dark,
        reduceMotion: false,
        onReview: { _ in },
        onRetake: {}
    )
    .padding()
    .background(Theme.background.ignoresSafeArea())
    .environment(\.colorScheme, .dark)
}

private func sampleDraft(withFiber: Bool) -> MealDraft {
    var draft = MealDraft(from: Meal(
        mealType: .lunch,
        title: "Grilled chicken plate",
        calories: 590,
        proteinGrams: 42,
        carbohydrateGrams: 48,
        fatGrams: 21,
        fiberGrams: withFiber ? 4.2 : nil
    ))
    draft.analysisSummary = "Chicken breast, rice and salad — estimated from your photo."
    return draft
}


// MARK: - Shared camera viewfinder effects

extension View {
    /// Dims everything except a rounded cutout (the viewfinder window).
    func reverseMask(cutout: CGRect) -> some View {
        mask {
            Rectangle()
                .overlay {
                    RoundedRectangle(cornerRadius: 24)
                        .frame(width: cutout.width, height: cutout.height)
                        .offset(y: cutout.origin.y)
                        .blendMode(.destinationOut)
                }
        }
        .compositingGroup()
    }

    /// Clips an effect (the scan line) to the viewfinder cutout.
    func reverseMaskClip(cutout: CGRect) -> some View {
        mask {
            RoundedRectangle(cornerRadius: 24)
                .frame(width: cutout.width, height: cutout.height)
                .offset(y: cutout.origin.y)
        }
    }
}

/// Four L-shaped corner brackets, with the same gentle breathing camera treatment.
struct ViewfinderBrackets: View {
    var reduceMotion: Bool
    var detectedRect: CGRect?
    var containerSize: CGSize
    var wobble: Bool

    @State private var wobbleOffset: CGFloat = 0

    var body: some View {
        ZStack {
            if let detectedRect {
                BracketsShape()
                    .frame(width: detectedRect.width, height: detectedRect.height)
                    .offset(
                        x: detectedRect.midX - containerSize.width / 2,
                        y: detectedRect.midY - containerSize.height / 2
                    )
            } else {
                BracketsShape()
                    .frame(width: 300, height: 180)
            }
        }
        .modifier(Breathing(disabled: reduceMotion || detectedRect != nil))
        .modifier(Wobble(offset: $wobbleOffset, active: wobble && !reduceMotion))
    }
}

private struct BracketsShape: View {
    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { corner in
                CornerBracket()
                    .rotationEffect(.degrees(Double(corner) * 90))
            }
        }
    }
}

private struct CornerBracket: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 28, y: 0))
            path.addLine(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 0, y: 28))
        }
        .stroke(Theme.onScrim, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .frame(width: 28, height: 28)
    }
}

private struct Breathing: ViewModifier {
    var disabled: Bool
    @State private var phase = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(disabled ? 1 : (phase ? 1.025 : 1))
            .opacity(disabled ? 1 : (phase ? 1 : 0.85))
            .onAppear {
                guard !disabled else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                    phase = true
                }
            }
    }
}

private struct Wobble: ViewModifier {
    @Binding var offset: CGFloat
    var active: Bool

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .onChange(of: active) { _, isActive in
                guard isActive else { return }
                withAnimation(.easeInOut(duration: 0.25).repeatCount(6, autoreverses: true)) {
                    offset = 6
                }
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    offset = 0
                }
            }
    }
}

/// Mint scan line in the viewfinder; Reduce Motion keeps it at center.
struct ScanLine: View {
    var reduceMotion: Bool
    @State private var pulse = false

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { canvas, size in
                let height = size.height
                let y: CGFloat
                if reduceMotion {
                    y = height / 2
                } else {
                    let period = 1.8
                    let t = timeline.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: period * 2) / period
                    let progress = t <= 1 ? t : 2 - t
                    y = CGFloat(progress) * height
                }

                let trail = CGRect(x: 0, y: y - 40, width: size.width, height: 40)
                canvas.opacity = reduceMotion ? (pulse ? 1 : 0.6) : 1
                canvas.fill(
                    Path(trail),
                    with: .linearGradient(
                        Gradient(colors: [Theme.accent.opacity(0.35), Theme.accent.opacity(0)]),
                        startPoint: CGPoint(x: 0, y: trail.minY),
                        endPoint: CGPoint(x: 0, y: trail.maxY)
                    )
                )
                let rect = CGRect(x: 0, y: y - 1, width: size.width, height: 2)
                canvas.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Theme.accent))
            }
        }
        .onAppear {
            guard reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

/// One ripple ring on photo capture.
struct RippleRing: View {
    var reduceMotion: Bool
    @State private var played = false

    var body: some View {
        Circle()
            .stroke(Theme.accent, lineWidth: 2)
            .scaleEffect(played ? 1.6 : 1)
            .opacity(played ? 0 : 0.6)
            .onAppear {
                guard !reduceMotion else {
                    played = true
                    return
                }
                withAnimation(.easeOut(duration: 0.7)) {
                    played = true
                }
            }
    }
}
