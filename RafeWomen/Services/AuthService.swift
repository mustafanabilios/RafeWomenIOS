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
final class AuthService: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {

    private static let sessionDefaultsKey = "rafe.apple.session.v1"
    static let shared = AuthService()

    private(set) var session: AppleSession?
    private var authorizationController: ASAuthorizationController?
    private var pendingIDCallback: ((String) -> Void)?
    private var pendingErrorCallback: ((Error) -> Void)?

    private enum AuthorizationFailure: Error {
        case invalidAppleCredential
    }

    /// nil means "not checked yet".
    private(set) var isICloudAvailable: Bool?

    var isSignedIn: Bool { session != nil }

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.sessionDefaultsKey),
           let stored = try? JSONDecoder().decode(AppleSession.self, from: data) {
            session = stored
        }
    }

    // MARK: - Sign in / sign out

    /// Uses the app's existing AuthService for Apple's stable user identifier.
    func signInWithApple(onID: @escaping (String) -> Void) {
        signInWithApple(onID: onID, onError: { _ in })
    }

    func signInWithApple(
        onID: @escaping (String) -> Void,
        onError: @escaping (Error) -> Void
    ) {
        pendingIDCallback = onID
        pendingErrorCallback = onError
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        authorizationController = controller
        controller.performRequests()
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? UIWindow()
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.handleAuthorization(.success(authorization))
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                let failure = self.pendingErrorCallback
                self.pendingIDCallback = nil
                self.pendingErrorCallback = nil
                self.authorizationController = nil
                failure?(AuthorizationFailure.invalidAppleCredential)
                return
            }
            let completion = self.pendingIDCallback
            self.pendingIDCallback = nil
            self.pendingErrorCallback = nil
            completion?(credential.user)
            self.authorizationController = nil
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let failure = self.pendingErrorCallback
            self.pendingIDCallback = nil
            self.pendingErrorCallback = nil
            self.authorizationController = nil
            failure?(error)
        }
    }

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
