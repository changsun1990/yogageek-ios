//
//  TemplateDetailView.swift
//  test_yoga_ios
//

import SwiftUI

/// A template's poses, section by section, with practicing it and saving a copy to change along the bottom; also a
/// sequence made from templates for a search in Explore (SearchSequence)
struct TemplateDetailView: View {
    let template: SequenceTemplate
    let poses: [Pose]
    var sequenceViewModel: SequenceViewModel
    var communityViewModel: CommunityViewModel?
    var onShowMySequences: () -> Void = {}
    /// Shown under the template's numbers, such as a search sequence's lengths
    var accessory: AnyView?

    @Environment(\.account) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var library = TemplateLibrary.shared
    @State private var cover: Cover?
    @State private var premiumAction: PremiumAction?
    @State private var showingSaved = false
    @State private var watching = false
    /// An admin deleted it, so the page closes once the editor does
    @State private var wasDeleted = false

    /// The template with an admin's latest changes
    private var current: SequenceTemplate {
        library.templates.first { $0.id == template.id } ?? template
    }

    /// Made for a search rather than one of the templates, so not for an admin to change
    private var isSearchSequence: Bool { template.id == SearchSequence.id }

    /// Practicing the template, editing a copy of it before saving, or an admin changing it for everyone
    private enum Cover: Identifiable {
        case practice(YogaSequence)
        case edit(YogaSequence)
        case editTemplate

        var id: String {
            switch self {
            case .practice(let sequence): "practice-\(sequence.id)"
            case .edit(let sequence): "edit-\(sequence.id)"
            case .editTemplate: "edit-template"
            }
        }
    }

    var body: some View {
        let posesById = Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let style = current.goalStyle

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                TemplateCollage(template: current, posesById: posesById, photoHeight: 128)
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if WatchFlowView.canWatch(sequenceSections) {
                            WatchFlowButton { watching = true }
                                .padding(12)
                        }
                    }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(current.goal, systemImage: style.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(style.color)
                        Spacer()
                        // Only admins see one in review
                        if !current.published && !isSearchSequence {
                            NotPublishedBadge()
                        }
                    }
                    Text(current.name)
                        .font(.yogaTitle(28))
                    Text(current.description)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    stat(value: "\(current.minutes) min", label: "About", systemImage: "clock")
                    stat(value: "\(current.poseIds.count)", label: "Poses", systemImage: "figure.yoga")
                    stat(value: current.level, label: "Level", systemImage: "chart.bar")
                }

                if let accessory {
                    accessory
                }

                ForEach(Array(current.sections.enumerated()), id: \.offset) { index, section in
                    sectionView(section, startingNumber: poseNumber(before: index), posesById: posesById, color: style.color)
                }

                if let timingNote {
                    Text(timingNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding()
        }
        .background(Color.yogaSurface)
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Pose.self) { pose in
            PoseDetailView(pose: pose, poses: poses, sequenceViewModel: sequenceViewModel, onShowMySequences: onShowMySequences)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actions
        }
        .toolbar {
            if library.canEdit && !isSearchSequence {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { cover = .editTemplate }
                }
            }
        }
        .sheet(isPresented: $watching) {
            WatchFlowView(id: current.id, name: current.name, sections: sequenceSections)
        }
        .fullScreenCover(item: $cover, onDismiss: {
            if wasDeleted { dismiss() }
        }) { cover in
            switch cover {
            case .practice(let sequence):
                PracticeView(sequence: sequence, poses: poses)
            case .edit(let sequence):
                SequenceEditorView(
                    viewModel: sequenceViewModel,
                    poses: poses,
                    communityViewModel: communityViewModel,
                    sequence: sequence,
                    isNew: true,
                    onSave: { showingSaved = true }
                )
            case .editTemplate:
                TemplateEditorView(template: current, poses: poses, onDelete: { wasDeleted = true })
            }
        }
        .paywallSheet(for: $premiumAction)
        .alert("Saved to My Sequences", isPresented: $showingSaved) {
            Button("View My Sequences", action: onShowMySequences)
            Button("OK", role: .cancel) {}
        } message: {
            Text("It's yours to change: adjust the poses, set hold times or add your own cues.")
        }
    }

    /// The template's sections as a sequence has them, for the demo
    private var sequenceSections: [YogaSection] { current.makeSequence().sections }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                requirePremium { cover = .practice(current.makeSequence()) }
            } label: {
                Label("Practice", systemImage: "play.fill")
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(Color.yogaPrimary)
                    .background(Color.yogaCardBackground, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.yogaPrimary.opacity(0.5), lineWidth: 1.5))
            }

            Button {
                requirePremium { cover = .edit(current.makeSequence()) }
            } label: {
                Label(isSearchSequence ? "Use Sequence" : "Use Template", systemImage: "square.and.pencil")
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.white)
                    .background(Color.yogaPrimary.gradient, in: Capsule())
                    .shadow(color: Color.yogaPrimary.opacity(0.35), radius: 8, y: 3)
            }
        }
        .buttonStyle(PressableCardStyle())
        .padding(.horizontal)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background {
            LinearGradient(
                stops: [.init(color: Color.yogaSurface.opacity(0), location: 0), .init(color: Color.yogaSurface, location: 0.35)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    /// A guest signs in first; after subscribing, what they tapped goes ahead
    private func requirePremium(_ perform: @escaping () -> Void) {
        account.require {
            if SubscriptionService.shared.isPremium {
                perform()
            } else {
                premiumAction = PremiumAction(perform: perform)
            }
        }
    }

    private func stat(value: String, label: String, systemImage: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.yogaPrimary)
            Text(value)
                .font(.yogaHeadline(16))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// How sections without hold times are paced
    private var timingNote: String? {
        let timed = current.sections.filter(\.isTimed).count
        if timed == current.sections.count { return nil }
        if timed == 0 {
            return "No hold times are set: each section gets a share of the \(current.minutes) minutes, so move through its poses at your own pace."
        }
        return "Sections without hold times get a share of the \(current.minutes) minutes, so move through their poses at your own pace."
    }

    private func poseNumber(before sectionIndex: Int) -> Int {
        current.sections.prefix(sectionIndex).reduce(0) { $0 + $1.poseIds.count }
    }

    private func sectionView(_ section: SequenceTemplate.Section, startingNumber: Int, posesById: [String: Pose], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(section.name)
                    .font(.yogaHeadline(18))
                if section.rounds > 1 {
                    Label("\(section.rounds) rounds\(section.switchSides ? ", switching sides" : "")", systemImage: "repeat")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                }
                Spacer()
                if section.seconds > 0 {
                    Text("about \(Self.duration(section.seconds))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(Array(section.poses.enumerated()), id: \.offset) { offset, entry in
                    if offset > 0 {
                        Divider().padding(.leading, 12 + 26 + 12 + SequencePosePhoto.size.width + 12)
                    }
                    poseRow(number: startingNumber + offset + 1, entry: entry, pose: posesById[entry.poseId], color: color,
                            switchSides: section.rounds > 1 && section.switchSides)
                }
            }
            .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    @ViewBuilder
    private func poseRow(number: Int, entry: PoseEntry, pose: Pose?, color: Color, switchSides: Bool) -> some View {
        let row = HStack(spacing: 12) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(color)
                .frame(width: 26, height: 26)
                .background(color.opacity(0.14), in: Circle())

            SequencePosePhoto(pose: pose, mirrored: entry.mirrored)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(pose == nil && entry.customName == nil ? "Pose unavailable" : entry.displayName(for: pose))
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.primary)
                        .multilineTextAlignment(.leading)
                    if entry.reps > 1 {
                        Text("×\(entry.reps)\(entry.side?.worksBoth == true ? " each side" : "")")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(color)
                            .accessibilityLabel("\(entry.reps) times\(entry.side?.worksBoth == true ? " on each side" : "")")
                    }
                }
                if let sides = entry.sides(round: 1, switchSides: switchSides, oneSided: pose?.oneSided == true) {
                    SideBadge(sides: sides, switchSides: switchSides)
                        .padding(.vertical, 1)
                }
                let sanskrit = entry.displaySanskrit(for: pose)
                if !sanskrit.isEmpty {
                    Text(sanskrit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .italic()
                }
                if let duration = entry.duration {
                    Label(Self.duration(duration), systemImage: "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if pose != nil {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())

        if let pose {
            NavigationLink(value: pose) { row }
                .buttonStyle(.plain)
        } else {
            row
        }
    }

    /// "2 min" or "2 min 30 sec"
    private static func duration(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        if minutes == 0 { return "\(rest) sec" }
        return rest == 0 ? "\(minutes) min" : "\(minutes) min \(rest) sec"
    }
}
