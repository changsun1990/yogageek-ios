//
//  test_yoga_iosApp.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import FacebookLogin
import FirebaseAppCheck
import FirebaseCore
import FirebaseCrashlytics
import GoogleSignIn
import SwiftUI

@main
struct test_yoga_iosApp: App {
    @State private var authViewModel: AuthViewModel

    init() {
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        #endif
        FirebaseApp.configure()
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(true)
        SubscriptionService.shared.start()
        _authViewModel = State(initialValue: AuthViewModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView(authViewModel: authViewModel)
        }
    }
}

struct RootView: View {
    var authViewModel: AuthViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if authViewModel.isSignedIn {
                MainTabView(authViewModel: authViewModel)
            } else {
                AuthContainerView(authViewModel: authViewModel)
            }
        }
        .onOpenURL { url in
            if url.scheme == "yogageek-spotify" {
                MusicManager.shared.handleSpotifyURL(url)
            } else if url.scheme?.hasPrefix("fb") == true {
                ApplicationDelegate.shared.application(UIApplication.shared, open: url, options: [:])
            } else {
                GIDSignIn.sharedInstance.handle(url)
            }
        }
        .animation(.easeInOut, value: authViewModel.isSignedIn)
        .onChange(of: scenePhase) { _, phase in
            // A subscription can lapse while the app is in the background
            if phase == .active {
                Task { await SubscriptionService.shared.refreshStatus() }
            }
        }
    }
}
