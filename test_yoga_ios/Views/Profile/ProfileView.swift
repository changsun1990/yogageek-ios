//
//  ProfileView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/30/26.
//

import SwiftUI
import FirebaseAuth
import StoreKit

// MARK: - Profile View

struct ProfileView: View {
    @Bindable var userProfile: UserProfile
    var communityViewModel: CommunityViewModel?
    var sequenceViewModel: SequenceViewModel?
    var authViewModel: AuthViewModel?
    var onNavigateToSequences: (() -> Void)?

    @State private var showingEditProfile = false
    @State private var selectedActivityTab: ActivityTab = .sequences
    @State private var showingLikedSequences = false
    @State private var showingSavedSequences = false
    @State private var showingCommentedSequences = false
    @State private var showingLikedDiscussions = false
    @State private var showingCommentedDiscussions = false
    @State private var showingSharedSequences = false
    @State private var showingSignOutConfirmation = false
    @State private var showingDeleteAccountConfirmation = false
    @State private var isDeletingAccount = false
    @State private var showingDeleteAccountError = false
    @State private var showingAbout = false
    @State private var showingBlockedUsers = false
    @State private var showingPaywall = false
    @State private var showingManageSubscription = false

    private var subscription: SubscriptionService { .shared }

    enum ActivityTab: String, CaseIterable {
        case sequences = "Sequences"
        case discussions = "Discussions"
    }

    private var deleteAccountMessage: String {
        let message = "This permanently deletes your account, your profile and sequences, and everything you've shared, posted or commented in the community. This can't be undone."
        var parts = [message]
        // App Review requires telling subscribers that deleting the account doesn't stop billing
        if subscription.hasAppStoreSubscription {
            parts.append("This doesn't cancel YogaGeek Premium. To stop being charged, cancel it in Settings → your name → Subscriptions.")
        }
        if subscription.hasWebSubscription && !subscription.hasBetaAccess {
            parts.append("Your Premium subscription from yogatechie.com is cancelled with it.")
        }
        if authViewModel?.currentUser?.providerData.contains(where: { $0.providerID == "apple.com" }) ?? false {
            parts.append("You'll be asked to confirm with your Apple ID.")
        }
        return parts.joined(separator: "\n\n")
    }

    private func deleteAccount() {
        guard let authViewModel else { return }
        isDeletingAccount = true
        Task {
            let deleted = await authViewModel.deleteAccount()
            isDeletingAccount = false
            // On success the app returns to the sign-in screen; a cancelled Apple prompt leaves no message
            if !deleted && authViewModel.errorMessage != nil {
                showingDeleteAccountError = true
            }
        }
    }

    private var mySharedSequences: [SharedSequence] {
        guard let userId = authViewModel?.currentUser?.uid else { return [] }
        return communityViewModel?.sharedSequences.filter { $0.authorId == userId } ?? []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Profile header
                    profileHeader

                    // Stats
                    statsSection

                    // Subscription
                    premiumSection

                    // Community Activity section
                    communityActivitySection

                    // Experience
                    experienceSection

                    // Favorite styles
                    stylesSection

                    // Goals
                    goalsSection

                    // Practice times
                    practiceTimesSection

                    // About footer
                    Button { showingAbout = true } label: {
                        Text("About YogaGeek")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 8)
                }
                .padding()
            }
            .background(Color.yogaSurface)
            .navigationTitle("Profile")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showingEditProfile = true
                        } label: {
                            Label("Edit Profile", systemImage: "pencil")
                        }

                        if communityViewModel != nil {
                            Button {
                                showingBlockedUsers = true
                            } label: {
                                Label("Blocked People", systemImage: "hand.raised")
                            }
                        }

                        if authViewModel != nil {
                            Divider()

                            Button(role: .destructive) {
                                showingSignOutConfirmation = true
                            } label: {
                                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                            }

                            Button(role: .destructive) {
                                showingDeleteAccountConfirmation = true
                            } label: {
                                Label("Delete Account", systemImage: "trash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .alert("Sign Out", isPresented: $showingSignOutConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Sign Out", role: .destructive) {
                    authViewModel?.signOut()
                }
            } message: {
                Text("Are you sure you want to sign out?")
            }
            .alert("Delete Account?", isPresented: $showingDeleteAccountConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete Account", role: .destructive) {
                    deleteAccount()
                }
            } message: {
                Text(deleteAccountMessage)
            }
            .alert("Couldn't Delete Account", isPresented: $showingDeleteAccountError) {
                Button("OK") { authViewModel?.clearError() }
            } message: {
                Text(authViewModel?.errorMessage ?? "Please try again.")
            }
            .overlay {
                if isDeletingAccount {
                    ZStack {
                        Color.black.opacity(0.3).ignoresSafeArea()
                        ProgressView("Deleting account…")
                            .padding(24)
                            .background(.regularMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            .sheet(isPresented: $showingEditProfile) {
                EditProfileView(userProfile: userProfile, authViewModel: authViewModel)
            }
            .sheet(isPresented: $showingAbout) {
                AboutView()
            }
            .sheet(isPresented: $showingBlockedUsers) {
                if let communityViewModel {
                    BlockedUsersView(communityViewModel: communityViewModel)
                }
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
            .manageSubscriptionsSheet(isPresented: $showingManageSubscription)
            .sheet(isPresented: $showingLikedSequences) {
                ActivityDetailView(
                    title: "Liked Sequences",
                    icon: "heart.fill",
                    iconColor: .red,
                    sequenceIds: userProfile.likedSequenceIds,
                    allSequences: communityViewModel?.sharedSequences ?? []
                )
            }
            .sheet(isPresented: $showingSavedSequences) {
                ActivityDetailView(
                    title: "Saved Sequences",
                    icon: "bookmark.fill",
                    iconColor: Color.yogaPrimary,
                    sequenceIds: userProfile.savedSequenceIds,
                    allSequences: communityViewModel?.sharedSequences ?? []
                )
            }
            .sheet(isPresented: $showingCommentedSequences) {
                ActivityDetailView(
                    title: "Commented Sequences",
                    icon: "bubble.right.fill",
                    iconColor: .green,
                    sequenceIds: userProfile.commentedSequenceIds,
                    allSequences: communityViewModel?.sharedSequences ?? []
                )
            }
            .sheet(isPresented: $showingLikedDiscussions) {
                DiscussionActivityDetailView(
                    title: "Liked Discussions",
                    icon: "heart.fill",
                    iconColor: .red,
                    postIds: userProfile.likedPostIds,
                    allPosts: communityViewModel?.posts ?? []
                )
            }
            .sheet(isPresented: $showingCommentedDiscussions) {
                DiscussionActivityDetailView(
                    title: "Commented Discussions",
                    icon: "bubble.right.fill",
                    iconColor: .green,
                    postIds: userProfile.commentedPostIds,
                    allPosts: communityViewModel?.posts ?? []
                )
            }
            .sheet(isPresented: $showingSharedSequences) {
                SharedSequencesDetailView(sharedSequences: mySharedSequences)
            }
        }
    }

    private var displayName: String {
        // First try Firebase user's display name, then fall back to userProfile
        if let firebaseName = authViewModel?.currentUser?.displayName, !firebaseName.isEmpty {
            return firebaseName
        }
        return userProfile.displayName.isEmpty ? "Yoga Practitioner" : userProfile.displayName
    }

    private var profileHeader: some View {
        VStack(spacing: 16) {
            Image(systemName: userProfile.profileImageName)
                .font(.system(size: 80))
                .foregroundStyle(Color.yogaPrimary)

            VStack(spacing: 4) {
                Text(displayName)
                    .font(.yogaTitle(22))

                HStack(spacing: 4) {
                    Image(systemName: userProfile.yogaExperienceLevel.icon)
                    Text(userProfile.yogaExperienceLevel.rawValue)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)

                if userProfile.yearsOfPractice > 0 {
                    Text("\(userProfile.yearsOfPractice) years of practice")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !userProfile.bio.isEmpty {
                Text(userProfile.bio)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var statsSection: some View {
        HStack(spacing: 16) {
            Button {
                onNavigateToSequences?()
            } label: {
                StatCard(
                    icon: "rectangle.stack.fill",
                    value: "\(sequenceViewModel?.sequences.count ?? 0)",
                    label: "Created"
                )
            }
            .buttonStyle(.plain)

            Button {
                showingSharedSequences = true
            } label: {
                StatCard(
                    icon: "square.and.arrow.up.fill",
                    value: "\(mySharedSequences.count)",
                    label: "Shared"
                )
            }
            .buttonStyle(.plain)

            StatCard(
                icon: "clock.fill",
                value: formatMinutes(userProfile.totalPracticeMinutes),
                label: "Practice"
            )
        }
    }

    private var premiumSection: some View {
        HStack(spacing: 14) {
            Image(systemName: subscription.isPremium ? "checkmark.seal.fill" : "sparkles")
                .font(.title2)
                .foregroundStyle(Color.yogaPrimary)

            VStack(alignment: .leading, spacing: 2) {
                Text("YogaGeek Premium")
                    .font(.yogaHeadline())
                Text(subscription.hasAppStoreSubscription ? "Active" : subscription.hasBetaAccess ? "Free beta access" : subscription.hasWebSubscription ? "Active · manage it on yogatechie.com" : "Build sequences and practice community sequences")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            // A website subscription is managed on the website, so there's nothing for Apple's sheet to show
            if !(subscription.hasWebSubscription && !subscription.hasAppStoreSubscription) {
                Button {
                    if subscription.isPremium {
                        showingManageSubscription = true
                    } else {
                        showingPaywall = true
                    }
                } label: {
                    Text(subscription.isPremium ? "Manage" : subscription.isEligibleForFreeTrial ? "Try Free" : "Subscribe")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.yogaPrimary)
            }
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var communityActivitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Community Activity")
                .font(.yogaHeadline())

            // Tab picker
            Picker("Activity Type", selection: $selectedActivityTab) {
                ForEach(ActivityTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            if selectedActivityTab == .sequences {
                sequenceActivitySection
            } else {
                discussionActivitySection
            }
        }
    }

    private var sequenceActivitySection: some View {
        VStack(spacing: 12) {
            // Liked sequences
            Button {
                showingLikedSequences = true
            } label: {
                ActivityRow(
                    icon: "heart.fill",
                    iconColor: .red,
                    title: "Liked Sequences",
                    count: userProfile.likedSequenceIds.count
                )
            }
            .buttonStyle(.plain)

            // Saved sequences
            Button {
                showingSavedSequences = true
            } label: {
                ActivityRow(
                    icon: "bookmark.fill",
                    iconColor: Color.yogaPrimary,
                    title: "Saved Sequences",
                    count: userProfile.savedSequenceIds.count
                )
            }
            .buttonStyle(.plain)

            // Commented sequences
            Button {
                showingCommentedSequences = true
            } label: {
                ActivityRow(
                    icon: "bubble.right.fill",
                    iconColor: .green,
                    title: "Commented Sequences",
                    count: userProfile.commentedSequenceIds.count
                )
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var discussionActivitySection: some View {
        VStack(spacing: 12) {
            // Liked discussions
            Button {
                showingLikedDiscussions = true
            } label: {
                ActivityRow(
                    icon: "heart.fill",
                    iconColor: .red,
                    title: "Liked Discussions",
                    count: userProfile.likedPostIds.count
                )
            }
            .buttonStyle(.plain)

            // Commented discussions
            Button {
                showingCommentedDiscussions = true
            } label: {
                ActivityRow(
                    icon: "bubble.right.fill",
                    iconColor: .green,
                    title: "Commented Discussions",
                    count: userProfile.commentedPostIds.count
                )
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var experienceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Experience Level")
                .font(.yogaHeadline())

            HStack(spacing: 12) {
                Image(systemName: userProfile.yogaExperienceLevel.icon)
                    .font(.title2)
                    .foregroundStyle(Color.yogaPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.yogaPrimary.opacity(0.1))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(userProfile.yogaExperienceLevel.rawValue)
                        .font(.subheadline)
                        .fontWeight(.medium)

                    Text(userProfile.yogaExperienceLevel.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var stylesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Favorite Styles")
                .font(.yogaHeadline())

            if userProfile.favoriteStyles.isEmpty {
                Text("No styles selected yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(userProfile.favoriteStyles) { style in
                        HStack(spacing: 4) {
                            Image(systemName: style.icon)
                            Text(style.rawValue)
                        }
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.yogaPrimary.opacity(0.1))
                        .foregroundStyle(Color.yogaPrimary)
                        .clipShape(Capsule())
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.yogaCardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Goals")
                .font(.yogaHeadline())

            if userProfile.goals.isEmpty {
                Text("No goals set yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                VStack(spacing: 8) {
                    ForEach(userProfile.goals) { goal in
                        HStack(spacing: 12) {
                            Image(systemName: goal.icon)
                                .font(.title3)
                                .foregroundStyle(Color.yogaPrimary)
                                .frame(width: 32)

                            Text(goal.rawValue)
                                .font(.subheadline)

                            Spacer()

                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding()
                .background(Color.yogaCardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var practiceTimesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Preferred Practice Times")
                .font(.yogaHeadline())

            if userProfile.preferredPracticeTimes.isEmpty {
                Text("No times selected yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                HStack(spacing: 12) {
                    ForEach(userProfile.preferredPracticeTimes) { time in
                        VStack(spacing: 4) {
                            Image(systemName: time.icon)
                                .font(.title2)
                                .foregroundStyle(Color.yogaPrimary)

                            Text(time.rawValue)
                                .font(.caption)
                                .fontWeight(.medium)

                            Text(time.timeRange)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.yogaCardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    private func formatMinutes(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes)m"
        } else {
            let hours = minutes / 60
            return "\(hours)h"
        }
    }
}

// MARK: - Stat Card

struct StatCard: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.yogaPrimary)

            Text(value)
                .font(.title3)
                .fontWeight(.bold)

            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Activity Row

struct ActivityRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(iconColor)
                .frame(width: 32)

            Text(title)
                .font(.subheadline)

            Spacer()

            Text("\(count)")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Activity Detail View

struct ActivityDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let icon: String
    let iconColor: Color
    let sequenceIds: Set<String>
    let allSequences: [SharedSequence]

    private var filteredSequences: [SharedSequence] {
        allSequences.filter { sequenceIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if filteredSequences.isEmpty {
                    ContentUnavailableView(
                        "No \(title) Yet",
                        systemImage: icon,
                        description: Text("Sequences you \(title.lowercased().replacingOccurrences(of: " sequences", with: "")) will appear here.")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredSequences) { sharedSequence in
                                ActivitySequenceCard(sequence: sharedSequence)
                            }
                        }
                        .padding()
                    }
                }
            }
            .background(Color.yogaSurface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ActivitySequenceCard: View {
    let sequence: SharedSequence

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(sequence.sequence.name)
                        .font(.yogaHeadline())

                    Text("by \(sequence.authorName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if !sequence.sequence.description.isEmpty {
                Text(sequence.sequence.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 16) {
                Label("\(sequence.sequence.sections.count) sections", systemImage: "rectangle.stack")
                Label("\(sequence.sequence.totalPoseCount) poses", systemImage: "figure.yoga")

                Spacer()

                Label("\(sequence.likesCount)", systemImage: "heart.fill")
                    .foregroundStyle(.red)

                Label("\(sequence.savesCount)", systemImage: "bookmark.fill")
                    .foregroundStyle(Color.yogaPrimary)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Discussion Activity Detail View

struct DiscussionActivityDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let icon: String
    let iconColor: Color
    let postIds: Set<String>
    let allPosts: [CommunityPost]

    private var filteredPosts: [CommunityPost] {
        allPosts.filter { postIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if filteredPosts.isEmpty {
                    ContentUnavailableView(
                        "No \(title) Yet",
                        systemImage: icon,
                        description: Text("Discussions you \(title.lowercased().replacingOccurrences(of: " discussions", with: "")) will appear here.")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredPosts) { post in
                                ActivityPostCard(post: post)
                            }
                        }
                        .padding()
                    }
                }
            }
            .background(Color.yogaSurface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ActivityPostCard: View {
    let post: CommunityPost

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(post.title)
                .font(.yogaHeadline())

            Text(post.content)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 8) {
                Text("by \(post.authorName)")
                Text("\u{2022}")
                Text(post.createdAt, style: .relative)

                Spacer()

                Label("\(post.likesCount)", systemImage: "heart")
                Label("\(post.repliesCount)", systemImage: "bubble.right")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Shared Sequences Detail View

struct SharedSequencesDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let sharedSequences: [SharedSequence]

    var body: some View {
        NavigationStack {
            Group {
                if sharedSequences.isEmpty {
                    ContentUnavailableView(
                        "No Shared Sequences Yet",
                        systemImage: "square.and.arrow.up",
                        description: Text("Sequences you share with the community will appear here.")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(sharedSequences) { sharedSequence in
                                ActivitySequenceCard(sequence: sharedSequence)
                            }
                        }
                        .padding()
                    }
                }
            }
            .background(Color.yogaSurface)
            .navigationTitle("My Shared Sequences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return layout(sizes: sizes, containerWidth: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let offsets = layout(sizes: sizes, containerWidth: bounds.width).offsets

        for (subview, offset) in zip(subviews, offsets) {
            subview.place(at: CGPoint(x: bounds.minX + offset.x, y: bounds.minY + offset.y), proposal: .unspecified)
        }
    }

    private func layout(sizes: [CGSize], containerWidth: CGFloat) -> (offsets: [CGPoint], size: CGSize) {
        var offsets: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxWidth: CGFloat = 0

        for size in sizes {
            if currentX + size.width > containerWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }

            offsets.append(CGPoint(x: currentX, y: currentY))
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            maxWidth = max(maxWidth, currentX - spacing)
        }

        return (offsets, CGSize(width: maxWidth, height: currentY + lineHeight))
    }
}

// MARK: - Edit Profile View

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    var userProfile: UserProfile
    var authViewModel: AuthViewModel?

    @State private var editedName: String = ""
    @State private var editedBio: String = ""
    @State private var editedLevel: YogaExperienceLevel = .beginner
    @State private var editedYears: Int = 0
    @State private var editedStyles: Set<YogaStyle> = []
    @State private var editedGoals: Set<YogaGoal> = []
    @State private var editedTimes: Set<PracticeTime> = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Basic Info") {
                    TextField("Display Name", text: $editedName)

                    TextField("Bio", text: $editedBio, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section("Experience") {
                    Picker("Level", selection: $editedLevel) {
                        ForEach(YogaExperienceLevel.allCases) { level in
                            Text(level.rawValue).tag(level)
                        }
                    }

                    Stepper("Years of Practice: \(editedYears)", value: $editedYears, in: 0...50)
                }

                Section("Favorite Styles") {
                    ForEach(YogaStyle.allCases) { style in
                        Button {
                            toggleStyle(style)
                        } label: {
                            HStack {
                                Image(systemName: style.icon)
                                    .frame(width: 24)
                                Text(style.rawValue)
                                Spacer()
                                if editedStyles.contains(style) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.yogaPrimary)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }

                Section("Goals") {
                    ForEach(YogaGoal.allCases) { goal in
                        Button {
                            toggleGoal(goal)
                        } label: {
                            HStack {
                                Image(systemName: goal.icon)
                                    .frame(width: 24)
                                Text(goal.rawValue)
                                Spacer()
                                if editedGoals.contains(goal) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.yogaPrimary)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }

                Section("Preferred Practice Times") {
                    ForEach(PracticeTime.allCases) { time in
                        Button {
                            toggleTime(time)
                        } label: {
                            HStack {
                                Image(systemName: time.icon)
                                    .frame(width: 24)
                                VStack(alignment: .leading) {
                                    Text(time.rawValue)
                                    Text(time.timeRange)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if editedTimes.contains(time) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.yogaPrimary)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveProfile()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                loadProfile()
            }
        }
    }

    private func loadProfile() {
        editedName = userProfile.displayName
        editedBio = userProfile.bio
        editedLevel = userProfile.yogaExperienceLevel
        editedYears = userProfile.yearsOfPractice
        editedStyles = Set(userProfile.favoriteStyles)
        editedGoals = Set(userProfile.goals)
        editedTimes = Set(userProfile.preferredPracticeTimes)
    }

    private func saveProfile() {
        userProfile.displayName = editedName
        userProfile.bio = editedBio
        userProfile.yogaExperienceLevel = editedLevel
        userProfile.yearsOfPractice = editedYears
        userProfile.favoriteStyles = Array(editedStyles)
        userProfile.goals = Array(editedGoals)
        userProfile.preferredPracticeTimes = Array(editedTimes)

        // Save to Firestore
        if let userId = authViewModel?.currentUser?.uid {
            Task {
                try? await UserService.shared.saveProfile(userProfile, userId: userId)
            }
        }

        dismiss()
    }

    private func toggleStyle(_ style: YogaStyle) {
        if editedStyles.contains(style) {
            editedStyles.remove(style)
        } else {
            editedStyles.insert(style)
        }
    }

    private func toggleGoal(_ goal: YogaGoal) {
        if editedGoals.contains(goal) {
            editedGoals.remove(goal)
        } else {
            editedGoals.insert(goal)
        }
    }

    private func toggleTime(_ time: PracticeTime) {
        if editedTimes.contains(time) {
            editedTimes.remove(time)
        } else {
            editedTimes.insert(time)
        }
    }
}

// MARK: - About View

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // App icon + name
                    VStack(spacing: 12) {
                        Image(.yogaGeekLogo)
                            .resizable()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        Text("YogaGeek")
                            .font(.yogaTitle(28))

                        Text("Version \(appVersion)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    // AI Imagery disclosure
                    VStack(alignment: .leading, spacing: 10) {
                        Label("AI-Generated Imagery", systemImage: "sparkles")
                            .font(.yogaHeadline())

                        Text("Pose illustrations in YogaGeek are generated by artificial intelligence and are intended for instructional reference only. They do not depict real individuals.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // Additional info rows
                    VStack(spacing: 0) {
                        InfoRow(label: "Developer", value: "YogaGeek LLC")
                        Divider().padding(.leading, 16)
                        InfoRow(label: "Website", value: "yogatechie.com")
                        Divider().padding(.leading, 16)
                        InfoRow(label: "Support", value: "support@yogatechie.com")
                    }
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    VStack(spacing: 0) {
                        AboutLink(title: "Terms of Service", url: SubscriptionService.termsURL)
                        Divider().padding(.leading, 16)
                        AboutLink(title: "Privacy Policy", url: SubscriptionService.privacyURL)
                        Divider().padding(.leading, 16)
                        AboutLink(title: "Email Support", url: URL(string: "mailto:support@yogatechie.com")!)
                    }
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    Text("© 2026 YogaGeek LLC. All rights reserved.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .background(Color.yogaSurface)
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

#Preview {
    ProfileView(userProfile: UserProfile())
}

private struct AboutLink: View {
    let title: String
    let url: URL

    var body: some View {
        Link(destination: url) {
            HStack {
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }
}
