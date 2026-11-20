//
//  PermissionService.swift
//  RafeWomen
//
//  Point-of-use camera and microphone permission requests. Photo
//  selection uses PhotosPicker, which does not require library
//  authorization.
//

import AVFoundation

enum PermissionService {

    /// Requests camera access at the moment the user opens Camera.
    static func requestCameraAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false
        }
    }

    /// Requests microphone access at the moment the user opens Talk to
    /// log. A denial never re-prompts: the caller explains and offers
    /// Settings instead.
    static func requestMicrophoneAccess() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }
}
