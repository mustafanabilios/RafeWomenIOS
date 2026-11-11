//
//  PermissionService.swift
//  RafeWomen
//
//  Point-of-use camera permission requests. Photo selection uses
//  PhotosPicker, which does not require library authorization.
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
}
