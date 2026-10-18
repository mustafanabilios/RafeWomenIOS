//
//  AuthService.swift
//  RafeWomen
//
//  Apple ID session for Rafe. The session is stored locally so the user
//  stays signed in across launches, re-validated against Apple's
//  credential state, and the iCloud account status is checked so the
//  Profile screen can show whether sync is actually possible.
//

import AuthenticationServices
import SwiftUI

/// The persisted Apple ID session. Only non-sensitive identity fields
/// are kept, and they never leave the device except through the user's
/// own iCloud sync.
struct AppleSession: Codable, Equatable {
    var appleUserID: String
    var displayName: String
    var email: String?
}

@MainActor
@Observable
final class AuthService {

    private static let sessionDefaultsKey = "rafe.apple.session.v1"

    private(set) var session: AppleSession?

    /// nil means "not checked yet".
    private(set) var isICloudAvailable: Bool?

    var isSignedIn: Bool { session != nil }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.sessionDefaultsKey),
           let stored = try? JSONDecoder().decode(AppleSession.self, from: data) {
            session = stored
        }
    }

    // MARK: - Sign in / sign out

    func handleAuthorization(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                return
            }
            let name = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            let displayName = name.isEmpty
                ? (credential.email?.split(separator: "@").first.map(String.init) ?? "Your Apple ID")
                : name

            session = AppleSession(
                appleUserID: credential.user,
                displayName: displayName,
                email: credential.email
            )
            persist()
            Task { await refreshICloudStatus() }

        case .failure:
            // The sheet was cancelled or failed; the user stays signed out.
            break
        }
    }

    func signOut() {
        session = nil
        UserDefaults.standard.removeObject(forKey: Self.sessionDefaultsKey)
    }

    // MARK: - State refresh

    /// Re-validates the stored session against Apple so a revoked
    /// sign-in clears itself instead of pretending to be active.
    func refreshCredentialState() async {
        guard let userID = session?.appleUserID else { return }
        let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: userID)
        switch state {
        case .authorized, .transferred:
            break
        default:
            signOut()
        }
    }

    /// Pure FileManager check: no CloudKit API is ever touched, so the
    /// status refresh can never take the app down regardless of what the
    /// device or the provisioning profile supports.
    func refreshICloudStatus() {
        isICloudAvailable = FileManager.default.ubiquityIdentityToken != nil
    }

    // MARK: - Persistence

    private func persist() {
        guard let session,
              let data = try? JSONEncoder().encode(session) else { return }
        UserDefaults.standard.set(data, forKey: Self.sessionDefaultsKey)
    }
}
