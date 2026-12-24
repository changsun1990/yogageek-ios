//
//  CommunityViewModel.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 2/9/26.
//

import Foundation

@Observable
@MainActor
class CommunityViewModel: @unchecked Sendable {
    // Everything the listeners return; what's shown leaves out people this user blocked and what they reported
    private var allSharedSequences: [SharedSequence] = []
    private var allPosts: [CommunityPost] = []
    private var commentsCache: [String: [SequenceComment]] = [:]
    private var repliesCache: [String: [SequenceComment]] = [:]

    /// People this user blocked, by id, with the name they had then
    private(set) var blockedUsers: [String: String] = [:]
    /// Where each piece of content this user reported is stored, as in "posts/abc": an ID alone isn't enough,
    /// since a post and a shared sequence can have the same one
    private(set) var reportedContentPaths: Set<String> = []
    /// Posting, commenting and sharing wait until the community guidelines are agreed to
    private(set) var hasAcceptedGuidelines = false

    private var userId: String?
    private var userName: String?

    var sharedSequences: [SharedSequence] {
        allSharedSequences.filter { isShown(CommunityContent($0)) }
    }

    var posts: [CommunityPost] {
        allPosts.filter { isShown(CommunityContent($0)) }
    }

    func comments(for sequenceId: String) -> [SequenceComment] {
        visibleComments(commentsCache[sequenceId] ?? [], onSequence: sequenceId)
    }

    func replies(for postId: String) -> [SequenceComment] {
        (repliesCache[postId] ?? []).filter { isShown(CommunityContent(reply: $0, onPost: postId)) }
    }

    private func visibleComments(_ comments: [SequenceComment], onSequence sequenceId: String) -> [SequenceComment] {
        comments
            .filter { isShown(CommunityContent(comment: $0, onSequence: sequenceId)) }
            .map { comment in
                var comment = comment
                comment.replies = visibleComments(comment.replies, onSequence: sequenceId)
                return comment
            }
    }

    private func isShown(_ content: CommunityContent) -> Bool {
        blockedUsers[content.authorId] == nil && !reportedContentPaths.contains(content.path)
    }

    /// Whether this user wrote it: theirs can be deleted, anyone else's reported or blocked
    func isMine(_ authorId: String) -> Bool {
        authorId == userId
    }

    // MARK: - Listening

    func startListening(userId: String, userName: String) {
        self.userId = userId
        self.userName = userName

        SequenceService.shared.startListeningToSharedSequences { [weak self] sequences in
            Task { @MainActor in
                self?.allSharedSequences = sequences
            }
        }

        CommunityService.shared.startListeningToPosts { [weak self] posts in
            Task { @MainActor in
                self?.allPosts = posts
            }
        }
    }

    func stopListening() {
        SequenceService.shared.stopListeningToSharedSequences()
        CommunityService.shared.stopListeningToPosts()
        SequenceService.shared.stopAllCommentListeners()
        CommunityService.shared.stopAllReplyListeners()
        allSharedSequences = []
        allPosts = []
        commentsCache = [:]
        repliesCache = [:]
        userId = nil
        userName = nil
    }

    // MARK: - Share Sequence

    func shareSequence(_ sequence: YogaSequence, description: String) async throws {
        guard let userId, let userName else { return }
        _ = try await SequenceService.shared.shareSequence(
            sequence,
            authorId: userId,
            authorName: userName,
            description: description
        )
    }

    // MARK: - Likes/Saves

    func toggleLike(sequenceId: String, userProfile: UserProfile) {
        guard let userId else { return }
        let isLiked = userProfile.likedSequenceIds.contains(sequenceId)
        // Optimistic update
        if isLiked {
            userProfile.likedSequenceIds.remove(sequenceId)
        } else {
            userProfile.likedSequenceIds.insert(sequenceId)
        }
        Task {
            try? await SequenceService.shared.toggleLike(sequenceId: sequenceId, increment: !isLiked)
            if isLiked {
                try? await UserService.shared.removeLikedSequence(sequenceId, userId: userId)
            } else {
                try? await UserService.shared.addLikedSequence(sequenceId, userId: userId)
            }
        }
    }

    func toggleSave(sequenceId: String, userProfile: UserProfile) {
        guard let userId else { return }
        let isSaved = userProfile.savedSequenceIds.contains(sequenceId)
        // Optimistic update
        if isSaved {
            userProfile.savedSequenceIds.remove(sequenceId)
        } else {
            userProfile.savedSequenceIds.insert(sequenceId)
        }
        Task {
            try? await SequenceService.shared.toggleSave(sequenceId: sequenceId, increment: !isSaved)
            if isSaved {
                try? await UserService.shared.removeSavedSequence(sequenceId, userId: userId)
            } else {
                try? await UserService.shared.addSavedSequence(sequenceId, userId: userId)
            }
        }
    }

    // MARK: - Comments

    func loadComments(for sequenceId: String) {
        SequenceService.shared.startListeningToComments(sequenceId: sequenceId) { [weak self] comments in
            Task { @MainActor in
                self?.commentsCache[sequenceId] = comments
            }
        }
    }

    func unloadComments(for sequenceId: String) {
        SequenceService.shared.stopListeningToComments(sequenceId: sequenceId)
        commentsCache.removeValue(forKey: sequenceId)
    }

    func addComment(sequenceId: String, content: String, parentCommentId: String? = nil) {
        guard let userId, let userName else { return }
        Task {
            try? await SequenceService.shared.addComment(
                sequenceId: sequenceId,
                authorId: userId,
                authorName: userName,
                content: content,
                parentCommentId: parentCommentId
            )
        }
    }

    // MARK: - Posts

    func createPost(title: String, content: String) {
        guard let userId, let userName else { return }
        Task {
            try? await CommunityService.shared.createPost(
                authorId: userId,
                authorName: userName,
                title: title,
                content: content
            )
        }
    }

    func togglePostLike(postId: String, userProfile: UserProfile) {
        guard let userId else { return }
        let isLiked = userProfile.likedPostIds.contains(postId)
        // Optimistic update
        if isLiked {
            userProfile.likedPostIds.remove(postId)
        } else {
            userProfile.likedPostIds.insert(postId)
        }
        Task {
            try? await CommunityService.shared.togglePostLike(postId: postId, increment: !isLiked)
            if isLiked {
                try? await UserService.shared.removeLikedPost(postId, userId: userId)
            } else {
                try? await UserService.shared.addLikedPost(postId, userId: userId)
            }
        }
    }

    // MARK: - Replies

    func loadReplies(for postId: String) {
        CommunityService.shared.startListeningToReplies(postId: postId) { [weak self] replies in
            Task { @MainActor in
                self?.repliesCache[postId] = replies
            }
        }
    }

    func unloadReplies(for postId: String) {
        CommunityService.shared.stopListeningToReplies(postId: postId)
        repliesCache.removeValue(forKey: postId)
    }

    func addReply(postId: String, content: String) {
        guard let userId, let userName else { return }
        Task {
            try? await CommunityService.shared.addReply(
                postId: postId,
                authorId: userId,
                authorName: userName,
                content: content
            )
        }
    }

    // MARK: - Safety

    func updateSafety(from profile: UserProfile) {
        blockedUsers = profile.blockedUsers
        reportedContentPaths = profile.reportedContentPaths
        hasAcceptedGuidelines = profile.hasAcceptedCommunityGuidelines
    }

    func acceptGuidelines() {
        guard let userId else { return }
        hasAcceptedGuidelines = true
        Task {
            try? await UserService.shared.acceptCommunityGuidelines(userId: userId)
        }
    }

    /// The report goes to YogaGeek, and the reporter doesn't see the content again
    func report(_ content: CommunityContent, reason: ReportReason, details: String) async throws {
        guard let userId else { return }
        try await CommunityService.shared.report(content, reason: reason, details: details, reporterId: userId)
        reportedContentPaths.insert(content.path)
        try? await UserService.shared.addReportedContent(path: content.path, userId: userId)
    }

    func block(authorId: String, authorName: String) {
        guard let userId, authorId != userId else { return }
        blockedUsers[authorId] = authorName
        Task {
            try? await UserService.shared.blockUser(authorId, name: authorName, userId: userId)
        }
    }

    func unblock(authorId: String) {
        guard let userId else { return }
        blockedUsers.removeValue(forKey: authorId)
        Task {
            try? await UserService.shared.unblockUser(authorId, userId: userId)
        }
    }

    /// Deletes something this user posted; the listeners take it off the screen
    func delete(_ content: CommunityContent) async throws {
        guard isMine(content.authorId) else { return }
        let parts = content.path.split(separator: "/").map(String.init)
        switch content.kind {
        case .sharedSequence:
            try await SequenceService.shared.deleteSharedSequence(content.id)
        case .post:
            try await CommunityService.shared.deletePost(postId: content.id)
        case .comment:
            try await SequenceService.shared.deleteComment(sequenceId: parts[1], commentId: content.id)
        case .reply:
            try await CommunityService.shared.deleteReply(postId: parts[1], replyId: content.id)
        }
    }
}
