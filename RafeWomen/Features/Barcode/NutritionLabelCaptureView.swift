//
//  NutritionLabelCaptureView.swift
//  RafeWomen
//
//  Photograph a nutrition table once. The picture is read on this device,
//  never uploaded, and the form that follows is the only place its numbers
//  are kept. The capture stack is the app's existing one.
//

import SwiftUI
import PhotosUI
import UIKit

struct NutritionLabelCaptureView: View {
    let code: String
    var initialName: String = ""
    var initialBrand: String = ""
    var mealType: MealType = MealDraft.guessedMealType()
    var onReview: ((MealDraft) -> Void)? = nil
    var onAdd: ((String, Double, Double, Double, Double, Double) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var session = CameraSessionController()
    @State private var pickerItem: PhotosPickerItem?
    @State private var isWorking = false
    @State private var parsed = ParsedNutritionLabel()
    @State private var labelImage: UIImage?
    @State private var showForm = false
    @State private var errorText: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreviewLayerView(session: session.session)
                .ignoresSafeArea()

            VStack {
                topBar
                Spacer()
                framingHint
                Spacer()
                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                        .padding(.bottom, 10)
                }
                controls
            }
            .padding(.vertical, 18)

            if isWorking {
                workingOverlay
            }
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            if scenePhase == .active && !showForm { session.start() }
        }
        .onDisappear { session.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && !showForm && !isWorking {
                session.start()
            } else {
                session.stop()
            }
        }
        .onChange(of: showForm) { _, showing in
            if showing {
                session.stop()
            } else if scenePhase == .active && !isWorking {
                session.start()
            }
        }
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            newItem.loadTransferable(type: Data.self) { result in
                guard case .success(let data) = result, let data else { return }
                DispatchQueue.main.async { handle(data) }
            }
        }
        .rafePageSheet(isPresented: $showForm) {
            NutritionLabelFormView(
                code: code,
                initialName: initialName,
                initialBrand: initialBrand,
                parsed: parsed,
                labelImage: labelImage,
                mealType: mealType,
                onReview: onReview,
                onAdd: onAdd
            )
        }
        .statusBarHidden()
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(.black.opacity(0.45)))
            }
            .buttonStyle(.rafePress)
            .accessibilityLabel("Close")

            Spacer()

            if session.hasTorch {
                Button { session.setTorch(!session.isTorchOn) } label: {
                    Image(systemName: session.isTorchOn ? "bolt.fill" : "bolt.slash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(.black.opacity(0.45)))
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel(session.isTorchOn ? "Turn the torch off" : "Turn the torch on")
            }
        }
        .padding(.horizontal, 16)
    }

    private var framingHint: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.rafeBrand.opacity(0.9), lineWidth: 2)
                .frame(width: 260, height: 190)
                .overlay(alignment: .bottom) {
                    Text("Fill the frame with the nutrition table")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(.black.opacity(0.5)))
                        .offset(y: 16)
                }
                .accessibilityHidden(true)
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if session.isDenied {
                Text("Camera access is off — choose a photo from your library instead.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            } else {
                Button(action: capture) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.9), lineWidth: 4)
                            .frame(width: 74, height: 74)
                        Circle().fill(.white).frame(width: 60, height: 60)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .accessibilityLabel("Photograph the nutrition label")
            }

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Choose a photo", systemImage: "photo.on.rectangle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.black.opacity(0.55)))
            }
            .disabled(isWorking)
            .accessibilityLabel("Choose a photo of the nutrition label")
        }
        .padding(.bottom, 6)
    }

    private var workingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                    .tint(Color.rafeBrand)
                Text("Reading the label…")
                    .font(.themeSerif(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Text("On this phone — nothing is uploaded.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.black.opacity(0.6)))
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reading the nutrition label on this phone")
    }

    // MARK: - Capture

    private func capture() {
        guard !isWorking else { return }
        session.capture { data in
            guard let data else {
                errorText = "That photo didn't come through. Try once more."
                return
            }
            handle(data)
        }
    }

    private func handle(_ data: Data) {
        session.stop()
        errorText = nil
        isWorking = true
        Task {
            let prepared = await Task.detached(priority: .userInitiated) { Self.prepare(data) }.value
            guard let prepared else {
                await MainActor.run {
                    isWorking = false
                    errorText = "That photo couldn't be read. Try another one, or type the numbers."
                    if scenePhase == .active && !showForm { session.start() }
                }
                return
            }
            do {
                let lines = try await NutritionLabelOCR.recognize(prepared.cgImage, orientation: prepared.orientation)
                let result = NutritionLabelParser.parse(lines: lines)
                await MainActor.run {
                    labelImage = prepared.image
                    parsed = result
                    isWorking = false
                    showForm = true
                }
            } catch is CancellationError {
                await MainActor.run { isWorking = false }
            } catch {
                await MainActor.run {
                    isWorking = false
                    errorText = "Rafe couldn't read that label — you can type the numbers instead."
                    if scenePhase == .active && !showForm { session.start() }
                }
            }
        }
    }

    /// Downscales to 2000 px on the long edge and keeps the picture upright.
    nonisolated private static func prepare(_ data: Data) -> (cgImage: CGImage, orientation: CGImagePropertyOrientation, image: UIImage)? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }

        if longest <= 2000, let cgImage = image.cgImage {
            return (cgImage, orientation(image.imageOrientation), image)
        }

        let scale = 2000 / longest
        let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        // Drawing bakes the orientation in, so the result is already upright.
        guard let cgImage = rendered.cgImage else { return nil }
        return (cgImage, .up, rendered)
    }

    nonisolated private static func orientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .upMirrored: return .upMirrored
        case .down: return .down
        case .downMirrored: return .downMirrored
        case .left: return .left
        case .leftMirrored: return .leftMirrored
        case .right: return .right
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
