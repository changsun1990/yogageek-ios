//
//  AuthContainerView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 2/7/26.
//

import SwiftUI

/// Sign in or create an account, in a sheet over whatever the guest was looking at
struct AuthContainerView: View {
    var authViewModel: AuthViewModel
    let onClose: () -> Void
    @State private var showSignUp: Bool

    init(authViewModel: AuthViewModel, startWithSignUp: Bool = false, onClose: @escaping () -> Void) {
        self.authViewModel = authViewModel
        self.onClose = onClose
        _showSignUp = State(initialValue: startWithSignUp)
    }

    var body: some View {
        NavigationStack {
            if showSignUp {
                SignUpView(authViewModel: authViewModel, showSignUp: $showSignUp)
            } else {
                LoginView(authViewModel: authViewModel, showSignUp: $showSignUp)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.black.opacity(0.25), in: Circle())
            }
            .padding(16)
            .accessibilityLabel("Close")
        }
    }
}

// MARK: - Login View

struct LoginView: View {
    var authViewModel: AuthViewModel
    @Binding var showSignUp: Bool

    @State private var email = ""
    @State private var password = ""
    @State private var showingForgotPassword = false
    @State private var forgotPasswordEmail = ""
    @State private var showingResetSent = false

    private var canSignIn: Bool {
        !email.isEmpty && !password.isEmpty && !authViewModel.isLoading
    }

    var body: some View {
        AuthScreen(title: "Welcome back", subtitle: "Sign in to continue your yoga journey") {
            VStack(spacing: 16) {
                AuthField("Email") {
                    TextField("you@example.com", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                AuthField("Password") {
                    SecureField("Your password", text: $password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                } accessory: {
                    Button("Forgot password?") {
                        forgotPasswordEmail = email
                        showingForgotPassword = true
                    }
                    .font(.footnote.weight(.bold))
                    .tint(Color.yogaPrimary)
                }

                if let error = authViewModel.errorMessage {
                    AuthErrorNotice(message: error)
                }

                Button(action: signIn) {
                    HStack(spacing: 8) {
                        if authViewModel.isLoading {
                            ProgressView()
                                .tint(.white)
                        }
                        Text("Sign In")
                    }
                }
                .buttonStyle(AuthButtonStyle(prominent: true))
                .disabled(!canSignIn)
            }

            AuthProviderButtons(authViewModel: authViewModel)

            AuthSwitchLink(prompt: "Don't have an account?", action: "Sign up") {
                authViewModel.clearError()
                showSignUp = true
            }
        }
        .alert("Reset Password", isPresented: $showingForgotPassword) {
            TextField("Email", text: $forgotPasswordEmail)
                .textContentType(.emailAddress)
                .autocapitalization(.none)
            Button("Cancel", role: .cancel) {}
            Button("Send Reset Link") {
                Task {
                    let success = await authViewModel.sendPasswordReset(email: forgotPasswordEmail)
                    if success {
                        showingResetSent = true
                    }
                }
            }
        } message: {
            Text("Enter your email address and we'll send you a link to reset your password.")
        }
        .alert("Email Sent", isPresented: $showingResetSent) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your email for a link to reset your password.")
        }
    }

    private func signIn() {
        guard canSignIn else { return }
        Task {
            await authViewModel.signIn(email: email, password: password)
        }
    }
}

// MARK: - Sign Up View

struct SignUpView: View {
    var authViewModel: AuthViewModel
    @Binding var showSignUp: Bool

    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""

    private var passwordsMatch: Bool {
        password == confirmPassword
    }

    private var isFormValid: Bool {
        !email.isEmpty && !password.isEmpty && password.count >= 6 && passwordsMatch
    }

    var body: some View {
        AuthScreen(title: "Create your account", subtitle: "Start your yoga journey today") {
            VStack(spacing: 16) {
                AuthField("Display name") {
                    TextField("Your name", text: $displayName)
                        .textContentType(.name)
                }

                AuthField("Email") {
                    TextField("you@example.com", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                VStack(alignment: .leading, spacing: 6) {
                    AuthField("Password") {
                        SecureField("At least 6 characters", text: $password)
                            .textContentType(.newPassword)
                    }

                    if !password.isEmpty && password.count < 6 {
                        Text("Password must be at least 6 characters")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    AuthField("Confirm password") {
                        SecureField("Re-enter your password", text: $confirmPassword)
                            .textContentType(.newPassword)
                    }

                    if !confirmPassword.isEmpty && !passwordsMatch {
                        Text("Passwords don't match")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if let error = authViewModel.errorMessage {
                    AuthErrorNotice(message: error)
                }

                Button {
                    Task {
                        await authViewModel.signUp(email: email, password: password, displayName: displayName)
                    }
                } label: {
                    HStack(spacing: 8) {
                        if authViewModel.isLoading {
                            ProgressView()
                                .tint(.white)
                        }
                        Text("Create Account")
                    }
                }
                .buttonStyle(AuthButtonStyle(prominent: true))
                .disabled(!isFormValid || authViewModel.isLoading)
            }

            AuthProviderButtons(authViewModel: authViewModel)

            AuthSwitchLink(prompt: "Already have an account?", action: "Sign in") {
                authViewModel.clearError()
                showSignUp = false
            }

            Text("By creating an account you agree to the [Terms of Service](https://yogatechie.com/terms.html) and [Privacy Policy](https://yogatechie.com/privacy.html).")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .tint(Color.yogaPrimary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
        }
    }
}

// MARK: - Layout

/// The website's sign-in look on iPhone: its green panel with the logo, then the form on a sheet
private struct AuthScreen<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                AuthHero()

                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.yogaTitle(30))

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                        .padding(.bottom, 24)

                    content
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
                .background(
                    Color.yogaSurface,
                    in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                )
                // The sheet tucks over the panel's bottom edge
                .padding(.top, -28)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        // Pulling past either end shows the panel's green above and the sheet's color below
        .background {
            VStack(spacing: 0) {
                AuthHero.green
                Color.yogaSurface
            }
            .ignoresSafeArea()
        }
        .fontDesign(.rounded)
    }
}

/// Like the panel beside the website's sign-in form
private struct AuthHero: View {
    static let green = Color(red: 0.435, green: 0.616, blue: 0.490)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(.yogaGeekLogo)
                    .resizable()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)

                Text("YogaGeek")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
            }

            VStack(alignment: .leading, spacing: 0) {
                Text("Design your perfect")
                    .font(.yogaTitle(30))

                Text("yoga flow")
                    .font(.yogaAccent(34))
                    .italic()
                    // The screen's rounded design would otherwise replace the website's serif here
                    .fontDesign(.serif)
                    .foregroundStyle(Color(red: 0.965, green: 0.890, blue: 0.851))
            }

            Text("Explore 370+ poses, build sequences section by section, and practice with a calm guiding voice.")
                .font(.subheadline.weight(.semibold))
                .opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: 480, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 56)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                LinearGradient(
                    stops: [
                        .init(color: Self.green, location: 0),
                        .init(color: Color(red: 0.310, green: 0.478, blue: 0.365), location: 0.55),
                        .init(color: Color(red: 0.490, green: 0.439, blue: 0.345), location: 1)
                    ],
                    startPoint: UnitPoint(x: 0.25, y: 0),
                    endPoint: UnitPoint(x: 0.75, y: 1)
                )

                RadialGradient(
                    colors: [.white.opacity(0.16), .clear],
                    center: UnitPoint(x: 0.85, y: 0.1),
                    startRadius: 0,
                    endRadius: 200
                )
            }
            // Runs on up behind the status bar
            .padding(.top, -100)
        }
    }
}

// MARK: - Form Pieces

/// A labeled field like the website's: a warm fill, and a green edge while typing
private struct AuthField<Field: View, Accessory: View>: View {
    let label: String
    let field: Field
    let accessory: Accessory

    @FocusState private var isFocused: Bool

    init(_ label: String, @ViewBuilder field: () -> Field, @ViewBuilder accessory: () -> Accessory) {
        self.label = label
        self.field = field()
        self.accessory = accessory()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.subheadline.weight(.heavy))
                Spacer()
                accessory
            }

            field
                .focused($isFocused)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(isFocused ? Color.yogaCardBackground : Color.yogaField, in: shape)
                .overlay {
                    shape.strokeBorder(
                        isFocused ? Color.yogaPrimary : Color.primary.opacity(0.1),
                        lineWidth: isFocused ? 1.5 : 1
                    )
                }
                // The whole box takes a tap, not just the line of text
                .contentShape(shape)
                .onTapGesture { isFocused = true }
                .animation(.easeOut(duration: 0.15), value: isFocused)
        }
    }
}

extension AuthField where Accessory == EmptyView {
    init(_ label: String, @ViewBuilder field: () -> Field) {
        self.init(label, field: field) { EmptyView() }
    }
}

private struct AuthErrorNotice: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The website's pill buttons: green for the main action, outlined for the other ways in
private struct AuthButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        AuthButton(configuration: configuration, prominent: prominent)
    }

    private struct AuthButton: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            configuration.label
                .font(.body.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                // Apple allows only black or white behind its logo, so the outlined buttons are one of those
                .background(
                    prominent ? Color.yogaPrimary : (colorScheme == .dark ? Color.black : Color.white),
                    in: Capsule()
                )
                .overlay {
                    if !prominent {
                        Capsule().strokeBorder(Color.primary.opacity(0.18))
                    }
                }
                .opacity(isEnabled ? 1 : 0.5)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}

/// The same other ways in as the website; each makes or opens the same YogaGeek account
private struct AuthProviderButtons: View {
    var authViewModel: AuthViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                dividerLine
                Text("or")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                dividerLine
            }
            .padding(.vertical, 20)

            VStack(spacing: 10) {
                providerButton("Google", logo: Image(.googleLogo)) {
                    await authViewModel.signInWithGoogle()
                }
                providerButton("Apple", logo: Image(systemName: "apple.logo")) {
                    await authViewModel.signInWithApple()
                }
                providerButton("Facebook", logo: Image(.facebookLogo)) {
                    await authViewModel.signInWithFacebook()
                }
            }
        }
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.18))
            .frame(height: 1)
    }

    private func providerButton(_ provider: String, logo: Image, signIn: @escaping () async -> Void) -> some View {
        Button {
            Task { await signIn() }
        } label: {
            HStack(spacing: 10) {
                logo
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                Text("Continue with \(provider)")
            }
        }
        .buttonStyle(AuthButtonStyle(prominent: false))
        .disabled(authViewModel.isLoading)
    }
}

private struct AuthSwitchLink: View {
    let prompt: String
    let action: String
    let perform: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(prompt)
                .foregroundStyle(.secondary)
            Button(action, action: perform)
                .fontWeight(.heavy)
                .tint(Color.yogaPrimary)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
    }
}

#Preview {
    AuthContainerView(authViewModel: AuthViewModel()) {}
}
