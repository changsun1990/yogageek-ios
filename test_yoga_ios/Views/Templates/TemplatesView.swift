//
//  TemplatesView.swift
//  test_yoga_ios
//

import SwiftUI

/// YogaGeek's ready-made sequences, a shelf for each goal: all of them for anyone signed in, and the free goal's for
/// guests, with the others to sign up for, as on the website. Practicing one or making it your own is part of
/// Premium, as with your own sequences
struct TemplatesView: View {
    let poses: [Pose]
    var sequenceViewModel: SequenceViewModel
    var communityViewModel: CommunityViewModel?
    var onShowMySequences: () -> Void = {}

    @Environment(\.account) private var account
    @State private var library = TemplateLibrary.shared
    /// The length chosen at the top, or nil for any
    @State private var minutes: Int?
    /// An admin making a new template
    @State private var creatingTemplate = false
    /// Each goal as a list rather than a shelf, to find one without swiping
    @AppStorage("templatesAsList") private var showsList = false

    var body: some View {
        let posesById = Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Short sequences for every goal. Practice one as it is, or make it your own.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal)

                        lengthChips
                    }

                    if !library.hasLoaded {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else if library.templates.isEmpty {
                        ContentUnavailableView {
                            Label("Templates Didn't Load", systemImage: "wifi.slash")
                        } description: {
                            Text("Check your connection and try again.")
                        } actions: {
                            Button("Try Again") {
                                Task { await library.load() }
                            }
                            .tint(Color.yogaPrimary)
                        }
                    } else {
                        ForEach(shownGoals, id: \.self) { goal in
                            let templates = library.templates.filter { $0.goal == goal && (minutes == nil || $0.minutes == minutes) }
                            if !templates.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    goalHeader(goal, count: templates.count)
                                    if showsList {
                                        goalList(templates, posesById: posesById)
                                    } else {
                                        shelf(templates, posesById: posesById)
                                    }
                                }
                            }
                        }
                        let others = library.goals.filter { $0 != SequenceTemplate.freeGoal }
                        if !account.isSignedIn && !others.isEmpty {
                            moreTemplates(others)
                        }
                    }
                }
                .padding(.vertical)
            }
            .background(Color.yogaSurface)
            .navigationTitle("Templates")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.snappy) { showsList.toggle() }
                    } label: {
                        Image(systemName: showsList ? "square.grid.2x2" : "list.bullet")
                    }
                    .accessibilityLabel(showsList ? "Show as Shelves" : "Show as List")
                }
                if library.canEdit {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New Template", systemImage: "plus") { creatingTemplate = true }
                    }
                }
            }
            .fullScreenCover(isPresented: $creatingTemplate) {
                TemplateEditorView(template: nil, poses: poses)
            }
            .navigationDestination(for: SequenceTemplate.self) { template in
                TemplateDetailView(
                    template: template,
                    poses: poses,
                    sequenceViewModel: sequenceViewModel,
                    communityViewModel: communityViewModel,
                    onShowMySequences: onShowMySequences
                )
            }
            .task {
                await library.load()
            }
        }
    }

    /// Every goal for someone signed in; the free goal for a guest
    private var shownGoals: [String] {
        account.isSignedIn ? library.goals : library.goals.filter { $0 == SequenceTemplate.freeGoal }
    }

    /// Each length the templates shown come in, shortest first, as on the website
    private var lengths: [Int] {
        Set(library.templates.filter { shownGoals.contains($0.goal) }.map(\.minutes)).sorted()
    }

    private var lengthChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Any length", isSelected: minutes == nil) { minutes = nil }
                ForEach(lengths, id: \.self) { length in
                    chip("\(length) min", isSelected: minutes == length) { minutes = length }
                }
            }
            .padding(.horizontal)
        }
        .sensoryFeedback(.selection, trigger: minutes)
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Text(title)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? AnyShapeStyle(Color.yogaPrimary.gradient) : AnyShapeStyle(Color.yogaCardBackground), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Under the free goal's templates for a guest: the other goals, which a free account opens
    private func moreTemplates(_ goals: [String]) -> some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                ForEach(goals, id: \.self) { goal in
                    let style = TemplateGoalStyle(goal: goal)
                    Label {
                        Text(goal)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: style.symbol)
                            .foregroundStyle(style.color)
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(Color.yogaCardBackground, in: Capsule())
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("Every goal, free with an account")
                    .font(.yogaTitle(20))
                Text("Create a free account to see all the templates and watch their demos. Practicing them and making them your own are part of Premium, and your first month is free.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                Button("Create a free account") { account.openSignIn(.signUp) }
                    .buttonStyle(PillButtonStyle(prominent: true))
                Button("Sign in") { account.openSignIn(.signIn) }
                    .buttonStyle(PillButtonStyle(prominent: false))
            }
        }
        .padding(20)
        .background(Color.yogaPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal)
    }

    private func goalHeader(_ goal: String, count: Int) -> some View {
        let style = TemplateGoalStyle(goal: goal)
        return HStack(spacing: 10) {
            Image(systemName: style.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(style.color)
                .frame(width: 32, height: 32)
                .background(style.color.opacity(0.15), in: Circle())
            Text(goal)
                .font(.yogaTitle(20))
            Spacer()
            Text("\(count)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func shelf(_ templates: [SequenceTemplate], posesById: [String: Pose]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(templates) { template in
                    NavigationLink(value: template) {
                        TemplateCard(template: template, posesById: posesById)
                    }
                    .buttonStyle(PressableCardStyle())
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 10)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }

    /// A goal's templates one under another, each with a small version of its fanned photos
    private func goalList(_ templates: [SequenceTemplate], posesById: [String: Pose]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(templates.enumerated()), id: \.element.id) { index, template in
                if index > 0 {
                    Divider().padding(.leading, 104)
                }
                NavigationLink(value: template) {
                    HStack(spacing: 12) {
                        TemplateCollage(template: template, posesById: posesById, photoHeight: 38)
                            .frame(width: 80, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(template.name)
                                .font(.yogaHeadline(16))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            Text("\(template.minutes) min · \(template.poseIds.count) poses · \(template.level)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if !template.published {
                            NotPublishedBadge()
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .padding(.horizontal)
    }
}

// MARK: - Card

/// A template on its goal's shelf: three of its poses fanned out over the goal's color, then its name
struct TemplateCard: View {
    let template: SequenceTemplate
    let posesById: [String: Pose]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TemplateCollage(template: template, posesById: posesById, photoHeight: 92)
                .frame(height: 132)
                .overlay(alignment: .topLeading) {
                    TemplateMinutesBadge(minutes: template.minutes)
                        .padding(10)
                }
                .overlay(alignment: .topTrailing) {
                    if !template.published {
                        NotPublishedBadge()
                            .padding(10)
                    }
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(template.name)
                    .font(.yogaHeadline())
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                Text("\(template.poseIds.count) poses · \(template.level)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(width: 228)
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .yogaCardShadow()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(template.name), \(template.minutes) minutes, \(template.poseIds.count) poses, \(template.level)\(template.published ? "" : ", not published")")
    }
}

/// On a template only admins see yet, until one publishes it
struct NotPublishedBadge: View {
    var body: some View {
        Label("Not published", systemImage: "eye.slash")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.regularMaterial, in: Capsule())
    }
}

struct TemplateMinutesBadge: View {
    let minutes: Int

    var body: some View {
        Label("\(minutes) min", systemImage: "clock.fill")
            .font(.caption.weight(.bold))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
    }
}

/// Three of the template's poses fanned out over a wash of its goal's color, with the goal's symbol in the corner
struct TemplateCollage: View {
    let template: SequenceTemplate
    let posesById: [String: Pose]
    var photoHeight: CGFloat

    var body: some View {
        let style = template.goalStyle
        PoseCollage(poseIds: template.poseIds, posesById: posesById, color: style.color, symbol: style.symbol, photoHeight: photoHeight)
    }
}
