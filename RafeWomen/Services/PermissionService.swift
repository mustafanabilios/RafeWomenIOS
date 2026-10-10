//
//  PermissionService.swift
//  RafeWomen
//
//  Point-of-use permission requests. Camera and photo-library access
//  are requested only when the user starts Camera or Photo Library,
//  never at launch.
//

import AVFoundation
import Photos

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

    /// Requests photo-library access at the moment the user opens Scan.
    /// Limited access still lets the user pick their own photos.
    static func requestPhotoLibraryAccess() async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return status == .authorized || status == .limited
        default:
            return false
        }
    }
}
