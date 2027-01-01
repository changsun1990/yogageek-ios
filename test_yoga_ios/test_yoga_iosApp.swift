//
//  test_yoga_iosApp.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import FacebookLogin
import FirebaseAnalytics
import FirebaseAppCheck
import FirebaseAuth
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
        #if DEBUG
        // Runs from Xcode aren't counted in Analytics
        Analytics.setAnalyticsCollectionEnabled(false)
        #endif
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
    @State private var selectedTab: AppTab = .home
    @State private var authMode: AuthMode?

    var body: some View {
        // Anyone can look around, as on the website; signing in or out starts the tabs over with that
        // account's data, on the tab they were using
        MainTabView(authViewModel: authViewModel, selectedTab: $selectedTab)
            .id(authViewModel.currentUser?.uid)
            .environment(\.account, Account(isSignedIn: authViewModel.isSignedIn) { authMode = $0 })
            .sheet(item: $authMode, onDismiss: authViewModel.clearError) { mode in
                AuthContainerView(authViewModel: authViewModel, startWithSignUp: mode == .signUp) {
                    authMode = nil
                }
            }
            .onChange(of: authViewModel.isSignedIn) { _, isSignedIn in
                if isSignedIn { authMode = nil }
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
            .onChange(of: scenePhase) { _, phase in
                // A subscription can lapse while the app is in the background
                if phase == .active {
                    Task { await SubscriptionService.shared.refreshStatus() }
                }
            }
    }
}
