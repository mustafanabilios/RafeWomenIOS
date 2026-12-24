//
//  RafeCameraRotation.swift
//  RafeWomen
//
//  Keeps the camera picture upright when the app itself can turn: an open
//  iPhone Duo and an iPad. On an iPhone held in portrait the angle is
//  always 90, exactly as before.
//

@preconcurrency import AVFoundation
import UIKit

final class RafeCameraRotation: NSObject, @unchecked Sendable {
    /// Called on the main thread after the picture has turned.
    var onChange: () -> Void = {}

    private let lock = NSLock()
    private var storedAngle: CGFloat = 90
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?
    private weak var layer: AVCaptureVideoPreviewLayer?

    /// The angle the preview shows now. Safe to read from the camera queue.
    var angle: CGFloat {
        lock.lock()
        defer { lock.unlock() }
        return storedAngle
    }

    /// The preview has no connection until the camera is set up, so the
    /// angle is applied again each time a camera starts.
    private static let cameraStarted = Notification.Name("AVCaptureSessionDidStartRunningNotification")

    /// Starts following the way the device is held. Call on the main thread;
    /// calling it again only puts the current angle back on the preview.
    func follow(_ previewLayer: AVCaptureVideoPreviewLayer) {
        layer = previewLayer
        guard coordinator == nil else {
            apply(angle)
            return
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        self.coordinator = coordinator
        NotificationCenter.default.addObserver(
            self, selector: #selector(cameraDidStart), name: Self.cameraStarted, object: nil
        )
        observation = coordinator.observe(
            \.videoRotationAngleForHorizonLevelPreview,
            options: [.initial, .new]
        ) { [weak self] coordinator, _ in
            let next = coordinator.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async { self?.apply(next) }
        }
    }

    @objc private func cameraDidStart() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.apply(self.angle)
        }
    }

    private func apply(_ next: CGFloat) {
        lock.lock()
        storedAngle = next
        lock.unlock()
        guard let connection = layer?.connection, connection.isVideoRotationAngleSupported(next) else { return }
        if connection.videoRotationAngle != next { connection.videoRotationAngle = next }
        onChange()
    }

    deinit {
        observation?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
}
