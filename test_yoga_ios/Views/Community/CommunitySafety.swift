//
//  CommunitySafety.swift
//  test_yoga_ios
//
//  Reporting, blocking and the community guidelines, which App Review requires wherever people post
//

import SwiftUI

// MARK: - Content Menu

/// The "…" button on community content: report or block for someone else's, delete for your own
struct CommunityContentMenu: View {
    let content: CommunityContent
    var communityViewModel: CommunityViewModel
    /// After it's deleted, reported or its author blocked, so a screen showing only it can close
    var onRemoved: (() -> Void)?

    @State private var reporting: CommunityContent?
    @State private var confirmingBlock = false
    @State private var confirmingDelete = false
    @State private var deleteFailed = false

    var body: some View {
        Menu {
            if communityViewModel.isMine(content.authorId) {
                Button(role: .destructive) {
                    confirmingDelete = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } else {
                Button {
                    reporting = content
                } label: {
                    Label("Report", systemImage: "flag")
                }
                Button(role: .destructive) {
                    confirmingBlock = true
                } label: {
                    Label("Block \(content.authorName)", systemImage: "hand.raised")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More options")
        .sheet(item: $reporting) { content in
            ReportContentSheet(content: content, communityViewModel: communityViewModel, onRemoved: onRemoved)
        }
        .confirmationDialog("Block \(content.authorName)?", isPresented: $confirmingBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) {
                communityViewModel.block(authorId: content.authorId, authorName: content.authorName)
                onRemoved?()
            }
        } message: {
            Text("You won't see their sequences, discussions or comments. You can unblock them in Profile.")
        }
        .confirmationDialog("Delete this \(content.noun)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        try await communityViewModel.delete(content)
                        onRemoved?()
                    } catch {
                        deleteFailed = true
                    }
                }
            }
        } message: {
            Text("This can't be undone.")
        }
        .alert("Couldn't Delete", isPresented: $deleteFailed) {
            Button("OK") {}
        } message: {
            Text("Please check your connection and try again.")
        }
    }
}

// MARK: - Report Sheet

struct ReportContentSheet: View {
    @Environment(\.dismiss) private var dismiss
    let content: CommunityContent
    var communityViewModel: CommunityViewModel
    var onRemoved: (() -> Void)?

    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var isSending = false
    @State private var isSent = false
    @State private var sendFailed = false

    var body: some View {
        NavigationStack {
            Group {
                if isSent {
                    sentView
                } else {
                    form
                }
            }
            .navigationTitle(isSent ? "" : "Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isSent {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Send", action: send)
                            .disabled(reason == nil || isSending)
                    }
                }
            }
            .alert("Couldn't Send Report", isPresented: $sendFailed) {
                Button("OK") {}
            } message: {
                Text("Please check your connection and try again.")
            }
        }
        .interactiveDismissDisabled(isSending)
        .onDisappear {
            if isSent { onRemoved?() }
        }
    }

    private var form: some View {
        Form {
            Section {
                ForEach(ReportReason.allCases) { option in
                    Button {
                        reason = option
                    } label: {
                        HStack {
                            Text(option.title)
                                .foregroundStyle(.primary)
                            Spacer()
                            if reason == option {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.yogaPrimary)
                            }
                        }
                    }
                }
            } header: {
                Text("What's wrong with this \(content.noun)?")
            }

            Section {
                TextField("Anything else we should know? (optional)", text: $details, axis: .vertical)
                    .lineLimit(2...5)
            } footer: {
                Text("YogaGeek reviews every report within 24 hours. Content that breaks the community guidelines is removed, and so are people who post it.")
            }
        }
    }

    private var sentView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.shield")
                .font(.system(size: 48))
                .foregroundStyle(Color.yogaPrimary)

            Text("Thanks for letting us know")
                .font(.yogaTitle(22))

            Text("We'll review it within 24 hours, and you won't see it again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                Button("Done") { dismiss() }
                    .buttonStyle(PillButtonStyle(prominent: true))

                if communityViewModel.blockedUsers[content.authorId] == nil {
                    Button("Also block \(content.authorName)") {
                        communityViewModel.block(authorId: content.authorId, authorName: content.authorName)
                        dismiss()
                    }
                    .buttonStyle(PillButtonStyle(prominent: false))
                }
            }
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func send() {
        guard let reason else { return }
        isSending = true
        Task {
            do {
                try await communityViewModel.report(content, reason: reason, details: details)
                isSent = true
            } catch {
                sendFailed = true
            }
            isSending = false
        }
    }
}

// MARK: - Community Guidelines

/// Something the user went to post, held while they read the guidelines, then done if they agree
struct GuidelinesAction: Identifiable {
    let id = UUID()
    let perform: () -> Void
}

extension View {
    /// Shows the community guidelines while `action` is set; if the user agrees, the action goes ahead
    func communityGuidelinesSheet(for action: Binding<GuidelinesAction?>, communityViewModel: CommunityViewModel) -> some View {
        modifier(GuidelinesSheet(action: action, communityViewModel: communityViewModel))
    }

    /// Explains why text the filter caught wasn't posted
    func languageAlert(isPresented: Binding<Bool>) -> some View {
        alert("Please Keep It Kind", isPresented: isPresented) {
            Button("Edit") {}
        } message: {
            Text("This includes language that isn't allowed in the YogaGeek community. Please change it and try again.")
        }
    }
}

extension CommunityViewModel {
    /// Goes ahead once the user has agreed to the guidelines; until then, asks them first
    func requireGuidelines(_ action: Binding<GuidelinesAction?>, _ perform: @escaping () -> Void) {
        if hasAcceptedGuidelines {
            perform()
        } else {
            action.wrappedValue = GuidelinesAction(perform: perform)
        }
    }
}

private struct GuidelinesSheet: ViewModifier {
    @Binding var action: GuidelinesAction?
    var communityViewModel: CommunityViewModel
    /// The sheet clears `action` before onDismiss runs, so it's kept here
    @State private var shownAction: GuidelinesAction?

    func body(content: Content) -> some View {
        content.sheet(item: $action, onDismiss: {
            if communityViewModel.hasAcceptedGuidelines {
                shownAction?.perform()
            }
            shownAction = nil
        }) { action in
            CommunityGuidelinesView(communityViewModel: communityViewModel)
                .onAppear { shownAction = action }
        }
    }
}

struct CommunityGuidelinesView: View {
    @Environment(\.dismiss) private var dismiss
    var communityViewModel: CommunityViewModel

    private static let rules: [(icon: String, text: String)] = [
        ("heart", "Be kind and respectful. No harassment, bullying, threats or hate."),
        ("eye.slash", "No sexual, violent or graphic content."),
        ("megaphone", "No spam, scams or advertising."),
        ("checkmark.seal", "Only share sequences and words that are yours to share."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("YogaGeek is a kind, supportive place to share yoga. Before you post, comment or share, please agree to keep it that way.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Self.rules, id: \.text) { rule in
                            Label {
                                Text(rule.text)
                                    .font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: rule.icon)
                                    .foregroundStyle(Color.yogaPrimary)
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 16))

                    Text("YogaGeek has zero tolerance for objectionable content and abusive users. You can report anything that breaks these rules, or block the person who posted it. We review reports within 24 hours, remove content that breaks the rules, and remove people who post it.")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("By agreeing, you also accept the [Terms of Service](https://yogatechie.com/terms.html).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .tint(Color.yogaPrimary)

                    Button("I Agree") {
                        communityViewModel.acceptGuidelines()
                        dismiss()
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                }
                .padding(24)
            }
            .background(Color.yogaSurface)
            .navigationTitle("Community Guidelines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Blocked Users

/// In Profile: everyone this user blocked, to unblock
struct BlockedUsersView: View {
    @Environment(\.dismiss) private var dismiss
    var communityViewModel: CommunityViewModel

    private var blocked: [(id: String, name: String)] {
        communityViewModel.blockedUsers
            .map { (id: $0.key, name: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Group {
                if blocked.isEmpty {
                    ContentUnavailableView(
                        "No Blocked People",
                        systemImage: "hand.raised",
                        description: Text("When you block someone in the community, they're listed here.")
                    )
                } else {
                    List {
                        Section {
                            ForEach(blocked, id: \.id) { person in
                                HStack {
                                    Text(person.name)
                                    Spacer()
                                    Button("Unblock") {
                                        communityViewModel.unblock(authorId: person.id)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(Color.yogaPrimary)
                                }
                            }
                        } footer: {
                            Text("You don't see sequences, discussions or comments from people you block.")
                        }
                    }
                }
            }
            .navigationTitle("Blocked People")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
