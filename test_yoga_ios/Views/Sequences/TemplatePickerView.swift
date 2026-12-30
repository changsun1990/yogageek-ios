//
//  TemplatePickerView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 2/9/26.
//

import SwiftUI

struct TemplatePickerView: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: SequenceViewModel
    let poses: [Pose]
    var groupName: String = "My Sequences"
    var communityViewModel: CommunityViewModel?
    var onSave: (() -> Void)?

    @State private var library = TemplateLibrary.shared
    /// The new sequence started from the chosen template, being edited before it's saved
    @State private var newSequence: YogaSequence?

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.templates.isEmpty && library.templates.isEmpty {
                    if library.hasLoaded {
                        ContentUnavailableView(
                            "No Templates Yet",
                            systemImage: "bookmark",
                            description: Text("Save a sequence as a template to use it here.")
                        )
                    } else {
                        ProgressView()
                    }
                } else {
                    List {
                        // Their own templates first, then YogaGeek's by goal, as in the Templates tab
                        if !viewModel.templates.isEmpty {
                            Section("Your Templates") {
                                ForEach(viewModel.templates) { template in
                                    Button {
                                        newSequence = viewModel.createFromTemplate(template, inGroup: groupName)
                                    } label: {
                                        SequenceCardView(sequence: template)
                                    }
                                    .buttonStyle(.plain)
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            viewModel.deleteSequence(template)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }

                        ForEach(library.goals, id: \.self) { goal in
                            Section(goal) {
                                ForEach(library.templates.filter { $0.goal == goal }) { template in
                                    Button {
                                        newSequence = template.makeSequence(group: groupName)
                                    } label: {
                                        TemplateRow(template: template)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Choose Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                await library.load()
            }
            .fullScreenCover(item: $newSequence) { sequence in
                SequenceEditorView(
                    viewModel: viewModel,
                    poses: poses,
                    communityViewModel: communityViewModel,
                    sequence: sequence,
                    isNew: true,
                    onSave: {
                        onSave?()
                        dismiss()
                    }
                )
            }
        }
    }
}

/// One of YogaGeek's templates in a list: its goal's symbol, its name, and how long it takes
private struct TemplateRow: View {
    let template: SequenceTemplate

    var body: some View {
        let style = template.goalStyle
        HStack(spacing: 12) {
            Image(systemName: style.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(style.color)
                .frame(width: 36, height: 36)
                .background(style.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(template.name)
                    .font(.yogaHeadline(16))
                Text("\(template.minutes) min · \(template.poseIds.count) poses · \(template.level)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

#Preview {
    TemplatePickerView(viewModel: SequenceViewModel(), poses: MockPoseData.poses)
}
