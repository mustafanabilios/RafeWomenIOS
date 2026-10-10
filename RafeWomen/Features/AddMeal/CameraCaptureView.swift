//
//  CameraCaptureView.swift
//  RafeWomen
//
//  In-app camera capture. The photo is stored locally and temporarily
//  through ImageStorageService, analyzed locally by the mock service,
//  and then handed to the single review screen. Nothing is uploaded.
//

import SwiftUI
import UIKit

struct CameraCaptureView: View {

    let service: AIService
    var onAnalyzed: (MealDraft) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var capturedImageData: Data?
    @State private var isAnalyzing = false
    @State private var errorText: String?

    private let imageStorage = ImageStorageService()

    var body: some View {
        ZStack {
            if !UIImagePickerController.isSourceTypeAvailable(.camera) {
                unavailableView
            } else {
                CameraPicker { data in
                    capturedImageData = data
                } onCancel: {
                    dismiss()
                }
                .ignoresSafeArea()

                if isAnalyzing {
                    analyzingOverlay
                }
            }
        }
        .background(RafeColor.background.ignoresSafeArea())
        .onChange(of: capturedImageData) { _, newValue in
            guard let newValue, !isAnalyzing else { return }
            analyze(data: newValue)
        }
        .navigationTitle("Camera")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var unavailableView: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeEmptyState(
                iconName: "camera.on.rectangle",
                title: "Camera unavailable",
                message: "This device has no camera available right now. You can describe your meal instead."
            )
            .padding(.horizontal, RafeSpacing.l)

            RafeSecondaryButton(title: "Describe instead") {
                dismiss()
            }
            .padding(.horizontal, RafeSpacing.l)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var analyzingOverlay: some View {
        VStack(spacing: RafeSpacing.m) {
            ProgressView()
                .tint(.white)
                .scaleEffect(1.2)
            Text("Estimating your meal…")
                .font(.rafeHeadline)
                .foregroundStyle(Color.white)
        }
        .padding(RafeSpacing.xl)
        .background(Color.black.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private func analyze(data: Data) {
        isAnalyzing = true
        errorText = nil
        Task {
            do {
                let identifier = try? imageStorage.store(imageData: data)
                let result = try await service.analyzeMealImage(data)
                let draft = MealDraft(
                    analysis: result,
                    source: .camera,
                    imageLocalIdentifier: identifier
                )
                onAnalyzed(draft)
            } catch {
                isAnalyzing = false
                errorText = "That didn't work. You can retake the photo or add the numbers yourself."
            }
        }
    }
}

// MARK: - UIKit camera wrapper

private struct CameraPicker: UIViewControllerRepresentable {

    var onCapture: (Data) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {

        let parent: CameraPicker

        init(parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            guard let image = info[.originalImage] as? UIImage,
                  let data = Self.jpegData(from: image) else {
                parent.onCancel()
                return
            }
            parent.onCapture(data)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }

        /// Downscales very large captures before they touch disk.
        private static func jpegData(from image: UIImage) -> Data? {
            let maxDimension: CGFloat = 1280
            let largest = max(image.size.width, image.size.height)
            var target = image
            if largest > maxDimension {
                let scale = maxDimension / largest
                let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                let renderer = UIGraphicsImageRenderer(size: newSize)
                target = renderer.image { _ in
                    image.draw(in: CGRect(origin: .zero, size: newSize))
                }
            }
            return target.jpegData(compressionQuality: 0.85)
        }
    }
}
