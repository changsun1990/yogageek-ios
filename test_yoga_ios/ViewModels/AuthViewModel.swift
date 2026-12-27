//
//  AuthViewModel.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 2/7/26.
//

import Foundation
import FirebaseAuth

@Observable
@MainActor
class AuthViewModel {
    var isSignedIn: Bool = false
    var currentUser: User?
    var isLoading: Bool = false
    var errorMessage: String?

    private nonisolated(unsafe) var authStateHandle: AuthStateDidChangeListenerHandle?
    /// Sign up opens the main screen itself, once the new account has its name
    private var isCreatingAccount = false

    init() {
        // Firebase has the saved sign-in already, so someone signed in doesn't see the guest screens first
        currentUser = AuthService.shared.currentUser
        isSignedIn = currentUser != nil
        setupAuthStateListener()
    }

    private func setupAuthStateListener() {
        authStateHandle = AuthService.shared.addAuthStateListener { [weak self] user in
            Task { @MainActor in
                // A Premium subscription bought on the website belongs to the account
                SubscriptionService.shared.followWebSubscription(userId: user?.uid)
                // YogaGeek's admins can change the templates
                Task { await TemplateLibrary.shared.checkAdmin(user) }
                guard let self, !self.isCreatingAccount else { return }
                self.currentUser = user
                self.isSignedIn = user != nil
            }
        }
    }

    // MARK: - Sign Up

    func signUp(email: String, password: String, displayName: String) async {
        isLoading = true
        errorMessage = nil
        isCreatingAccount = true
        defer { isCreatingAccount = false }

        do {
            let user = try await AuthService.shared.signUp(email: email, password: password)
            if !displayName.isEmpty {
                // The account is already created, so it opens even if saving the name fails
                try? await AuthService.shared.updateDisplayName(displayName)
            }
            currentUser = user
            isSignedIn = true
            isLoading = false
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    // MARK: - Sign In

    func signIn(email: String, password: String) async {
        isLoading = true
        errorMessage = nil

        do {
            let user = try await AuthService.shared.signIn(email: email, password: password)
            currentUser = user
            isSignedIn = true
            isLoading = false
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    // MARK: - Google Sign In

    func signInWithGoogle() async {
        isLoading = true
        errorMessage = nil

        do {
            let user = try await AuthService.shared.signInWithGoogle()
            currentUser = user
            isSignedIn = true
            isLoading = false
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    // MARK: - Apple Sign In

    func signInWithApple() async {
        isLoading = true
        errorMessage = nil

        do {
            let user = try await AuthService.shared.signInWithApple()
            currentUser = user
            isSignedIn = true
            isLoading = false
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    // MARK: - Facebook Sign In

    func signInWithFacebook() async {
        isLoading = true
        errorMessage = nil

        do {
            let user = try await AuthService.shared.signInWithFacebook()
            currentUser = user
            isSignedIn = true
            isLoading = false
        } catch AuthError.cancelled {
            // Closing Facebook's sheet isn't a mistake to explain
            isLoading = false
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    // MARK: - Sign Out

    func signOut() {
        do {
            try AuthService.shared.signOut()
            currentUser = nil
            isSignedIn = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Delete Account

    /// Returns whether the account was deleted; if it wasn't, errorMessage says why (unless the user cancelled)
    func deleteAccount() async -> Bool {
        isLoading = true
        errorMessage = nil

        do {
            try await AuthService.shared.deleteAccount()
            currentUser = nil
            isSignedIn = false
            isLoading = false
            return true
        } catch AuthError.cancelled {
            isLoading = false
            return false
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
            return false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
            return false
        }
    }

    // MARK: - Password Reset

    func sendPasswordReset(email: String) async -> Bool {
        isLoading = true
        errorMessage = nil

        do {
            try await AuthService.shared.sendPasswordReset(email: email)
            isLoading = false
            return true
        } catch let error as AuthError {
            errorMessage = error.errorDescription
            isLoading = false
            return false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
            return false
        }
    }

    func clearError() {
        errorMessage = nil
    }
}
