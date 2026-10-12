//
//  BarcodeScannerScreen.swift
//  RafeWomen
//
//  The scanning experience: always-dark camera chrome (system-camera
//  feel) with Liquid Glass controls, and a result sheet that follows the
//  user's own Light/Dark appearance. The state machine drives every
//  animation: searching → hint → detected → lookingUp → found /
//  notFound / failed / cameraDenied. Events feeding the waiting UI come
//  only from the real pipeline.
//

import SwiftUI
import AVFoundation
import UIKit
import os.signpost

// MARK: - State machine

enum ScannerState: Equatable {
    case searching
    case hint(String)
    case detected(code: String)
    case lookingUp(code: String, stage: BarcodeLookupStage)
    case found(BarcodeProduct)
    case notFound(partialName: String?, partialBrand: String?)
    case failed(String)
    case cameraDenied
}

struct BarcodeScannerScreen: View {

    var mealType: MealType
    var onDraft: (MealDraft) -> Void
    var onDescribe: (String) -> Void
    var onManualEntry: () -> Void

    @Environment(\.colorScheme) private var userScheme

    var body: some View {
        ScannerChrome(
            mealType: mealType,
            userScheme: userScheme,
            onDraft: onDraft,
            onDescribe: onDescribe,
            onManualEntry: onManualEntry
        )
        // Camera chrome is always dark like the system camera; the
        // result card re-applies the user's own scheme inside.
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Chrome + state machine

private struct ScannerChrome: View {

    var mealType: MealType
    var userScheme: ColorScheme
    var onDraft: (MealDraft) -> Void
    var onDescribe: (String) -> Void
    var onManualEntry: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Low Power Mode isn't an environment value; track it via the
    /// power-state notification.
    @State private var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    @State private var state: ScannerState = .searching
    @State private var detectedRect: CGRect?
    @State private var isTorchOn = false
    @State private var isManualEntryOpen = false
    @State private var manualCode = ""
    @State private var showLongWait = false
    @State private var showStageLine = false
    @State private var detectionPulse = 0
    @State private var lookupTask: Task<Void, Never>?

    private static let lookupService = BarcodeLookupService()

    private let effectsDisabled = false

    private var viewfinderRect: CGRect {
        // About 300×180, slightly above center.
        CGRect(x: 0, y: -40, width: 300, height: 180)
    }

    var body: some View {
        ZStack {
            cameraLayer

            GeometryReader { proxy in
                ZStack {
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

            if case .lookingUp = state {
                waitingCard
            }
            switch state {
            case .found(let product):
                BarcodeFoundCard(
                    product: product,
                    mealType: mealType,
                    userScheme: userScheme,
                    reduceMotion: reduceMotion,
                    onAdd: { draft in
                        lookupTask?.cancel()
                        onDraft(draft)
                    }
                )
                .transition(cardTransition)
            case .notFound(let partialName, let partialBrand):
                BarcodeNotFoundCard(
                    partialName: partialName,
                    partialBrand: partialBrand,
                    onScanLabel: { scanLabelInstead() },
                    onDescribe: { describeInstead(name: partialName, brand: partialBrand) },
                    onManual: { onManualEntry() }
                )
                .transition(cardTransition)
            case .failed(let message):
                BarcodeFailedCard(
                    message: message,
                    onRetry: { retry() },
                    onManual: { onManualEntry() }
                )
                .transition(cardTransition)
            case .cameraDenied:
                BarcodeDeniedCard()
            default:
                EmptyView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: state)
        .sensoryFeedback(.impact(weight: .light), trigger: detectionPulse)
        .onReceive(
            NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
        ) { _ in
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onAppear { checkCameraPermission() }
        .onDisappear {
            lookupTask?.cancel()
            setTorch(false)
        }
    }

    private var cardTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .move(edge: .bottom))
    }

    // MARK: Camera layer

    private var cameraLayer: some View {
        BarcodeScannerView(
            onDetect: { code, rect in handleDetection(code: code, rect: rect) },
            onFailure: { state = .failed("The camera could not start. Try again.") }
        )
        .ignoresSafeArea()
        .overlay(
            Theme.background.opacity(0.55)
                .reverseMask(cutout: viewfinderRect)
                .ignoresSafeArea()
        )
    }

    // MARK: Overlay (viewfinder, controls, guidance)

    private var topControls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack {
                glassCircleButton(icon: "xmark", label: "Close") {
                    lookupTask?.cancel()
                    setTorch(false)
                    dismiss()
                }
                Spacer()
                if hasTorch {
                    glassCircleButton(
                        icon: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                        label: isTorchOn ? "Torch on" : "Torch",
                        pulse: state == .hint("Move a little closer")
                    ) {
                        isTorchOn.toggle()
                        setTorch(isTorchOn)
                    }
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private func viewfinder(containerSize: CGSize) -> some View {
        ZStack {
            ViewfinderBrackets(
                reduceMotion: reduceMotion || isLowPowerMode,
                detectedRect: detectedRect,
                containerSize: containerSize,
                wobble: isNotFound
            )
            if isSearching {
                ScanLine(reduceMotion: reduceMotion || isLowPowerMode)
                    .reverseMaskClip(cutout: viewfinderRect)
            }
            if case .detected = state {
                RippleRing(reduceMotion: reduceMotion)
            }
        }
        .frame(width: viewfinderRect.width, height: viewfinderRect.height)
        .offset(y: viewfinderRect.origin.y)
    }

    private var isSearching: Bool {
        switch state {
        case .searching, .hint: return true
        default: return false
        }
    }

    private var isNotFound: Bool {
        if case .notFound = state { return true }
        return false
    }

    @ViewBuilder
    private var guidanceText: some View {
        VStack(spacing: 8) {
            switch state {
            case .searching, .detected:
                Text("Point at a barcode")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.onScrim)
            case .hint(let message) where message == "cantScan":
                Button("Can't scan? Type the number") {
                    isManualEntryOpen = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
            case .hint(let message):
                Text(message)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.onScrim)
            default:
                EmptyView()
            }
        }
        .padding(.horizontal, 32)
        .multilineTextAlignment(.center)
    }

    private var bottomControls: some View {
        GlassEffectContainer(spacing: 12) {
            Button {
                isManualEntryOpen = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "character.textbox")
                    Text("Enter code manually")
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
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            if isManualEntryOpen { manualEntryCard }
        }
    }

    private var glass: Glass {
        reduceTransparency ? .regular.tint(Theme.surface) : .regular.interactive()
    }

    private func glassCircleButton(
        icon: String,
        label: String,
        pulse: Bool = false,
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
        .modifier(TorchPulse(active: pulse && !reduceMotion))
    }

    // MARK: Waiting

    private var waitingCard: some View {
        VStack(spacing: 12) {
            BarcodeSkeletonCard(
                reduceMotion: reduceMotion || isLowPowerMode,
                reduceTransparency: reduceTransparency
            )
            if showStageLine, case .lookingUp(_, let stage) = state {
                Text(Self.stageText(for: stage))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .id(stage)
                    .transition(.opacity)
            }
            if showLongWait {
                HStack(spacing: 16) {
                    Text("Taking a little longer…")
                        .font(.footnote.weight(.medium))
                    Button("Keep waiting") {
                        showLongWait = false
                    }
                    .font(.footnote.weight(.semibold))
                    Button("Scan the label") { scanLabelInstead() }
                        .font(.footnote.weight(.semibold))
                    Button("Enter manually") { onManualEntry() }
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
            // Stage line only after 600 ms; long-wait actions at 4 s.
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation { showStageLine = true }
            try? await Task.sleep(for: .seconds(3.4))
            withAnimation { showLongWait = true }
        }
    }

    // MARK: Manual entry

    private var manualEntryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Enter the barcode number")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            TextField("e.g. 3017620422003", text: $manualCode)
                .keyboardType(.numberPad)
                .font(.body.monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceInset))
            if !manualCode.isEmpty, GTINNormalizer.canonicalGTIN13(from: manualCode) == nil {
                Text("That number does not look like a valid barcode yet.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 12) {
                #if DEBUG
                // DEBUG-only sample codes make the flow testable on the
                // Simulator, where no camera exists.
                Menu("Samples") {
                    Button("Nutella (valid)") { manualCode = "3017620422003" }
                    Button("Coca-Cola (valid)") { manualCode = "5449000000996" }
                    Button("Invalid check digit") { manualCode = "3017620422004" }
                }
                .font(.footnote.weight(.semibold))
                #endif

                Spacer()
                Button("Cancel") {
                    isManualEntryOpen = false
                    manualCode = ""
                }
                .font(.subheadline.weight(.semibold))
                RafePrimaryButton(title: "Look up", iconName: "magnifyingglass") {
                    submitManualCode()
                }
                .disabled(GTINNormalizer.canonicalGTIN13(from: manualCode) == nil)
                .frame(width: 130)
            }
            Text("Barcodes are looked up on Open Food Facts and the USDA database.")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 16, y: 6)
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.hairline, lineWidth: 1))
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .environment(\.colorScheme, userScheme)
        .transition(cardTransition)
    }

    // MARK: State transitions (single driver)

    private func handleDetection(code: String, rect: CGRect?) {
        guard GTINNormalizer.canonicalGTIN13(from: code) != nil else { return }
        guard !isBusy else { return }
        detectedRect = rect?.insetBy(dx: -12, dy: -12)
        detectionPulse += 1
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) {
            state = .detected(code: code)
        }
        UIAccessibility.post(notification: .announcement, argument: "Barcode detected: \(code)")
        startLookup(code: code)
    }

    private var isBusy: Bool {
        switch state {
        case .lookingUp, .detected, .found, .notFound, .failed: return true
        default: return false
        }
    }

    private func startLookup(code: String) {
        let startTime = Date()
        let task = Task {
            try? await Task.sleep(for: .milliseconds(450)) // let the spring land
            guard !Task.isCancelled else { return }
            state = .lookingUp(code: code, stage: .openFoodFacts)
            showStageLine = false
            showLongWait = false
            let outcome = await Self.lookupService.lookup(code) { stage in
                Task { @MainActor in
                    guard case .lookingUp = state else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        state = .lookingUp(code: code, stage: stage)
                    }
                }
            }
            guard !Task.isCancelled else { return }
            Self.lookupService.signLookupDuration(from: startTime)
            withAnimation(.easeInOut(duration: 0.25)) {
                switch outcome {
                case .found(let product):
                    state = .found(product)
                    UIAccessibility.post(notification: .announcement, argument: "Found: \(product.name)")
                case .partial(let name, let brand):
                    state = .notFound(partialName: name, partialBrand: brand)
                case .notFound, .invalidCode:
                    state = .notFound(partialName: nil, partialBrand: nil)
                    UIAccessibility.post(notification: .announcement, argument: "Product not found")
                case .failed(let error):
                    state = .failed(Self.failureText(for: error))
                    UIAccessibility.post(notification: .announcement, argument: "Lookup failed")
                }
                setTorch(false)
            }
        }
        lookupTask?.cancel()
        lookupTask = task
    }

    private func retry() {
        guard case .failed = state else { return }
        state = .searching
        detectedRect = nil
    }

    private func scanLabelInstead() {
        lookupTask?.cancel()
        // The existing camera + AI flow is the nutrition-label scanner.
        onDescribe("Nutrition label for \(describePreliminary())")
        dismiss()
    }

    private func describeInstead(name: String?, brand: String?) {
        lookupTask?.cancel()
        let parts = [brand, name].compactMap { $0 }.filter { !$0.isEmpty }
        onDescribe(parts.joined(separator: " "))
        dismiss()
    }

    private func describePreliminary() -> String {
        if case .notFound(let name, let brand) = state, let name {
            return [brand, name].compactMap { $0 }.joined(separator: " ")
        }
        return "the product"
    }

    private func submitManualCode() {
        guard let gtin = GTINNormalizer.canonicalGTIN13(from: manualCode) else { return }
        isManualEntryOpen = false
        manualCode = ""
        handleDetection(code: gtin, rect: nil)
    }

    // MARK: Permissions, hints, torch

    private func checkCameraPermission() {
        Task {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                break
            case .notDetermined:
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                if !granted { state = .cameraDenied }
            default:
                state = .cameraDenied
            }
            startHintTimer()
        }
    }

    private func startHintTimer() {
        Task {
            try? await Task.sleep(for: .seconds(6))
            if case .searching = state {
                withAnimation { state = .hint("Move a little closer") }
            }
            try? await Task.sleep(for: .seconds(6))
            if case .hint = state {
                withAnimation { state = .hint("cantScan") }
            }
        }
    }

    private var hasTorch: Bool {
        AVCaptureDevice.default(for: .video)?.hasTorch == true
    }

    private func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }

    static func stageText(for stage: BarcodeLookupStage) -> String {
        switch stage {
        case .cache: return "Checking saved products"
        case .openFoodFacts: return "Searching Open Food Facts"
        case .usda: return "Checking the USDA database"
        case .preparing: return "Preparing nutrition"
        }
    }

    static func failureText(for error: BarcodeLookupError) -> String {
        switch error {
        case .rateLimited: return "The product databases are busy right now."
        case .offline, .network: return "The product databases can't be reached."
        case .timeout: return "This is taking too long."
        }
    }
}

// MARK: - Small helpers

/// Breathing pulse for the torch at the 6-second hint.
private struct TorchPulse: ViewModifier {
    var active: Bool
    @State private var pulsing = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(active && pulsing ? 1.12 : 1)
            .onChange(of: active) { _, isActive in
                guard isActive else { return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    pulsing = true
                }
            }
    }
}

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

// MARK: - Viewfinder effects

/// Four L-shaped corner brackets. They breathe while searching, spring
/// onto the detected bounds, and wobble once on not-found.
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

/// scale 1.00 ↔ 1.025 and opacity 0.85 ↔ 1.0, 1.6 s ease-in-out forever.
struct Breathing: ViewModifier {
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

/// Soft horizontal wobble, 3 cycles of 6 pt, once.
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

/// The Mint Glow scan line sweeping top ↔ bottom, drawn on Canvas from
/// the timeline so it never mutates per-frame state. Reduce Motion /
/// Low Power Mode: a static line pulsing opacity 0.6 ↔ 1.0.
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

                // Soft 40 pt glow trail fading to clear.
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

/// One ripple ring on detection: scale 1 → 1.6, opacity 0.6 → 0.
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