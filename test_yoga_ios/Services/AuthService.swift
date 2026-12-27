//
//  AuthService.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 2/7/26.
//

import AuthenticationServices
import Foundation
import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import GoogleSignIn

enum AuthError: LocalizedError {
    case invalidEmail
    case weakPassword
    case emailAlreadyInUse
    case wrongPassword
    case userNotFound
    case networkError
    case accountExistsWithDifferentSignIn
    case cancelled
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .invalidEmail:
            return "Please enter a valid email address."
        case .weakPassword:
            return "Password must be at least 6 characters."
        case .emailAlreadyInUse:
            return "This email is already registered. Please sign in instead."
        case .wrongPassword:
            return "Incorrect password. Please try again."
        case .userNotFound:
            return "No account found with this email. Please sign up."
        case .networkError:
            return "Network error. Please check your connection."
        case .accountExistsWithDifferentSignIn:
            // Each email has one YogaGeek account, whichever way it was created
            return "There's already a YogaGeek account with this email. Please sign in the way you did before."
        case .cancelled:
            return "Sign in was cancelled"
        case .unknown(let message):
            return message
        }
    }
}

class AuthService {
    static let shared = AuthService()
    private static let deleteAccountEndpoint = URL(string: "https://us-central1-yogageek.cloudfunctions.net/deleteAccount")!

    private init() {}

    var currentUser: User? {
        Auth.auth().currentUser
    }

    var isSignedIn: Bool {
        currentUser != nil
    }

    var currentUserId: String? {
        currentUser?.uid
    }

    /// Whether the account is one of YogaGeek's admins, marked by template_admins.py. Asks Firebase for a fresh
    /// token so a newly added admin doesn't have to sign out first; offline, the saved token answers.
    func isAdmin(_ user: User) async -> Bool {
        let token: AuthTokenResult?
        if let fresh = try? await user.getIDTokenResult(forcingRefresh: true) {
            token = fresh
        } else {
            token = try? await user.getIDTokenResult()
        }
        return token?.claims["admin"] as? Bool == true
    }

    // MARK: - Sign Up

    func signUp(email: String, password: String) async throws -> User {
        do {
            let result = try await Auth.auth().createUser(withEmail: email, password: password)
            return result.user
        } catch let error as NSError {
            throw mapFirebaseError(error)
        }
    }

    // MARK: - Sign In

    func signIn(email: String, password: String) async throws -> User {
        do {
            let result = try await Auth.auth().signIn(withEmail: email, password: password)
            return result.user
        } catch let error as NSError {
            throw mapFirebaseError(error)
        }
    }

    // MARK: - Google Sign In

    @MainActor
    func signInWithGoogle() async throws -> User {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.unknown("Missing Firebase client ID")
        }

        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config

        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              var presenter = windowScene.keyWindow?.rootViewController else {
            throw AuthError.unknown("No root view controller found")
        }
        // Google's sheet goes over the sign-in sheet, which is already presented
        while let presented = presenter.presentedViewController {
            presenter = presented
        }

        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)

        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthError.unknown("Failed to get ID token from Google")
        }

        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )

        let authResult = try await signIn(with: credential)
        return authResult.user
    }

    // MARK: - Apple Sign In

    @MainActor
    func signInWithApple() async throws -> User {
        let helper = AppleSignInHelper()
        let appleResult = try await helper.signIn()

        let credential = OAuthProvider.appleCredential(
            withIDToken: appleResult.idToken,
            rawNonce: appleResult.rawNonce,
            fullName: appleResult.fullName
        )

        let authResult = try await signIn(with: credential)

        // Apple only provides the name on first sign-in, so set it now if available
        if authResult.user.displayName == nil || authResult.user.displayName?.isEmpty == true,
           let fullName = appleResult.fullName {
            let displayName = [fullName.givenName, fullName.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            if !displayName.isEmpty {
                try await updateDisplayName(displayName)
            }
        }

        return authResult.user
    }

    // MARK: - Facebook Sign In

    @MainActor
    func signInWithFacebook() async throws -> User {
        let facebookResult = try await FacebookSignInHelper().signIn()

        let credential = OAuthProvider.credential(
            providerID: .facebook,
            idToken: facebookResult.idToken,
            rawNonce: facebookResult.rawNonce
        )

        let authResult = try await signIn(with: credential)
        return authResult.user
    }

    /// Google, Apple and Facebook all finish here, with the errors explained like email sign-in's
    private func signIn(with credential: AuthCredential) async throws -> AuthDataResult {
        do {
            return try await Auth.auth().signIn(with: credential)
        } catch let error as NSError {
            throw mapFirebaseError(error)
        }
    }

    // MARK: - Sign Out

    @MainActor
    func signOut() throws {
        GIDSignIn.sharedInstance.signOut()
        if currentUser?.providerData.contains(where: { $0.providerID == "facebook.com" }) == true {
            FacebookSignInHelper.signOut()
        }
        try Auth.auth().signOut()
    }

    // MARK: - Delete Account

    /// Permanently deletes the account and everything saved with it (done by the deleteAccount
    /// Cloud Function), then signs out
    @MainActor
    func deleteAccount() async throws {
        guard let user = currentUser else { return }

        // Apple requires revoking the app's access to an Apple ID when its account is deleted,
        // which takes a fresh authorization from Apple
        if user.providerData.contains(where: { $0.providerID == "apple.com" }) {
            let appleResult = try await AppleSignInHelper().signIn()
            if let code = appleResult.authorizationCode {
                do {
                    try await Auth.auth().revokeToken(withAuthorizationCode: code)
                } catch {
                    // Not a reason to keep the account; the data and sign-in are still deleted
                    print("[AuthService] Apple token revocation failed: \(error)")
                }
            }
        }

        var request = URLRequest(url: Self.deleteAccountEndpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(try await user.getIDToken())", forHTTPHeaderField: "Authorization")
        if let appCheckToken = try? await AppCheck.appCheck().token(forcingRefresh: false) {
            request.setValue(appCheckToken.token, forHTTPHeaderField: "X-Firebase-AppCheck")
        }
        // Callable functions take {"data": ...}
        request.httpBody = Data(#"{"data":{}}"#.utf8)

        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AuthError.networkError
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            print("[AuthService] deleteAccount failed: \(String(decoding: data, as: UTF8.self))")
            throw AuthError.unknown("Your account couldn't be deleted. Please try again.")
        }

        try signOut()
    }

    // MARK: - Password Reset

    func sendPasswordReset(email: String) async throws {
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email)
        } catch let error as NSError {
            throw mapFirebaseError(error)
        }
    }

    // MARK: - Update Profile

    func updateDisplayName(_ name: String) async throws {
        guard let user = currentUser else { return }
        let changeRequest = user.createProfileChangeRequest()
        changeRequest.displayName = name
        try await changeRequest.commitChanges()
    }

    // MARK: - Auth State Listener

    func addAuthStateListener(_ listener: @escaping (User?) -> Void) -> AuthStateDidChangeListenerHandle {
        Auth.auth().addStateDidChangeListener { _, user in
            listener(user)
        }
    }

    func removeAuthStateListener(_ handle: AuthStateDidChangeListenerHandle) {
        Auth.auth().removeStateDidChangeListener(handle)
    }

    // MARK: - Error Mapping

    private func mapFirebaseError(_ error: NSError) -> AuthError {
        guard let errorCode = AuthErrorCode(rawValue: error.code) else {
            return .unknown(error.localizedDescription)
        }

        switch errorCode {
        case .invalidEmail:
            return .invalidEmail
        case .weakPassword:
            return .weakPassword
        case .emailAlreadyInUse:
            return .emailAlreadyInUse
        case .wrongPassword:
            return .wrongPassword
        case .userNotFound:
            return .userNotFound
        case .networkError:
            return .networkError
        case .accountExistsWithDifferentCredential:
            return .accountExistsWithDifferentSignIn
        default:
            return .unknown(error.localizedDescription)
        }
    }
}
