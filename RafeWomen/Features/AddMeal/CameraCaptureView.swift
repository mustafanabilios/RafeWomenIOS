//
//  CameraCaptureView.swift
//  RafeWomen
//
//  In-app camera capture with Rafe's Garden Frame overlay, followed by
//  the same skeleton waiting card and found-card language. The photo is
//  stored locally through ImageStorageService and, with consent, sent to
//  Google's Gemini AI service for the nutrition estimate.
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
    /// Optional escape hatch to the natural-language composer.
    var onDescribe: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var userScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var state: CameraScanState = .framing
    @State private var isTorchOn = false
    @State private var showAIConsent = false
    @State private var pendingAnalysisData: Data?
    /// Kept until it is understood, so a bad line never costs her the photo.
    @State private var lastPhoto: Data?
    @State private var capturePulse = 0
    @State private var showStageLine = false
    @State private var showLongWait = false
    @State private var photoProgressIndex = 0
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

    var body: some View {
        ScannerScreenChrome(
            state: state,
            isTorchOn: isTorchOn,
            showStageLine: $showStageLine,
            showLongWait: $showLongWait,
            photoProgressIndex: $photoProgressIndex,
            reduceMotion: reduceMotion,
            userScheme: userScheme,
            busyAnalyzerNotice: busyAnalyzerNoticeText,
            session: session,
            onClose: close,
            onToggleTorch: toggleTorch,
            onShutter: capturePhoto,
            onDescribe: describeInstead,
            onRetake: retake,
            onTryAgain: lastPhoto.map { photo in { analyze(data: photo) } },
            onOpenSettings: openSettings,
            onReviewDraft: onAnalyzed,
            onPhotoPicked: { image in
                Task.detached(priority: .userInitiated) {
                    let data = image.jpegData(compressionQuality: 1)
                    await MainActor.run {
                        guard case .framing = state, let data else { return }
                        analyze(data: data)
                    }
                }
            }
        )
        // Camera chrome is always dark like the system camera; result
        // cards re-apply the user's own scheme inside.
        .environment(\.colorScheme, .dark)
        .navigationBarBackButtonHidden()
        .onChange(of: session.isDenied) { _, denied in
            if denied { state = .cameraDenied }
        }
        .onChange(of: session.isUnavailable) { _, unavailable in
            if unavailable { state = .unavailable }
        }
        .onAppear {
            if scenePhase == .active { session.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, case .framing = state {
                session.start()
            } else {
                session.stop()
            }
        }
        .onReceive(busyPollTimer) { _ in
            if case .analyzing = state { busyPoll += 1 }
        }
        .onDisappear {
            analyzeTask?.cancel()
            session.stop()
        }
        .rafePageSheet(isPresented: $showAIConsent, onDismiss: {
            if !AIConsent.granted { pendingAnalysisData = nil }
        }) {
            AIConsentSheet(onAllow: {
                guard let pendingAnalysisData else { return }
                self.pendingAnalysisData = nil
                analyze(data: pendingAnalysisData)
            })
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
                session.stop()
                state = .failed("The camera could not take the photo. Try again.")
                return
            }
            analyze(data: data)
        }
    }

    private func analyze(data: Data) {
        session.stop()
        lastPhoto = data
        guard AIConsent.granted else {
            pendingAnalysisData = data
            showAIConsent = true
            return
        }
        showStageLine = false
        showLongWait = false
        photoProgressIndex = 0
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) {
            state = .analyzing
        }
        UIAccessibility.post(notification: .announcement, argument: "Estimating your meal")
        let startTime = Date()
        analyzeTask = Task {
            do {
                let result = try await service.analyzeMealImage(data)
                let identifier = try? imageStorage.store(imageData: data)
                var draft = MealDraft(analysis: result, source: .camera)
                draft.analysisFinalSource = finalSource(for: result)
                draft.imageLocalIdentifier = identifier
                // The skeleton stays visible at least 350 ms so the
                // reveal never flickers.
                let elapsed = Date().timeIntervalSince(startTime)
                if elapsed < 0.35 {
                    try? await Task.sleep(for: .seconds(0.35 - elapsed))
                }
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.25)) {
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
                withAnimation(.smooth(duration: 0.25)) {
                    state = .failed(error.localizedDescription)
                }
                RafeFeedback.haptic(.warning)
                UIAccessibility.post(notification: .announcement, argument: "The estimate failed")
            }
        }
    }

    private func finalSource(for result: MealAnalysisResult) -> String {
        guard service is AnalysisPipeline,
              let trace = AnalysisPipeline.lastRoutingTraceJSON(),
              let data = trace.data(using: .utf8),
              let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let source = values["finalSource"] as? String else {
            return result.isModelGenerated == true ? "model" : "fallback"
        }
        return source
    }

    private func describeInstead() {
        analyzeTask?.cancel()
        onDescribe?()
        dismiss()
    }

    private func retake() {
        analyzeTask?.cancel()
        if scenePhase == .active { session.start() }
        showStageLine = false
        showLongWait = false
        photoProgressIndex = 0
        withAnimation(.smooth(duration: 0.2)) {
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
    var isTorchOn: Bool
    @Binding var showStageLine: Bool
    @Binding var showLongWait: Bool
    @Binding var photoProgressIndex: Int
    var reduceMotion: Bool
    var userScheme: ColorScheme
    var busyAnalyzerNotice: String? = nil
    @ObservedObject var session: CameraSessionController
    var onClose: () -> Void
    var onToggleTorch: () -> Void
    var onShutter: () -> Void
    var onDescribe: () -> Void
    var onRetake: () -> Void
    /// The photo she already took, once more. Nil when there is none.
    var onTryAgain: (() -> Void)?
    var onOpenSettings: () -> Void
    var onReviewDraft: (MealDraft) -> Void
    var onPhotoPicked: (UIImage) -> Void

    private var isFraming: Bool {
        if case .framing = state { return true }
        return false
    }

    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom))
    }

    var body: some View {
        ZStack {
            if state != .unavailable, state != .cameraDenied {
                CameraPreviewLayerView(session: session.session)
                    .ignoresSafeArea()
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
                    onTryAgain: onTryAgain,
                    onDescribe: onDescribe
                )
                .transition(cardTransition)
            case .cameraDenied:
                CameraDeniedCard(onOpenSettings: onOpenSettings, onDescribe: onDescribe)
            case .unavailable:
                unavailableCard
            case .framing, .analyzing:
                EmptyView()
            }

            GardenCameraOverlay(
                onCapture: { image in
                    guard isFraming else { return }
                    onPhotoPicked(image)
                },
                onShutter: onShutter,
                onDescribe: onDescribe,
                onDismiss: onClose,
                torchOn: isTorchOn,
                onTorch: onToggleTorch,
                grabImage: { UIImage(systemName: "leaf.fill") },
                isActive: isFraming,
                hasTorch: isFraming && session.hasTorch
            )
        }
        .background(Color.black.ignoresSafeArea())
        .animation(.smooth(duration: 0.25), value: state)
        .task(id: showStageLine) {
            guard showStageLine, case .analyzing = state else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled, case .analyzing = state else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
                    photoProgressIndex = (photoProgressIndex + 1) % MealAnalyzingView.photoProgressMessages.count
                }
            }
        }
    }

    private var waitingCard: some View {
        VStack(spacing: 12) {
            RafeLogoAnimated(size: 44, autoPlay: .spinner)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            if showStageLine {
                VStack(spacing: 4) {
                    Text(MealAnalyzingView.photoProgressMessages[photoProgressIndex])
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                    if let busyAnalyzerNotice {
                        Text(busyAnalyzerNotice)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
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
            try? await Task.sleep(for: .milliseconds(600))
            photoProgressIndex = 0
            withAnimation { showStageLine = true }
            try? await Task.sleep(for: .seconds(3.4))
            withAnimation { showLongWait = true }
        }
    }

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
        .sensoryFeedback(trigger: badgeVisible) { _, _ in
            RafeFeedback.isEnabled ? .success : nil
        }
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
        VStack(alignment: .leading, spacing: 6) {
            // The badge takes its own room in the layout: beside the title when
            // both fit on one line, under it otherwise. It never floats over text.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    titleText
                    Spacer(minLength: 0)
                    estimateBadge
                }
                VStack(alignment: .leading, spacing: 8) {
                    titleText
                    estimateBadge
                }
            }
            if let summary = draft.analysisSummary, !summary.isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleText: some View {
        Text(draft.title.isEmpty ? "Your meal" : draft.title)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Always laid out, so revealing it fades in without moving anything.
    private var estimateBadge: some View {
        Text(draft.analysisFinalSource == "model" ? "Estimated by AI" : "Offline estimate — Rafe will refine")
            .font(.caption2.weight(.semibold))
            .multilineTextAlignment(.leading)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Theme.onPetal)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.petal))
            .opacity(badgeVisible ? 1 : 0)
            .animation(.smooth(duration: 0.25), value: badgeVisible)
            .accessibilityHidden(!badgeVisible)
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
                    Text("Review this meal").lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.body.weight(.bold))
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .contentShape(Capsule())
            }
            .background(Capsule().fill(Theme.primaryFill))
            .buttonStyle(RafePillButtonStyle())
            .accessibilityLabel(Text("Review this meal"))
        }
    }
}

// MARK: - Failed + denied (uniform card language)

struct CameraFailedCard: View {
    var message: String
    var onRetake: () -> Void
    var onTryAgain: (() -> Void)?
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
                    if let onTryAgain { onTryAgain() } else { onRetake() }
                }
                RafeSecondaryButton(title: "Describe instead", action: onDescribe)
            }
            if onTryAgain != nil {
                Button("Take another photo", action: onRetake)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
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
            isTorchOn: isTorchOn,
            showStageLine: $showStageLine,
            showLongWait: $showLongWait,
            photoProgressIndex: .constant(0),
            reduceMotion: false,
            userScheme: .light,
            session: session,
            onClose: {}, onToggleTorch: {}, onShutter: {}, onDescribe: {},
            onRetake: {}, onOpenSettings: {}, onReviewDraft: { _ in }, onPhotoPicked: { _ in }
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



