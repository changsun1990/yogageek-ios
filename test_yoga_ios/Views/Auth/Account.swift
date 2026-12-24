//
//  Account.swift
//  test_yoga_ios
//

import SwiftUI

/// Which screen the sign-in sheet opens on
enum AuthMode: String, Identifiable {
    case signIn
    case signUp

    var id: Self { self }
}

/// Whether someone is signed in, and a way to ask them to. People can look around without an account, as on
/// the website; screens with something that needs one use this to open the sign-in sheet.
struct Account {
    var isSignedIn = false
    var openSignIn: (AuthMode) -> Void = { _ in }

    /// Goes ahead for someone signed in; a guest is asked to sign in instead
    func require(_ perform: () -> Void) {
        if isSignedIn {
            perform()
        } else {
            openSignIn(.signIn)
        }
    }
}

extension EnvironmentValues {
    @Entry var account = Account()
}
