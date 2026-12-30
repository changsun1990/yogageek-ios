//
//  SequenceListView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI

extension String: @retroactive Identifiable {
    public var id: String { self }
}

struct SequenceListView: View {
    var viewModel: SequenceViewModel
    let poses: [Pose]
    var communityViewModel: CommunityViewModel
    @State private var showingNewGroup = false
    @State private var newGroupName = ""
    @State private var sequenceToEdit: YogaSequence?
    @State private var sequenceToPractice: YogaSequence?
    /// An empty group about to be deleted, once confirmed
    @State private var groupToDelete: String?
    @State private var sequenceToShare: YogaSequence?
    @State private var showingShareSheet = false
    @State private var groupForNewSequence: String?
    /// Each group as a list rather than a shelf, for someone with many sequences
    @AppStorage("sequencesAsList") private var showsList = false

    private var subscription: SubscriptionService { .shared }
    /// Where sequences go when they aren't added from inside a group, as on Home
    private static let defaultGroup = YogaSequence.defaultGroup

    private var lockedMessage: String {
        let message = "Design, organize and practice your own sequences with YogaGeek Premium."
        let count = viewModel.regularSequences.count
        guard count > 0 else { return message }
        return message + " Your \(count) sequence\(count == 1 ? " is" : "s are") saved and will be here when you subscribe."
    }

    var body: some View {
        NavigationStack {
            Group {
                if !subscription.hasLoadedStatus {
                    ProgressView()
                } else if !subscription.isPremium {
                    PremiumLockedView(icon: "rectangle.stack", title: "Build Your Own Sequences", message: lockedMessage)
                } else if viewModel.allGroups.isEmpty {
                    ContentUnavailableView {
                        Label("No Sequences Yet", systemImage: "rectangle.stack")
                    } description: {
                        Text("Create your first sequence, or a group to organize them.")
                    } actions: {
                        Button {
                            groupForNewSequence = Self.defaultGroup
                        } label: {
                            Label("Create Sequence", systemImage: "plus")
                                .font(.yogaHeadline())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.yogaPrimary)

                        Button("New Group") {
                            showingNewGroup = true
                        }
                        .tint(Color.yogaPrimary)
                    }
                } else {
                    sequencesView
                }
            }
            .navigationTitle("My Sequences")
            .toolbar {
                if subscription.isPremium {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            withAnimation(.snappy) { showsList.toggle() }
                        } label: {
                            Image(systemName: showsList ? "square.grid.2x2" : "list.bullet")
                        }
                        .accessibilityLabel(showsList ? "Show as Shelves" : "Show as List")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showingNewGroup = true
                        } label: {
                            Image(systemName: "folder.badge.plus")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            groupForNewSequence = Self.defaultGroup
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Create Sequence")
                    }
                }
            }
            .alert("New Group", isPresented: $showingNewGroup) {
                TextField("Group Name", text: $newGroupName)
                Button("Cancel", role: .cancel) {
                    newGroupName = ""
                }
                Button("Create") {
                    if !newGroupName.isEmpty {
                        viewModel.addGroup(newGroupName)
                    }
                    newGroupName = ""
                }
            } message: {
                Text("Enter a name for the new group")
            }
            .sheet(item: $groupForNewSequence) { groupName in
                NewSequenceOptionsView(
                    viewModel: viewModel,
                    poses: poses,
                    groupName: groupName,
                    communityViewModel: communityViewModel
                )
            }
            .sheet(item: $sequenceToEdit) { sequence in
                SequenceEditorView(
                    viewModel: viewModel,
                    poses: poses,
                    communityViewModel: communityViewModel,
                    sequence: sequence,
                    isNew: false
                )
            }
            .fullScreenCover(item: $sequenceToPractice) { sequence in
                PracticeView(sequence: sequence, poses: poses)
            }
            .confirmationDialog(
                "Delete the group \u{201C}\(groupToDelete ?? "")\u{201D}?",
                isPresented: Binding(get: { groupToDelete != nil }, set: { if !$0 { groupToDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete Group", role: .destructive) {
                    if let groupToDelete { viewModel.deleteGroup(groupToDelete) }
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                if let sequence = sequenceToShare {
                    ShareSequenceView(sequence: sequence, communityViewModel: communityViewModel) {
                        showingShareSheet = false
                    }
                }
            }
        }
    }
}

// MARK: - Sequences

extension SequenceListView {
    private var posesById: [String: Pose] {
        Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func sequences(in group: String) -> [YogaSequence] {
        viewModel.regularSequences.filter { $0.group == group }.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func style(of group: String) -> SequenceGroupStyle {
        SequenceGroupStyle(group: group, groups: viewModel.allGroups)
    }

    /// The sequence worked on last, at the top, then each group as a shelf to swipe through, or as a list
    private var sequencesView: some View {
        let posesById = posesById
        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Your own flows, ready to practice. Hold one for more.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)

                if let latest = viewModel.regularSequences.max(by: { $0.updatedAt < $1.updatedAt }) {
                    latestCard(latest, posesById: posesById)
                        .padding(.horizontal)
                }

                ForEach(viewModel.allGroups, id: \.self) { group in
                    VStack(alignment: .leading, spacing: 12) {
                        groupHeader(group)
                        if showsList {
                            groupList(group, posesById: posesById)
                        } else {
                            shelf(group, posesById: posesById)
                        }
                    }
                }
            }
            .padding(.vertical)
        }
        .background(Color.yogaSurface)
    }

    /// The last sequence changed, large, with Practice right there
    private func latestCard(_ sequence: YogaSequence, posesById: [String: Pose]) -> some View {
        let style = style(of: sequence.group)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Pick Up Where You Left Off")
                .font(.yogaHeadline())
                .accessibilityAddTraits(.isHeader)

            Button {
                sequenceToEdit = sequence
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    SequenceCover(sequence: sequence, posesById: posesById, style: style)
                        .frame(height: 210)
                        .overlay(alignment: .topLeading) {
                            HStack(spacing: 6) {
                                Label(sequence.group, systemImage: style.symbol)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(style.color)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(.regularMaterial, in: Capsule())
                                if let duration = sequence.durationLabel {
                                    SequenceDurationBadge(text: duration)
                                }
                            }
                            .padding(12)
                        }
                        .overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sequence.displayName)
                                    .font(.yogaTitle(26))
                                    .lineLimit(2)
                                if !sequence.description.isEmpty {
                                    Text(sequence.description)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .opacity(0.9)
                                }
                            }
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                            .padding(16)
                        }

                    HStack(spacing: 10) {
                        PoseBubbles(sequence: sequence, posesById: posesById, size: 30)
                        Text(sequence.totalPoseCount == 1 ? "1 pose" : "\(sequence.totalPoseCount) poses")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        // Room for the Practice button
                        Spacer(minLength: 120)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.yogaCardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
                .yogaCardShadow()
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityLabel("\(sequence.displayName), \(sequence.sizeSummary)")
            .accessibilityHint("Opens it to edit")
            .overlay(alignment: .bottomTrailing) {
                if sequence.totalPoseCount > 0 {
                    Button {
                        sequenceToPractice = sequence
                    } label: {
                        Label("Practice", systemImage: "play.fill")
                            .font(.yogaHeadline(15))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(style.color.gradient, in: Capsule())
                            .shadow(color: style.color.opacity(0.4), radius: 6, y: 3)
                    }
                    .buttonStyle(PressableCardStyle())
                    .padding(12)
                }
            }
            .contextMenu { menu(for: sequence) }
        }
    }

    private func groupHeader(_ group: String) -> some View {
        let style = style(of: group)
        let count = sequences(in: group).count
        return HStack(spacing: 10) {
            Image(systemName: style.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(style.color)
                .frame(width: 32, height: 32)
                .background(style.color.opacity(0.15), in: Circle())
            Text(group)
                .font(.yogaTitle(20))
                .lineLimit(1)
            Text("\(count)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Menu {
                Button("New Sequence", systemImage: "plus") { groupForNewSequence = group }
                // A group with sequences in it stays while they're there
                if count == 0 {
                    Button("Delete Group", systemImage: "trash", role: .destructive) { groupToDelete = group }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("\(group) options")
        }
        .padding(.horizontal)
        .accessibilityAddTraits(.isHeader)
    }

    /// A group's sequences side by side, newest first, then a card for a new one
    private func shelf(_ group: String, posesById: [String: Pose]) -> some View {
        let style = style(of: group)
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(sequences(in: group)) { sequence in
                    Button {
                        sequenceToEdit = sequence
                    } label: {
                        SequenceShelfCard(sequence: sequence, style: style, posesById: posesById)
                    }
                    .buttonStyle(PressableCardStyle())
                    .overlay(alignment: .topTrailing) {
                        playButton(sequence, color: style.color).padding(10)
                    }
                    .contextMenu { menu(for: sequence) }
                }

                Button {
                    groupForNewSequence = group
                } label: {
                    NewSequenceCard(color: style.color)
                }
                .buttonStyle(PressableCardStyle())
            }
            .padding(.horizontal)
            .padding(.bottom, 10)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }

    /// A group's sequences one under another, newest first, then a row for a new one
    private func groupList(_ group: String, posesById: [String: Pose]) -> some View {
        let style = style(of: group)
        let groupSequences = sequences(in: group)
        return VStack(spacing: 0) {
            ForEach(groupSequences) { sequence in
                Button {
                    sequenceToEdit = sequence
                } label: {
                    HStack(spacing: 12) {
                        SequenceCover(sequence: sequence, posesById: posesById, style: style, fade: 0.4)
                            .frame(width: 76, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sequence.displayName)
                                .font(.yogaHeadline(16))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            Text([sequence.durationLabel, sequence.sizeSummary].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        // Room for the play button
                        Spacer(minLength: 44)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .trailing) {
                    playButton(sequence, color: style.color).padding(.trailing, 12)
                }
                .contextMenu { menu(for: sequence) }

                Divider().padding(.leading, 100)
            }

            Button {
                groupForNewSequence = group
            } label: {
                Label("New Sequence", systemImage: "plus.circle.fill")
                    .font(.yogaHeadline(15))
                    .foregroundStyle(style.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .padding(.horizontal)
    }

    @ViewBuilder
    private func playButton(_ sequence: YogaSequence, color: Color) -> some View {
        if sequence.totalPoseCount > 0 {
            Button {
                sequenceToPractice = sequence
            } label: {
                Image(systemName: "play.fill")
                    .font(.footnote)
                    .foregroundStyle(color)
                    .frame(width: 34, height: 34)
                    .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityLabel("Practice \(sequence.displayName)")
        }
    }

    @ViewBuilder
    private func menu(for sequence: YogaSequence) -> some View {
        Button("Edit", systemImage: "pencil") { sequenceToEdit = sequence }
        if sequence.totalPoseCount > 0 {
            Button("Practice", systemImage: "play.fill") { sequenceToPractice = sequence }
        }
        Button("Share to Community", systemImage: "square.and.arrow.up") {
            sequenceToShare = sequence
            showingShareSheet = true
        }
        Divider()
        Button("Copy to New", systemImage: "doc.on.doc") { viewModel.duplicateSequence(sequence) }
        Button("Save as Template", systemImage: "bookmark") { viewModel.saveAsTemplate(sequence) }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { viewModel.deleteSequence(sequence) }
    }
}

/// One of the user's sequences on its group's shelf: a cover photo fading into the group's color with the name on it,
/// then its first poses as little circles
struct SequenceShelfCard: View {
    let sequence: YogaSequence
    let style: SequenceGroupStyle
    let posesById: [String: Pose]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SequenceCover(sequence: sequence, posesById: posesById, style: style)
                .frame(height: 136)
                .overlay(alignment: .topLeading) {
                    if let duration = sequence.durationLabel {
                        SequenceDurationBadge(text: duration).padding(10)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    Text(sequence.displayName)
                        .font(.yogaHeadline(18))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                        .padding(12)
                }

            HStack(spacing: 8) {
                PoseBubbles(sequence: sequence, posesById: posesById, size: 26, shown: 3)
                Spacer(minLength: 0)
                Text(sequence.totalPoseCount == 1 ? "1 pose" : "\(sequence.totalPoseCount) poses")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: SequenceShelfCard.width)
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .yogaCardShadow()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(sequence.displayName), \(sequence.durationLabel.map { "\($0), " } ?? "")\(sequence.sizeSummary)")
    }

    static let width: CGFloat = 208
}

/// The last card on a group's shelf, for starting another sequence there
private struct NewSequenceCard: View {
    let color: Color

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 52, height: 52)
                .background(color.opacity(0.14), in: Circle())
            Text("New Sequence")
                .font(.yogaHeadline(15))
                .foregroundStyle(color)
        }
        .frame(width: 150, height: 184)
        .background(color.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(color.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        )
    }
}

/// How long a sequence takes, on its photo
struct SequenceDurationBadge: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "clock.fill")
            .font(.caption.weight(.bold))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
    }
}

#Preview {
    SequenceListView(viewModel: SequenceViewModel(), poses: MockPoseData.poses, communityViewModel: CommunityViewModel())
}
