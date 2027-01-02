//
//  TemplateEditorView.swift
//  test_yoga_ios
//

import SwiftUI

/// Where one of YogaGeek's admins changes a template, or makes a new one; saving changes it for everyone.
/// Its sections and poses are edited as in a sequence: rename, time, repeat or flip a pose, or repeat a section.
/// Sections without a time of their own share the template's minutes.
struct TemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss
    /// The template being changed, or nil for a new one
    let template: SequenceTemplate?
    let poses: [Pose]
    /// After the template is deleted
    var onDelete: () -> Void = {}

    @State private var library = TemplateLibrary.shared
    @State private var draft: Draft
    @State private var goalChoice: String
    @State private var newGoal = ""
    /// The section poses are being added to
    @State private var addingToSection: String?
    @State private var selectedPoseForDetail: Pose?
    /// The pose being dragged, which can go to any section
    @State private var draggingPoseId: String?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmingDelete = false
    @State private var confirmingDiscard = false
    private let original: Draft

    /// The choice in Goal that makes a new one
    private static let newGoalTag = "\u{0}new"

    struct Draft: Equatable {
        var name: String
        var description: String
        var goal: String
        var minutes: Int
        var level: String
        var sections: [YogaSection]
        var published: Bool
    }

    init(template: SequenceTemplate?, poses: [Pose], onDelete: @escaping () -> Void = {}) {
        self.template = template
        self.poses = poses
        self.onDelete = onDelete
        let goal = template?.goal ?? TemplateLibrary.shared.goals.first ?? ""
        let draft = Draft(
            name: template?.name ?? "",
            description: template?.description ?? "",
            goal: goal,
            minutes: template?.minutes ?? 10,
            level: template?.level ?? "All levels",
            sections: template?.sections.map { section in
                YogaSection(name: section.name, poses: section.poses, sectionDuration: section.sectionDuration, repetitions: section.repetitions,
                            switchSides: section.switchSides)
            } ?? [YogaSection(name: "Warm Up")],
            published: template?.published ?? false
        )
        original = draft
        _draft = State(initialValue: draft)
        _goalChoice = State(initialValue: goal.isEmpty ? Self.newGoalTag : goal)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    infoCard
                    detailsCard
                    sectionsView
                    if template != nil {
                        deleteButton
                    }
                }
                .padding()
            }
            .yogaScreenBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(template == nil ? "New Template" : "Edit Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if currentDraft != original {
                            confirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save", action: save)
                            .fontWeight(.semibold)
                            .disabled(missing != nil || (template != nil && currentDraft == original))
                    }
                }
            }
            .interactiveDismissDisabled(currentDraft != original || isSaving)
            .sheet(isPresented: Binding(get: { addingToSection != nil }, set: { if !$0 { addingToSection = nil } })) {
                PosePickerView(
                    poses: poses,
                    place: draft.sections.firstIndex { $0.id == addingToSection }.map { PoseSuggestions.Place(sections: draft.sections, index: $0) },
                    onSelect: { pose, name, sanskrit in addPose(pose, name: name, sanskrit: sanskrit) },
                    allowMultiSelect: true,
                    onSelectMultiple: { $0.forEach { addPose($0) } },
                    allowsCustomPoses: false
                )
            }
            .sheet(item: $selectedPoseForDetail) { pose in
                PoseDetailSheet(pose: pose) { _, _ in
                    selectedPoseForDetail = nil
                }
            }
            .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .confirmationDialog("Delete “\(template?.name ?? "")” for everyone?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Template", role: .destructive, action: delete)
                Button("Cancel", role: .cancel) {}
            }
            .alert("Couldn't Save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - Name, goal, length and level

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Template Name", text: $draft.name)
                .font(.title2)
                .fontWeight(.bold)

            TextField("Description", text: $draft.description, axis: .vertical)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2...6)
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                LabeledContent("Goal") {
                    Picker("Goal", selection: $goalChoice) {
                        ForEach(goalOptions, id: \.self) { goal in
                            Text(goal).tag(goal)
                        }
                        Text("New Goal…").tag(Self.newGoalTag)
                    }
                    .labelsHidden()
                }
                .padding(.vertical, 6)

                if goalChoice == Self.newGoalTag {
                    TextField("New goal, such as Office Break", text: $newGoal)
                        .padding(10)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.bottom, 8)
                }

                Divider()

                Stepper(value: $draft.minutes, in: 5...60, step: 5) {
                    LabeledContent("Length", value: "\(draft.minutes) min")
                }
                .padding(.vertical, 10)

                Divider()

                LabeledContent("Level") {
                    Picker("Level", selection: $draft.level) {
                        ForEach(levelOptions, id: \.self) { level in
                            Text(level).tag(level)
                        }
                    }
                    .labelsHidden()
                }
                .padding(.vertical, 6)

                Divider()

                Toggle("Published", isOn: $draft.published)
                    .tint(Color.yogaPrimary)
                    .padding(.vertical, 6)
            }
            .padding(.horizontal)
            .padding(.vertical, 4)
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text("Until it's published, only YogaGeek's admins see it. The Templates tab groups templates by goal, shortest first, and its length filter shows each length the templates come in. Sections without a time of their own share the length by their number of poses.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    /// The goals templates already have, and this one's
    private var goalOptions: [String] {
        var goals = library.goals
        if !original.goal.isEmpty, !goals.contains(original.goal) {
            goals.append(original.goal)
        }
        return goals
    }

    private var levelOptions: [String] {
        SequenceTemplate.levels.contains(draft.level) ? SequenceTemplate.levels : SequenceTemplate.levels + [draft.level]
    }

    // MARK: - Sections

    private var sectionsView: some View {
        let seconds = SequenceTemplate.sectionSeconds(for: draft.sections, minutes: draft.minutes)
        return VStack(spacing: 16) {
            ForEach($draft.sections) { $section in
                let id = section.id
                let index = draft.sections.firstIndex { $0.id == id } ?? 0
                VStack(alignment: .leading, spacing: 6) {
                    SectionEditorView(
                        section: $section,
                        poses: poses,
                        // A section without a time of its own practices its share of the minutes, each round alike
                        roundSeconds: section.isTimed || seconds[index] == 0 ? nil : seconds[index] / section.rounds,
                        onDelete: {
                            withAnimation { draft.sections.removeAll { $0.id == id } }
                        },
                        onAddPose: { addingToSection = id },
                        onPoseTap: { selectedPoseForDetail = $0 },
                        onMoveUp: index > 0 ? { moveSection(id, by: -1) } : nil,
                        onMoveDown: index < draft.sections.count - 1 ? { moveSection(id, by: 1) } : nil,
                        otherSections: draft.sections.filter { $0.id != id },
                        onCopyPoses: { entries, target in
                            draft.sections.copyPoses(entries, to: target)
                        },
                        onMovePoses: { entries, target in
                            draft.sections.movePoses(entries, from: id, to: target)
                        },
                        draggingPoseId: $draggingPoseId,
                        onDropPose: { poseId, target in
                            draft.sections.movePose(poseId, onto: target, in: id)
                        }
                    )

                    if let note = sectionNote(section, seconds: seconds[index]) {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                }
            }

            Button {
                withAnimation {
                    draft.sections.append(YogaSection())
                }
            } label: {
                Label("Add Section", systemImage: "plus.circle.fill")
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    /// How long a section without a time of its own takes, from its share of the minutes
    private func sectionNote(_ section: YogaSection, seconds: Int) -> String? {
        if section.poses.isEmpty { return "No poses yet. Sections without poses aren't saved." }
        if section.sectionDuration != nil || section.poses.contains(where: { $0.duration != nil }) { return nil }
        if seconds == 0 { return "The timed sections take all \(draft.minutes) min, so this one has no time left. Make the template longer." }
        return "About \(Self.duration(seconds)), its share of the \(draft.minutes) min."
    }

    private func moveSection(_ id: String, by offset: Int) {
        guard let index = draft.sections.firstIndex(where: { $0.id == id }) else { return }
        withAnimation {
            draft.sections.swapAt(index, index + offset)
        }
    }

    private func addPose(_ pose: Pose, name: String? = nil, sanskrit: String? = nil) {
        guard let index = draft.sections.firstIndex(where: { $0.id == addingToSection }) else { return }
        var entry = PoseEntry(adding: pose)
        // Names changed in the pose picker apply to this template only
        if let name { entry.setName(name, for: pose) }
        if let sanskrit { entry.setSanskrit(sanskrit, for: pose) }
        draft.sections[index].poses.append(entry)
    }

    private var deleteButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(role: .destructive) {
                confirmingDelete = true
            } label: {
                Text("Delete Template")
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.yogaCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Text("Takes it out of the Templates tab for everyone. Copies people saved to My Sequences stay theirs.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    /// "2 min" or "2 min 30 sec"
    private static func duration(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        if minutes == 0 { return "\(rest) sec" }
        return rest == 0 ? "\(minutes) min" : "\(minutes) min \(rest) sec"
    }

    // MARK: - Saving

    /// The draft with the goal as chosen
    private var currentDraft: Draft {
        var current = draft
        current.goal = goalChoice == Self.newGoalTag ? newGoal.trimmingCharacters(in: .whitespacesAndNewlines) : goalChoice
        return current
    }

    /// What has to be filled in before saving, if anything
    private var missing: String? {
        let current = currentDraft
        if current.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "a name" }
        if current.goal.isEmpty { return "a goal" }
        if !current.sections.contains(where: { !$0.poses.isEmpty }) { return "a pose" }
        return nil
    }

    private func save() {
        let current = currentDraft
        let sections = current.sections.filter { !$0.poses.isEmpty }
        let seconds = SequenceTemplate.sectionSeconds(for: sections, minutes: current.minutes)
        let name = current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = SequenceTemplate(
            id: template?.id ?? library.newId(for: name),
            name: name,
            description: current.description.trimmingCharacters(in: .whitespacesAndNewlines),
            goal: current.goal,
            minutes: current.minutes,
            level: current.level,
            sections: sections.enumerated().map { index, section in
                let sectionName = section.name.trimmingCharacters(in: .whitespacesAndNewlines)
                return SequenceTemplate.Section(
                    name: sectionName.isEmpty ? "Section \(index + 1)" : sectionName,
                    seconds: seconds[index],
                    poses: section.poses,
                    sectionDuration: section.sectionDuration,
                    repetitions: section.repetitions,
                    switchSides: section.switchSides
                )
            },
            order: template?.order ?? library.nextOrder,
            published: current.published
        )

        isSaving = true
        Task {
            do {
                try await library.save(saved)
                dismiss()
            } catch {
                errorMessage = "Check your connection and try again. (\(error.localizedDescription))"
            }
            isSaving = false
        }
    }

    private func delete() {
        guard let template else { return }
        isSaving = true
        Task {
            do {
                try await library.delete(template)
                onDelete()
                dismiss()
            } catch {
                errorMessage = "The template wasn't deleted. Check your connection and try again."
            }
            isSaving = false
        }
    }
}

#Preview {
    TemplateEditorView(template: nil, poses: MockPoseData.poses)
}
