//
//  FacebookSignInHelper.swift
//  test_yoga_ios
//

import FacebookLogin
import Foundation

struct FacebookSignInResult {
    let idToken: String
    let rawNonce: String
}

/// Signs in with Facebook's Limited Login, which needs no permission to track and gives an ID token
/// Firebase accepts, so it opens the same YogaGeek account as Facebook on the website
@MainActor
class FacebookSignInHelper {
    // Facebook's login manager has to stay alive until its sign-in sheet finishes
    private let loginManager = LoginManager()

    func signIn() async throws -> FacebookSignInResult {
        // Started only now, so the app contacts Facebook only for people who choose it; Info.plist
        // turns off everything else the SDK would send Facebook. Starting it again does nothing.
        ApplicationDelegate.shared.initializeSDK()

        let nonce = SignInNonce.random()
        guard let configuration = LoginConfiguration(
            permissions: ["public_profile", "email"],
            tracking: .limited,
            nonce: SignInNonce.sha256(nonce)
        ) else {
            throw AuthError.unknown("Couldn't start signing in with Facebook. Please try again.")
        }

        return try await withCheckedThrowingContinuation { continuation in
            loginManager.logIn(configuration: configuration) { result in
                switch result {
                case .success:
                    if let idToken = AuthenticationToken.current?.tokenString {
                        continuation.resume(returning: FacebookSignInResult(idToken: idToken, rawNonce: nonce))
                    } else {
                        continuation.resume(throwing: AuthError.unknown("Failed to get ID token from Facebook"))
                    }
                case .cancelled:
                    continuation.resume(throwing: AuthError.cancelled)
                case .failed(let error):
                    continuation.resume(throwing: AuthError.unknown(error.localizedDescription))
                }
            }
        }
    }

    /// Forgets the Facebook sign-in, so the next person on this iPhone isn't signed in as them
    static func signOut() {
        LoginManager().logOut()
    }
}
