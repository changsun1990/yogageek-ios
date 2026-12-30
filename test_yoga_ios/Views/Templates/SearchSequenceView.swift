//
//  SearchSequenceView.swift
//  test_yoga_ios
//

import SwiftUI

/// Where Explore's "Make a sequence" goes: the search it's for
struct SearchSequenceRoute: Hashable {
    let query: String
}

/// The sequence made from YogaGeek's templates for a search, or with a pose, as a template's page, with the lengths it
/// can come out at
struct SearchSequenceView: View {
    var query = ""
    /// The pose it's made with, from the pose's page, in place of a search
    var pose: Pose?
    let poses: [Pose]
    var sequenceViewModel: SequenceViewModel
    var onShowMySequences: () -> Void = {}

    @State private var library = TemplateLibrary.shared
    /// The length chosen, or none for as long as the template that fits best, 5 to 20 minutes
    @State private var asked: Int?

    var body: some View {
        if let template = make(asked) {
            TemplateDetailView(
                template: template,
                poses: poses,
                sequenceViewModel: sequenceViewModel,
                onShowMySequences: onShowMySequences,
                accessory: AnyView(lengthPicker(current: template.minutes))
            )
            // A new length is a new sequence
            .id("\(pose?.id ?? query)-\(template.minutes)")
        } else {
            ContentUnavailableView(
                pose == nil ? "No Sequence for This Search Yet" : "No Sequence with This Pose Yet",
                systemImage: "square.grid.2x2",
                description: Text("None of YogaGeek's templates has \(pose == nil ? "these poses" : "this pose") yet.")
            )
        }
    }

    /// The sequence of about `minutes`, or as long as the template that fits best (5 to 20 minutes)
    private func make(_ minutes: Int?) -> SequenceTemplate? {
        if let pose {
            return SearchSequence.make(with: pose, templates: library.templates, minutes: minutes)
        }
        return SearchSequence.make(for: query, poses: poses, templates: library.templates, minutes: minutes)
    }

    /// The lengths, each once; choosing one makes the sequence again
    @ViewBuilder
    private func lengthPicker(current: Int) -> some View {
        let lengths = SearchSequence.lengths { make($0) }
        if lengths.count > 1 {
            HStack(spacing: 8) {
                Text("Length")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                // Up to seven lengths, more than fit across a phone
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(lengths, id: \.minutes) { length in
                            let selected = length.minutes == current
                            Button {
                                asked = length.asked
                            } label: {
                                Text("\(length.minutes) min")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .background(selected ? Color.yogaPrimary : Color.gray.opacity(0.15), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }
}

/// The way into a sequence made from templates, for a search in Explore or with a pose on its page
struct MakeSequenceCard: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.grid.2x2")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.yogaPrimary)
                .frame(width: 38, height: 38)
                .background(Color.yogaCardBackground, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.yogaPrimary)
        }
        .padding(12)
        .background(Color.yogaPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
