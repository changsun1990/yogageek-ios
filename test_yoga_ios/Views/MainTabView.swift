//
//  MainTabView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI
import FirebaseAuth

enum AppTab: String, CaseIterable {
    case home = "Home"
    case explore = "Explore"
    case templates = "Templates"
    case mySequences = "My Sequences"
    case community = "Community"
    case profile = "Profile"
}

struct MainTabView: View {
    var authViewModel: AuthViewModel?
    @Binding var selectedTab: AppTab
    @State private var poseViewModel = PoseViewModel()
    @State private var sequenceViewModel = SequenceViewModel()
    @State private var communityViewModel = CommunityViewModel()
    @State private var userProfile = UserProfile()
    @State private var hasStartedListeners = false
    /// Tabs opened so far, which stay as they were left
    @State private var openedTabs: Set<AppTab> = []
    @State private var keyboardShown = false
    /// The home indicator's margin
    @State private var bottomInset: CGFloat = 0

    /// Guests get the pose library; the tabs that need an account say what they're for, as on the website
    private var isGuest: Bool { authViewModel?.currentUser == nil }

    var body: some View {
        // YogaTabBar switches between the tabs here rather than in a system tab view, which would fold the sixth
        // tab into a More list. Like a tab view, each tab is made the first time it's opened and kept from then on.
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if tab == selectedTab || openedTabs.contains(tab) {
                    let isSelected = tab == selectedTab
                    content(for: tab)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .accessibilityHidden(!isSelected)
                        .zIndex(isSelected ? 1 : 0)
                }
            }
        }
        // Tabs change at once, as in a tab view, while the bar's pill glides
        .transaction(value: selectedTab) { $0.animation = nil }
        .onChange(of: selectedTab, initial: true) { _, tab in
            openedTabs.insert(tab)
        }
        .yogaTabBarSpace(tabBarSpace) { bottomInset = $0 }
        .overlay(alignment: .bottom) {
            // Tucked away under the keyboard, as the system's is
            if !keyboardShown {
                YogaTabBar(selection: $selectedTab)
                    .padding(.bottom, bottomInset - YogaTabBar.drop(bottomInset: bottomInset))
                    .ignoresSafeArea(.container, edges: .bottom)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboardShown = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboardShown = false }
        }
        .task {
            await setupListeners()
        }
    }

    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        switch tab {
        case .home: homeTab
        case .explore: ExploreView(poseViewModel: poseViewModel, sequenceViewModel: sequenceViewModel, onShowMySequences: { selectedTab = .mySequences })
        case .templates:
            TemplatesView(
                poses: poseViewModel.poses,
                sequenceViewModel: sequenceViewModel,
                communityViewModel: communityViewModel,
                onShowMySequences: { selectedTab = .mySequences }
            )
        case .mySequences: sequencesTab
        case .community: communityTab
        case .profile: profileTab
        }
    }

    /// None while the keyboard is up and the bar is tucked away
    private var tabBarSpace: CGFloat {
        keyboardShown ? 0 : YogaTabBar.space(bottomInset: bottomInset)
    }

    @ViewBuilder
    private var homeTab: some View {
        if isGuest {
            WelcomeView(poseViewModel: poseViewModel, sequenceViewModel: sequenceViewModel, selectedTab: $selectedTab)
        } else {
            HomeView(
                authViewModel: authViewModel,
                sequenceViewModel: sequenceViewModel,
                poseViewModel: poseViewModel,
                communityViewModel: communityViewModel,
                userProfile: userProfile,
                selectedTab: $selectedTab
            )
        }
    }

    @ViewBuilder
    private var sequencesTab: some View {
        if isGuest {
            GuestFeatureView(feature: .sequences)
        } else {
            SequenceListView(viewModel: sequenceViewModel, poses: poseViewModel.poses, communityViewModel: communityViewModel)
        }
    }

    @ViewBuilder
    private var communityTab: some View {
        if isGuest {
            GuestFeatureView(feature: .community)
        } else {
            CommunityView(
                sequenceViewModel: sequenceViewModel,
                communityViewModel: communityViewModel,
                poses: poseViewModel.poses,
                userProfile: userProfile
            )
        }
    }

    @ViewBuilder
    private var profileTab: some View {
        if isGuest {
            GuestFeatureView(feature: .profile)
        } else {
            ProfileView(
                userProfile: userProfile,
                communityViewModel: communityViewModel,
                sequenceViewModel: sequenceViewModel,
                authViewModel: authViewModel,
                onNavigateToSequences: {
                    selectedTab = .mySequences
                }
            )
        }
    }

    private func setupListeners() async {
        guard !hasStartedListeners,
              let user = authViewModel?.currentUser else { return }
        hasStartedListeners = true

        let userId = user.uid
        let displayName = user.displayName ?? "Yoga Practitioner"

        // Run migration if needed
        do {
            try await MigrationService.shared.migrateIfNeeded(userId: userId)
        } catch {
            print("[MainTabView] Migration failed: \(error)")
        }

        // Start all listeners
        sequenceViewModel.startListening(userId: userId)
        communityViewModel.startListening(userId: userId, userName: displayName)

        UserService.shared.startListening(userId: userId) { profile in
            Task { @MainActor in
                if let profile {
                    userProfile.update(from: profile)
                    communityViewModel.updateSafety(from: profile)
                } else {
                    // First sign-in: save initial profile
                    let newProfile = UserProfile()
                    newProfile.id = userId
                    newProfile.displayName = displayName
                    do {
                        try await UserService.shared.saveProfile(newProfile, userId: userId)
                    } catch {
                        print("[MainTabView] Save initial profile failed: \(error)")
                    }
                }
            }
        }
    }
}

#Preview {
    MainTabView(selectedTab: .constant(.home))
}
