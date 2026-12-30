//
//  CameraCaptureView.swift
//  RafeWomen
//
//  The meal camera: one tap takes the picture that moment, her photo stays
//  on the page while each food in it is written down, and the plate goes
//  straight to where she checks it. The photo is kept on this device through
//  ImageStorageService and, with consent, sent to Google's Gemini AI service
//  for the nutrition estimate.
//

import SwiftUI
import UIKit

// MARK: - State machine

enum CameraScanState: Equatable {
    case framing
    /// The photo is taken; she is asked first whether it may be sent.
    case asking
    case reading
    case failed(String)
    /// She photographed something, but not food.
    case noFood(String)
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
    /// The same photo, ready to be shown.
    @State private var still: UIImage?
    @State private var foods: [FoodItem] = []
    @State private var isSlow = false
    @State private var readTask: Task<Void, Never>?
    /// Which photo is being read, so a late word about the last one isn't heard.
    @State private var turn = 0

    private let imageStorage = ImageStorageService()
    @StateObject private var session = CameraSessionController()

    var body: some View {
        ScannerScreenChrome(
            state: state,
            still: still,
            foods: foods,
            isSlow: isSlow,
            isTorchOn: isTorchOn,
            reduceMotion: reduceMotion,
            userScheme: userScheme,
            session: session,
            onClose: close,
            onToggleTorch: toggleTorch,
            onShutter: capturePhoto,
            onDescribe: describeInstead,
            onRetake: retake,
            onTryAgain: lastPhoto.map { photo in { read(photo) } },
            onOpenSettings: openSettings,
            onPhotoPicked: { data in
                guard case .framing = state else { return }
                read(data)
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
            if unavailable, !isRehearsing { state = .unavailable }
        }
        .onAppear {
            #if DEBUG
            if RafeRehearsal.screen == .photo {
                still = RafeRehearsal.platePhoto
                foods = Array(RafeRehearsal.draft.items.prefix(2))
                state = .reading
                return
            }
            #endif
            // Back from the review: the camera is ready for another photo.
            if case .reading = state, readTask == nil {
                retake()
            } else if scenePhase == .active, case .framing = state {
                session.start()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, case .framing = state {
                session.start()
            } else {
                session.stop()
            }
        }
        .onDisappear {
            readTask?.cancel()
            readTask = nil
            session.stop()
        }
        .rafePageSheet(isPresented: $showAIConsent, onDismiss: {
            if !AIConsent.granted {
                pendingAnalysisData = nil
                retake()
            }
        }) {
            AIConsentSheet(onAllow: {
                guard let pendingAnalysisData else { return }
                self.pendingAnalysisData = nil
                read(pendingAnalysisData)
            })
        }
    }

    private var isRehearsing: Bool {
        #if DEBUG
        return RafeRehearsal.screen == .photo
        #else
        return false
        #endif
    }

    // MARK: Flow actions

    private func close() {
        readTask?.cancel()
        session.setTorch(false)
        dismiss()
    }

    private func toggleTorch() {
        isTorchOn.toggle()
        session.setTorch(isTorchOn)
    }

    private func capturePhoto() {
        guard case .framing = state else { return }
        session.capture { data in
            guard let data else {
                session.stop()
                state = .failed("The camera could not take the photo. Try again.")
                return
            }
            read(data)
        }
    }

    private func read(_ data: Data) {
        // Stopping the camera puts its light out too.
        session.stop()
        isTorchOn = false
        if lastPhoto != data { still = nil }
        lastPhoto = data
        turn += 1
        let photo = turn
        let showing = Task {
            guard still == nil else { return }
            let shown = await Task.detached(priority: .userInitiated) {
                MealImageNormalizer.reduced(data, longestSide: 1600)
            }.value
            guard photo == turn else { return }
            withAnimation(.easeOut(duration: 0.12)) { still = shown }
        }
        guard AIConsent.granted else {
            pendingAnalysisData = data
            state = .asking
            showAIConsent = true
            return
        }
        foods = []
        isSlow = false
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) { state = .reading }
        UIAccessibility.post(notification: .announcement, argument: "Reading your plate")

        readTask?.cancel()
        readTask = Task {
            let patience = Task {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                isSlow = true
            }
            defer { patience.cancel() }
            do {
                let result = try await service.analyzeMealImage(data, onFoods: { soFar in
                    Task { @MainActor in hear(soFar, about: photo) }
                })
                await showing.value
                guard !Task.isCancelled else { return }
                let identifier = await Task.detached { [imageStorage] in
                    try? imageStorage.store(imageData: data)
                }.value
                guard !Task.isCancelled else { return }
                var draft = MealDraft(analysis: result, source: .camera)
                draft.imageLocalIdentifier = identifier
                foods = written(result.items)
                RafeFeedback.haptic(.success)
                UIAccessibility.post(
                    notification: .announcement,
                    argument: "\(draft.title), \(Int(draft.calories)) calories"
                )
                // A breath, so the last food is seen before the page moves on.
                try? await Task.sleep(for: .seconds(0.45))
                guard !Task.isCancelled else { return }
                readTask = nil
                onAnalyzed(draft)
            } catch {
                guard !Task.isCancelled else { return }
                readTask = nil
                RafeFeedback.haptic(.warning)
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                    state = error is NoFoodFound
                        ? .noFood(error.localizedDescription)
                        : .failed(error.localizedDescription)
                }
                UIAccessibility.post(notification: .announcement, argument: error.localizedDescription)
            }
        }
    }

    /// One more food is understood.
    @MainActor
    private func hear(_ soFar: [FoodItem], about photo: Int) {
        // A second reader starts from its first food: what she has stays on
        // the page until the new list is longer.
        guard photo == turn, readTask != nil, soFar.count > foods.count else { return }
        foods = written(soFar)
        RafeFeedback.haptic(.selection)
    }

    /// The whole list comes each time, with new identities: a food that is
    /// already on the page keeps its line.
    private func written(_ list: [FoodItem]) -> [FoodItem] {
        list.enumerated().map { index, food in
            guard index < foods.count, foods[index].name == food.name else { return food }
            var same = food
            same.id = foods[index].id
            return same
        }
    }

    private func describeInstead() {
        readTask?.cancel()
        onDescribe?()
        dismiss()
    }

    private func retake() {
        readTask?.cancel()
        readTask = nil
        turn += 1
        if scenePhase == .active { session.start() }
        foods = []
        isSlow = false
        still = nil
        lastPhoto = nil
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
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
    var still: UIImage?
    var foods: [FoodItem]
    var isSlow: Bool
    var isTorchOn: Bool
    var reduceMotion: Bool
    var userScheme: ColorScheme
    @ObservedObject var session: CameraSessionController
    var onClose: () -> Void
    var onToggleTorch: () -> Void
    var onShutter: () -> Void
    var onDescribe: () -> Void
    var onRetake: () -> Void
    /// The photo she already took, once more. Nil when there is none.
    var onTryAgain: (() -> Void)?
    var onOpenSettings: () -> Void
    var onPhotoPicked: (Data) -> Void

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
            if !isFraming, let still {
                StillPhoto(photo: still)
                    .transition(.opacity)
            }

            switch state {
            case .reading:
                PhotoReadingCard(foods: foods, isSlow: isSlow, onDescribe: onDescribe)
                    .environment(\.colorScheme, userScheme)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(cardTransition)
            case .failed(let message):
                CameraFailedCard(
                    message: message,
                    onRetake: onRetake,
                    onTryAgain: onTryAgain,
                    onDescribe: onDescribe
                )
                .environment(\.colorScheme, userScheme)
                .transition(cardTransition)
            case .noFood(let message):
                CameraFailedCard(
                    title: "No food in this photo",
                    message: message,
                    onRetake: onRetake,
                    onTryAgain: nil,
                    onDescribe: onDescribe
                )
                .environment(\.colorScheme, userScheme)
                .transition(cardTransition)
            case .cameraDenied:
                CameraDeniedCard(onOpenSettings: onOpenSettings, onDescribe: onDescribe)
            case .unavailable:
                unavailableCard
            case .framing, .asking:
                EmptyView()
            }

            GardenCameraOverlay(
                onPick: { data in
                    guard isFraming else { return }
                    onPhotoPicked(data)
                },
                onShutter: onShutter,
                onDescribe: onDescribe,
                onDismiss: onClose,
                torchOn: isTorchOn,
                onTorch: onToggleTorch,
                isActive: isFraming,
                hasTorch: isFraming && session.hasTorch
            )
        }
        .background(Color.black.ignoresSafeArea())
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

// MARK: - Failed + denied (uniform card language)

struct CameraFailedCard: View {
    var title = "The estimate didn't finish"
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
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                if let onTryAgain {
                    RafePrimaryButton(title: "Try again", iconName: "arrow.clockwise") { onTryAgain() }
                } else {
                    RafePrimaryButton(title: "New photo", iconName: "camera") { onRetake() }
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

    @StateObject private var session = CameraSessionController()

    var body: some View {
        ScannerScreenChrome(
            state: state,
            still: nil,
            foods: [],
            isSlow: false,
            isTorchOn: false,
            reduceMotion: false,
            userScheme: .light,
            session: session,
            onClose: {}, onToggleTorch: {}, onShutter: {}, onDescribe: {},
            onRetake: {}, onOpenSettings: {}, onPhotoPicked: { _ in }
        )
        .environment(\.colorScheme, .dark)
    }
}

#Preview("Framing") {
    CameraStatePreview(state: .framing)
}

#Preview("Reading") {
    CameraStatePreview(state: .reading)
}

#Preview("Failed") {
    CameraStatePreview(state: .failed("The estimate service can't be reached."))
}

#Preview("No food") {
    CameraStatePreview(state: .noFood("Take another a little closer, or describe the meal."))
}

#Preview("Camera denied") {
    CameraStatePreview(state: .cameraDenied)
}
