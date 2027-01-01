//
//  SectionEditorView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI
import UniformTypeIdentifiers

struct SectionEditorView: View {
    @Binding var section: YogaSection
    let poses: [Pose]
    /// One round's time when it comes from the whole sequence's or template's length rather than the section's own
    var roundSeconds: Int?
    let onDelete: () -> Void
    let onAddPose: () -> Void
    var onPoseTap: ((Pose) -> Void)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onShare: (() -> Void)?
    var onPractice: (() -> Void)?
    var onCopyToNew: (() -> Void)?
    var onCopyToExisting: (() -> Void)?
    /// The sequence's other sections, which selected poses can be copied or moved to
    var otherSections: [YogaSection] = []
    var onCopyPoses: (([PoseEntry], _ toSection: String) -> Void)?
    var onMovePoses: (([PoseEntry], _ toSection: String) -> Void)?
    /// Keeps poses as one of the user's templates: some picked, or the whole section with its rounds and time
    var onSaveTemplate: ((YogaSection) -> Void)?
    /// The pose being dragged anywhere in the editor, so it can be dropped in another section
    var draggingPoseId: Binding<String?> = .constant(nil)
    /// Moves a dragged pose, from this section or another, to where a pose of this one is, or to its end when nil
    var onDropPose: ((_ id: String, _ target: String?) -> Void)?

    @State private var isExpanded = true
    @FocusState private var nameFocused: Bool
    @State private var showingDurationInput = false
    @State private var durationMinutesText = ""
    @State private var showingRounds = false
    /// The poses ticked while selecting several at once; nil when not selecting
    @State private var selected: Set<String>?

    var body: some View {
        VStack(spacing: 0) {
            // Section header
            HStack(spacing: 0) {
                // Expand/collapse button
                Button {
                    withAnimation {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 44)
                }
                .buttonStyle(.plain)

                // Section name
                TextField("Section Name", text: $section.name)
                    .font(.yogaHeadline())
                    .focused($nameFocused)
                    .submitLabel(.done)

                Spacer()

                // Pose count and duration
                Text("\(section.poses.count) poses")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showingDurationInput.toggle()
                        if showingDurationInput {
                            let minutes = (section.sectionDuration ?? section.poseDuration) / 60
                            durationMinutesText = minutes > 0 ? "\(minutes)" : ""
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(formattedDuration)
                            .font(.caption)
                            .fontWeight(section.sectionDuration != nil ? .medium : .regular)
                            .foregroundStyle(section.sectionDuration != nil ? .white : .primary)
                        Image(systemName: "pencil")
                            .font(.system(size: 8))
                            .foregroundStyle(section.sectionDuration != nil ? .white.opacity(0.8) : .secondary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(section.sectionDuration != nil ? Color.yogaPrimary.opacity(0.85) : Color(.systemGray5))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)

                // Section actions menu
                Menu {
                    Button {
                        // Once the menu has closed, so the keyboard comes up for the name
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(400))
                            nameFocused = true
                        }
                    } label: {
                        Label("Rename Section", systemImage: "pencil")
                    }

                    if let moveUp = onMoveUp {
                        Button {
                            moveUp()
                        } label: {
                            Label("Move Up", systemImage: "arrow.up")
                        }
                    }
                    if let moveDown = onMoveDown {
                        Button {
                            moveDown()
                        } label: {
                            Label("Move Down", systemImage: "arrow.down")
                        }
                    }

                    if onMoveUp != nil || onMoveDown != nil {
                        Divider()
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showingRounds.toggle() }
                    } label: {
                        Label("Repeat Section", systemImage: "repeat")
                    }

                    if !section.poses.isEmpty {
                        Button(action: startSelecting) {
                            Label("Select Poses", systemImage: "checkmark.circle")
                        }

                        if let onSaveTemplate {
                            Button {
                                onSaveTemplate(section)
                            } label: {
                                Label("Save Section as Template", systemImage: "bookmark")
                            }
                        }

                        if let practice = onPractice {
                            Button {
                                practice()
                            } label: {
                                Label("Practice Section", systemImage: "play.fill")
                            }
                        }

                        if let share = onShare {
                            Button {
                                share()
                            } label: {
                                Label("Share Section", systemImage: "square.and.arrow.up")
                            }
                        }

                        if let copyToNew = onCopyToNew {
                            Button {
                                copyToNew()
                            } label: {
                                Label("Copy to New Sequence", systemImage: "doc.badge.plus")
                            }
                        }

                        if let copyToExisting = onCopyToExisting {
                            Button {
                                copyToExisting()
                            } label: {
                                Label("Copy to Existing Sequence", systemImage: "arrow.right.doc.on.clipboard")
                            }
                        }
                    }

                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Delete Section", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 8)
            .background(Color(.systemGray6))
            .onDrop(of: [UTType.text], delegate: PoseDropDelegate(
                target: nil, othersOnly: true, draggingPoseId: draggingPoseId, poses: section.poses, move: dropPose
            ))

            if section.rounds > 1 {
                roundsBar
            }

            // Inline duration editor
            if showingDurationInput {
                sectionDurationEditor
            }

            if showingRounds {
                sectionRoundsEditor
            }

            // Section content
            if isExpanded {
                VStack(spacing: 0) {
                    if section.poses.isEmpty {
                        VStack(spacing: 8) {
                            Text("No poses yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            Button {
                                onAddPose()
                            } label: {
                                Label("Add Pose", systemImage: "plus.circle.fill")
                                    .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .onDrop(of: [UTType.text], delegate: PoseDropDelegate(
                            target: nil, othersOnly: true, draggingPoseId: draggingPoseId, poses: section.poses, move: dropPose
                        ))
                    } else {
                        // Pose list with drag and drop reordering
                        VStack(spacing: 0) {
                            ForEach(Array(section.poses.enumerated()), id: \.element.id) { index, poseEntry in
                                let pose = poses.first { $0.id == poseEntry.poseId }
                                let isFirst = index == 0
                                let isLast = index == section.poses.count - 1

                                let row = PoseRowView(
                                    poseEntry: $section.poses[index],
                                    pose: pose,
                                    switchSides: section.rounds > 1 && section.switchSides,
                                    share: shares?[poseEntry.id],
                                    selected: selected.map { $0.contains(poseEntry.id) },
                                    onSelect: { toggleSelected(poseEntry.id) },
                                    onTap: { if let pose { onPoseTap?(pose) } },
                                    onMoveUp: isFirst ? nil : {
                                        if let idx = section.poses.firstIndex(where: { $0.id == poseEntry.id }), idx > 0 {
                                            withAnimation { section.poses.swapAt(idx, idx - 1) }
                                        }
                                    },
                                    onMoveDown: isLast ? nil : {
                                        if let idx = section.poses.firstIndex(where: { $0.id == poseEntry.id }), idx < section.poses.count - 1 {
                                            withAnimation { section.poses.swapAt(idx, idx + 1) }
                                        }
                                    },
                                    onDuplicate: {
                                        let duplicate = poseEntry.copy()
                                        if let idx = section.poses.firstIndex(where: { $0.id == poseEntry.id }) {
                                            withAnimation { section.poses.insert(duplicate, at: idx + 1) }
                                        }
                                    },
                                    onDelete: {
                                        withAnimation { section.poses.removeAll { $0.id == poseEntry.id } }
                                    }
                                )

                                // Poses aren't dragged while they're being selected
                                if selected != nil {
                                    row
                                } else {
                                    row
                                        .dragItem { dragItem(for: poseEntry.id) }
                                        .opacity(draggingPoseId.wrappedValue == poseEntry.id ? 0.5 : 1.0)
                                        .onDrop(of: [UTType.text], delegate: PoseDropDelegate(
                                            target: poseEntry.id, draggingPoseId: draggingPoseId, poses: section.poses, move: dropPose
                                        ))
                                }

                                if !isLast {
                                    Divider().padding(.leading, 16)
                                }
                            }
                        }
                        .padding(.vertical, 8)

                        Divider()

                        if selected != nil {
                            selectionBar
                        } else {
                            HStack(spacing: 0) {
                                Button {
                                    onAddPose()
                                } label: {
                                    Label("Add Pose", systemImage: "plus")
                                        .font(.subheadline)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                }

                                if section.poses.count > 1 {
                                    Divider().frame(height: 24)
                                    Button(action: startSelecting) {
                                        Label("Select", systemImage: "checkmark.circle")
                                            .font(.subheadline)
                                            .padding(.horizontal, 20)
                                            .padding(.vertical, 12)
                                    }
                                }
                            }
                            .onDrop(of: [UTType.text], delegate: PoseDropDelegate(
                                target: nil, draggingPoseId: draggingPoseId, poses: section.poses, move: dropPose
                            ))
                        }
                    }
                }
                .background(Color.yogaCardBackground)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(.systemGray4), lineWidth: 1)
        )
    }

    /// How practice's smart timing shares one round between the poses without a duration of their own
    private var shares: [String: Int]? {
        guard let seconds = roundSeconds ?? section.sectionDuration, seconds > 0, !section.poses.isEmpty else { return nil }
        let posesById = Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return SmartTiming.poseShares(section, seconds: seconds, poses: posesById)
    }

    /// What practice does with the section's time, as on the website
    private var sectionTimeHint: String? {
        guard let seconds = section.sectionDuration else {
            return section.poseDuration > 0 ? nil : "Optional: practice shares it between the poses, so you don't have to time each one."
        }
        guard let shares, let shortest = shares.values.min(), let longest = shares.values.max() else {
            return "Shared between the poses in practice."
        }
        let eachRound = section.rounds > 1
        let needed = SmartTiming.sharedRoundSeconds(section, shares: shares)
        if needed > (roundSeconds ?? seconds) {
            return "Too short for these poses: practice will take \(SmartTiming.exactDuration(needed))\(eachRound ? " a round" : "")."
        }
        let range = shortest == longest ? "" : "\(SmartTiming.exactDuration(shortest)) to "
        return "Shared between the poses\(eachRound ? " each round" : ""): \(range)\(SmartTiming.exactDuration(longest)) each. A pose with its own duration keeps it."
    }

    private var sectionDurationEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionDurationControls
            if let sectionTimeHint {
                Text(sectionTimeHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.yogaPrimary.opacity(0.05))
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var sectionDurationControls: some View {
        HStack(spacing: 12) {
            // Toggle custom duration
            Toggle(isOn: Binding(
                get: { section.sectionDuration != nil },
                set: { enabled in
                    if enabled {
                        let poseTotal = section.poseDuration
                        section.sectionDuration = poseTotal > 0 ? poseTotal : 300
                        durationMinutesText = "\((section.sectionDuration ?? 300) / 60)"
                    } else {
                        section.sectionDuration = nil
                    }
                }
            )) {
                Text("Custom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)

            if section.sectionDuration != nil {
                HStack(spacing: 6) {
                    Button {
                        let current = section.sectionDuration ?? 0
                        section.sectionDuration = max(0, current - 60)
                        durationMinutesText = "\((section.sectionDuration ?? 0) / 60)"
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    TextField("0", text: $durationMinutesText)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 40)
                        .padding(.vertical, 4)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .onChange(of: durationMinutesText) { _, newValue in
                            if let minutes = Int(newValue) {
                                section.sectionDuration = minutes * 60
                            }
                        }

                    Text("min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize()

                    Button {
                        let current = section.sectionDuration ?? 0
                        section.sectionDuration = min(7200, current + 60)
                        durationMinutesText = "\((section.sectionDuration ?? 0) / 60)"
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.body)
                            .foregroundStyle(Color.yogaPrimary)
                    }
                    .buttonStyle(.plain)
                }
            } else if section.poseDuration > 0 {
                Text("From poses: \(section.poseDuration / 60)m \(section.poseDuration % 60)s")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)
            doneButton(closing: $showingDurationInput)
        }
    }

    /// Moves a dragged pose to where `target` is, or to the end: across sections when the editor allows it
    private func dropPose(_ id: String, onto target: String?) {
        if let onDropPose {
            onDropPose(id, target)
        } else {
            var sections = [section]
            sections.movePose(id, onto: target, in: section.id)
            section = sections[0]
        }
    }

    /// What dragging a pose carries. It marks the pose as the one being dragged until the drag is over, dropped or not
    private func dragItem(for id: String) -> NSItemProvider {
        draggingPoseId.wrappedValue = id
        let item = PoseDragItem(object: id as NSString)
        item.onEnd = { [draggingPoseId] in
            if draggingPoseId.wrappedValue == id { draggingPoseId.wrappedValue = nil }
        }
        return item
    }

    /// Folds away one of the section's panels, like its rounds or time
    private func doneButton(closing panel: Binding<Bool>) -> some View {
        Button("Done") {
            withAnimation(.easeInOut(duration: 0.2)) { panel.wrappedValue = false }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.yogaPrimary)
        .buttonStyle(.plain)
        .fixedSize()
    }

    /// How many times practice goes through the section's poses, like 5 rounds of Sun Salutation A
    private var sectionRoundsEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Stepper(value: Binding(
                    get: { section.rounds },
                    set: { section.repetitions = PoseEntry.repetitions($0) }
                ), in: 1...PoseEntry.maxRepetitions) {
                    Label(section.rounds == 1 ? "Once through" : "\(section.rounds) rounds", systemImage: "repeat")
                        .font(.subheadline.weight(.medium))
                }
                doneButton(closing: $showingRounds)
            }
            Text(section.rounds > 1
                 ? "Practice goes through these poses \(section.rounds) times\(section.switchSides ? ", switching sides each round" : "")\(section.sectionDuration != nil ? ", with the section time for each round" : "")."
                 : "Practice these poses more than once, like 5 rounds of Sun Salutation A.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.yogaPrimary.opacity(0.05))
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    /// The rounds, and whether they switch sides, under the section's name where they're seen
    private var roundsBar: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showingRounds.toggle() }
            } label: {
                Label("\(section.rounds) rounds", systemImage: "repeat")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.yogaPrimary)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { section.switchSides.toggle() }
            } label: {
                Label("Switch sides", systemImage: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(section.switchSides ? Color.white : Color.primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(section.switchSides ? Color.yogaPrimary : Color(.systemGray5), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(section.switchSides ? .isSelected : [])
            .accessibilityHint("Each round after the first works the other side of one-sided poses, like Warrior II, so you add each pose once")
        }
        .padding(.leading, 40)
        .padding(.trailing, 14)
        .padding(.bottom, 8)
        .background(Color(.systemGray6))
    }

    // MARK: - Selecting several poses

    private func startSelecting() {
        withAnimation {
            isExpanded = true
            selected = []
        }
    }

    private func toggleSelected(_ id: String) {
        if selected?.remove(id) == nil {
            selected?.insert(id)
        }
    }

    private func finishSelecting() {
        withAnimation { selected = nil }
    }

    /// Ticking all or none, the actions for what's ticked, and done, in place of Add Pose
    private var selectionBar: some View {
        let chosen = section.poses.filter { selected?.contains($0.id) == true }
        let allSelected = chosen.count == section.poses.count
        return HStack(spacing: 14) {
            Button {
                selected = allSelected ? [] : Set(section.poses.map(\.id))
            } label: {
                Label(chosen.isEmpty ? "Select All" : "\(chosen.count) selected",
                      systemImage: allSelected ? "checkmark.circle.fill" : chosen.isEmpty ? "circle" : "minus.circle.fill")
                    .font(.subheadline)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.yogaPrimary)

            Spacer()

            Menu {
                selectionActions(chosen)
            } label: {
                Label("Actions", systemImage: "ellipsis.circle")
                    .font(.subheadline.weight(.medium))
            }
            .disabled(chosen.isEmpty)

            Button("Done", action: finishSelecting)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func selectionActions(_ chosen: [PoseEntry]) -> some View {
        let ids = Set(chosen.map(\.id))
        if let onCopyPoses, !otherSections.isEmpty {
            Menu {
                Button("This Section") { copyHere(chosen) }
                ForEach(otherSections) { other in
                    Button(sectionLabel(other)) {
                        onCopyPoses(chosen, other.id)
                        finishSelecting()
                    }
                }
            } label: {
                Label("Copy To", systemImage: "doc.on.doc")
            }
        } else {
            Button { copyHere(chosen) } label: {
                Label("Duplicate", systemImage: "doc.on.doc")
            }
        }

        if let onMovePoses, !otherSections.isEmpty {
            Menu {
                ForEach(otherSections) { other in
                    Button(sectionLabel(other)) {
                        withAnimation { onMovePoses(chosen, other.id) }
                        finishSelecting()
                    }
                }
            } label: {
                Label("Move To", systemImage: "arrow.turn.down.right")
            }
        }

        if let onSaveTemplate {
            Button {
                onSaveTemplate(YogaSection(name: section.name, poses: chosen))
                finishSelecting()
            } label: {
                Label("Save as Template", systemImage: "bookmark")
            }
        }

        Button {
            for index in section.poses.indices where ids.contains(section.poses[index].id) {
                section.poses[index].mirrored.toggle()
            }
            finishSelecting()
        } label: {
            Label("Flip the Photos", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
        }

        Divider()

        Button(role: .destructive) {
            withAnimation { section.poses.removeAll { ids.contains($0.id) } }
            finishSelecting()
        } label: {
            Label(chosen.count == 1 ? "Remove Pose" : "Remove \(chosen.count) Poses", systemImage: "trash")
        }
    }

    /// Copies go right after the last selected pose
    private func copyHere(_ chosen: [PoseEntry]) {
        let ids = Set(chosen.map(\.id))
        let after = (section.poses.lastIndex { ids.contains($0.id) } ?? section.poses.count - 1) + 1
        withAnimation { section.poses.insert(contentsOf: chosen.map { $0.copy() }, at: after) }
        finishSelecting()
    }

    private func sectionLabel(_ section: YogaSection) -> String {
        section.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled Section" : section.name
    }

    private var formattedDuration: String {
        let totalSeconds = section.effectiveDuration
        if totalSeconds == 0 {
            return "-"
        }
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        if minutes > 0 {
            return "\(minutes)m \(seconds)s"
        }
        return "\(seconds)s"
    }
}

// MARK: - Pose Row View

struct PoseRowView: View {
    @Binding var poseEntry: PoseEntry
    let pose: Pose?
    /// Its section works the other side each round
    var switchSides = false
    /// Its seconds from the section's time, when it has no duration of its own
    var share: Int?
    /// Whether the pose is ticked, while selecting several; nil otherwise
    var selected: Bool?
    var onSelect: () -> Void = {}
    /// What dragging the pose's main line carries, when it can be dragged
    var dragItem: (() -> NSItemProvider)?
    let onTap: () -> Void
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onDuplicate: (() -> Void)?
    let onDelete: () -> Void

    @State private var isExpanded = false
    @State private var nameInputText = ""
    @State private var sanskritInputText = ""
    @State private var durationInputText = ""
    @State private var durationUnit: DurationUnit = .seconds
    @State private var showingCueEditor = false

    enum DurationUnit: String, CaseIterable {
        case seconds = "sec"
        case minutes = "min"
    }

    /// Both sides first, as one-sided poses are added. In a section that switches sides each round, a pose does both
    /// sides every round, or one side a round, switching
    private enum SideChoice: Hashable {
        case both, right, left, oneEachRound
    }

    private var durationText: String {
        poseEntry.duration.map(Self.shortDuration) ?? ""
    }

    private static func shortDuration(_ duration: Int) -> String {
        let minutes = duration / 60
        let seconds = duration % 60
        if minutes > 0 && seconds > 0 {
            return "\(minutes)m \(seconds)s"
        } else if minutes > 0 {
            return "\(minutes)m"
        }
        return "\(seconds)s"
    }

    private var selecting: Bool { selected != nil }

    /// The sides on the row: as chosen or named, the other side following each round in a section that switches,
    /// where a one-sided pose not chosen yet starts on the right
    private var badgeSides: [BodySide]? {
        poseEntry.sides(round: 1, switchSides: switchSides, oneSided: pose?.oneSided == true)
    }

    private var worksBothSides: Bool { poseEntry.side?.worksBoth == true }

    /// Nil until a side is chosen or named, except one side a round in a section that switches sides
    private var sideChoice: Binding<SideChoice?> {
        Binding(
            get: {
                if worksBothSides { return .both }
                guard let first = badgeSides?.first else { return nil }
                if switchSides { return .oneEachRound }
                return first == .left ? .left : .right
            },
            set: { choice in
                switch choice {
                // Both sides, or one side a round, keeps the side it starts on
                case .both: if !worksBothSides { poseEntry.choose(.both(first: poseEntry.firstSide)) }
                case .oneEachRound: poseEntry.choose(poseEntry.firstSide == .left ? .left : .right)
                case .right: poseEntry.choose(.right)
                case .left: poseEntry.choose(.left)
                case nil: break
                }
            }
        )
    }

    /// Which side comes first: of the two each time, or in the first round when it's one side a round
    private var firstSide: Binding<BodySide> {
        Binding(
            get: { poseEntry.firstSide },
            set: { first in poseEntry.choose(worksBothSides ? .both(first: first) : first == .left ? .left : .right) }
        )
    }

    /// What the Sides choice means for this pose, when it needs saying
    private var sidesHint: String? {
        guard let first = badgeSides?.first else {
            return switchSides ? "Pick both sides every round, or one side a round." : "Pick both sides, or just one."
        }
        let one = first.name.lowercased(), other = first.other.name.lowercased()
        if switchSides {
            return worksBothSides
                ? "Both sides every round: \(one), then \(other), and the next round \(other), then \(one)."
                : "One side a round: the \(one) side, then the \(other) side the next round."
        }
        return worksBothSides ? nil : "Done on one side only here."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main row
            HStack(spacing: 10) {
                if let selected {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? Color.yogaPrimary : Color.secondary)
                        .onTapGesture(perform: onSelect)
                        .accessibilityHidden(true)
                }

                // Tappable pose info; while selecting, tapping ticks it
                Button(action: selecting ? onSelect : onTap) {
                    HStack(spacing: 12) {
                        SequencePosePhoto(pose: pose, mirrored: poseEntry.mirrored)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(poseEntry.displayName(for: pose))
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                if poseEntry.reps > 1 {
                                    Text("×\(poseEntry.reps)")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color.yogaPrimary)
                                        .accessibilityLabel("\(poseEntry.reps) times\(worksBothSides ? " on each side" : "")")
                                }
                                if poseEntry.mirrored {
                                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("Photo flipped")
                                }
                            }

                            if let sides = badgeSides {
                                SideBadge(sides: sides, switchSides: switchSides)
                            }
                            let sanskrit = poseEntry.displaySanskrit(for: pose)
                            if !sanskrit.isEmpty {
                                Text(sanskrit)
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .italic()
                                    .lineLimit(1)
                            } else if pose == nil && poseEntry.customName != nil {
                                Text("Custom pose")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .italic()
                                    .lineLimit(1)
                            }

                            // Duration badge (read-only; Edit changes it)
                            if poseEntry.duration != nil {
                                Text(durationText)
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.yogaPrimary.opacity(0.85)))
                            } else if let share {
                                HStack(spacing: 3) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 9, weight: .semibold))
                                    Text(SmartTiming.exactDuration(share))
                                }
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(Color.yogaPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.yogaPrimary.opacity(0.12)))
                                .accessibilityLabel("Its share of the section's time: \(SmartTiming.exactDuration(share))\(poseEntry.timesThrough > 1 ? " each time" : "")")
                            }
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                // Expand/collapse button for details (duration, cues, notes), and the options menu, while not selecting;
                // one above the other, leaving the name room beside the photo
                if !selecting {
                    VStack(spacing: 10) {
                        // A pencil, so it isn't taken for the menu below it; filled in while the details are open
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                isExpanded.toggle()
                                if isExpanded {
                                    syncNameInput()
                                    syncDurationInput()
                                }
                            }
                        } label: {
                            Image(systemName: "pencil")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isExpanded ? Color.white : Color.yogaPrimary)
                                .frame(width: 28, height: 28)
                                .background(isExpanded ? Color.yogaPrimary : Color.yogaPrimary.opacity(0.14), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isExpanded ? "Done editing" : "Edit pose")

                        // Options menu
                        Menu {
                            if let moveUp = onMoveUp {
                                Button { moveUp() } label: {
                                    Label("Move Up", systemImage: "arrow.up")
                                }
                            }

                            if let moveDown = onMoveDown {
                                Button { moveDown() } label: {
                                    Label("Move Down", systemImage: "arrow.down")
                                }
                            }

                            if onMoveUp != nil || onMoveDown != nil {
                                Divider()
                            }

                            if let duplicate = onDuplicate {
                                Button { duplicate() } label: {
                                    Label("Duplicate", systemImage: "doc.on.doc")
                                }
                            }

                            Button {
                                poseEntry.mirrored.toggle()
                            } label: {
                                Label(poseEntry.mirrored ? "Unflip the Photo" : "Flip the Photo", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                            }

                            Divider()

                            Button(role: .destructive, action: onDelete) {
                                Label("Remove Pose", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .background(Color(.systemGray5))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("More actions")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            // Only the main line starts a drag: a long press on the details below, like the Sides choice, is for them
            .modifier(DragSource(item: dragItem))

            // Expanded content - Name, Duration, Sides, Repeat, Breath, Cues, Notes
            if isExpanded && !selecting {
                VStack(alignment: .leading, spacing: 14) {
                    // Divider with gradient
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.clear, Color(.systemGray4), Color.clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 1)
                        .padding(.horizontal, 14)

                    // Name section - rename this pose for this sequence only
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Name", systemImage: "character.cursor.ibeam")
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(.secondary)

                            Spacer()

                            if let pose, poseEntry.customName != nil || poseEntry.customSanskrit != nil {
                                Button {
                                    nameInputText = pose.nameEnglish
                                    sanskritInputText = pose.nameSanskrit
                                } label: {
                                    Text("Reset")
                                        .font(.caption)
                                        .foregroundStyle(Color.yogaPrimary)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        TextField(pose?.nameEnglish ?? "Pose name", text: $nameInputText)
                            .font(.subheadline)
                            .padding(10)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .onChange(of: nameInputText) { _, newValue in
                                poseEntry.setName(newValue, for: pose)
                            }

                        TextField("Sanskrit name", text: $sanskritInputText)
                            .font(.subheadline)
                            .italic()
                            .padding(10)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .onChange(of: sanskritInputText) { _, newValue in
                                poseEntry.setSanskrit(newValue, for: pose)
                            }
                    }
                    .padding(.horizontal, 14)

                    // Duration section
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Duration", systemImage: "clock")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            TextField("0", text: $durationInputText)
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.center)
                                .frame(width: 50)
                                .padding(.vertical, 6)
                                .background(Color(.systemGray6))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .onChange(of: durationInputText) { _, newValue in
                                    if let value = Int(newValue), value > 0 {
                                        poseEntry.duration = durationUnit == .minutes ? value * 60 : value
                                    } else if newValue.isEmpty {
                                        poseEntry.duration = nil
                                    }
                                }

                            Picker("", selection: $durationUnit) {
                                ForEach(DurationUnit.allCases, id: \.self) { unit in
                                    Text(unit.rawValue).tag(unit)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 100)
                            .onChange(of: durationUnit) { _, newUnit in
                                if let value = Int(durationInputText), value > 0 {
                                    poseEntry.duration = newUnit == .minutes ? value * 60 : value
                                }
                            }

                            Spacer()

                            if poseEntry.duration != nil {
                                Button {
                                    poseEntry.duration = nil
                                    durationInputText = ""
                                } label: {
                                    Text("Clear")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 14)

                    // Sides, for a pose done one side at a time, as on the website
                    if poseEntry.isOneSided(pose) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Sides", systemImage: "arrow.left.arrow.right")
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(.secondary)

                            // A section that switches sides each round does one-sided poses one side a round, or both
                            Picker("Sides", selection: sideChoice) {
                                if switchSides {
                                    Text("Both each round").tag(SideChoice?.some(.both))
                                    Text("One each round").tag(SideChoice?.some(.oneEachRound))
                                } else {
                                    Text("Both sides").tag(SideChoice?.some(.both))
                                    Text("Right only").tag(SideChoice?.some(.right))
                                    Text("Left only").tag(SideChoice?.some(.left))
                                }
                            }
                            .pickerStyle(.segmented)

                            if worksBothSides || (switchSides && badgeSides != nil) {
                                Picker("Which side first", selection: firstSide) {
                                    Text("Right side first").tag(BodySide.right)
                                    Text("Left side first").tag(BodySide.left)
                                }
                                .pickerStyle(.menu)
                                .tint(Color.yogaPrimary)
                                .font(.caption)
                                .padding(.leading, -8)
                            }
                            if let sidesHint {
                                Text(sidesHint)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                    }

                    // Repeat and direction, as on the website
                    VStack(alignment: .leading, spacing: 6) {
                        Stepper(value: Binding(
                            get: { poseEntry.reps },
                            set: { poseEntry.repetitions = PoseEntry.repetitions($0) }
                        ), in: 1...PoseEntry.maxRepetitions) {
                            Label(repeatLabel, systemImage: "repeat")
                                .font(.subheadline)
                        }
                        if let duration = poseEntry.duration, worksBothSides {
                            Text("\(Self.shortDuration(duration)) on each side, \(Self.shortDuration(duration * poseEntry.timesThrough)) in all.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if poseEntry.reps > 1, poseEntry.duration != nil {
                            Text("The duration is for each time.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Toggle(isOn: $poseEntry.mirrored) {
                            Label("Flip the photo", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                                .font(.subheadline)
                        }
                        .tint(Color.yogaPrimary)
                    }
                    .padding(.horizontal, 14)

                    // Breath section
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Breath", systemImage: "wind")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            breathOption("Inhale")
                            breathOption("Exhale")
                        }
                    }
                    .padding(.horizontal, 14)

                    // Custom cues section
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Cues", systemImage: "text.bubble")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)

                        Button {
                            showingCueEditor = true
                        } label: {
                            Text(cuePreview)
                                .font(.subheadline)
                                .foregroundStyle(poseEntry.customCues.isEmpty ? Color(.placeholderText) : Color.primary)
                                .lineLimit(4)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Color(.systemGray6))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)

                    // Notes section
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Notes", systemImage: "note.text")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)

                        TextField("Add personal notes...", text: $poseEntry.notes, axis: .vertical)
                            .font(.subheadline)
                            .padding(10)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                }
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .top)),
                    removal: .opacity
                ))
            }
        }
        .background(Color.yogaCardBackground)
        .sheet(isPresented: $showingCueEditor) {
            CueEditorView(poseName: poseEntry.displayName(for: pose), defaultCues: pose?.sampleCues(on: poseEntry.firstSide) ?? [], cues: $poseEntry.customCues)
        }
    }

    private var repeatLabel: String {
        let each = worksBothSides ? " on each side" : poseEntry.reps > 1 ? " in a row" : ""
        return (poseEntry.reps == 1 ? "Once" : "\(poseEntry.reps) times") + each
    }

    /// The user's cues with their formatting, or the library cues used in their place
    private var cuePreview: AttributedString {
        if !poseEntry.customCues.isEmpty {
            return CueMarkdown.attributedString(from: poseEntry.customCues, separator: "\n")
        }
        if let pose, !pose.sampleCues.isEmpty {
            return AttributedString(pose.sampleCues(on: poseEntry.firstSide).map { "• " + $0 }.joined(separator: "\n"))
        }
        return AttributedString("Add teaching cues...")
    }

    private func breathOption(_ label: String) -> some View {
        let isSelected = poseEntry.breath == label
        return Button {
            poseEntry.breath = isSelected ? "" : label
        } label: {
            HStack(spacing: 4) {
                Image(systemName: label == "Inhale" ? "arrow.down" : "arrow.up")
                    .font(.caption2)
                Text(label)
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isSelected ? Color.yogaPrimary.opacity(0.15) : Color(.systemGray6))
            .foregroundStyle(isSelected ? Color.yogaPrimary : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.yogaPrimary : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func syncNameInput() {
        nameInputText = poseEntry.displayName(for: pose)
        sanskritInputText = poseEntry.displaySanskrit(for: pose)
    }

    private func syncDurationInput() {
        if let d = poseEntry.duration {
            if d >= 60 && d % 60 == 0 {
                durationUnit = .minutes
                durationInputText = "\(d / 60)"
            } else {
                durationUnit = .seconds
                durationInputText = "\(d)"
            }
        } else {
            durationUnit = .seconds
            durationInputText = ""
        }
    }
}

// MARK: - Drag and Drop

extension PoseRowView {
    func dragItem(_ item: @escaping () -> NSItemProvider) -> PoseRowView {
        var row = self
        row.dragItem = item
        return row
    }
}

/// Lets its content be dragged when there's something to drag
private struct DragSource: ViewModifier {
    let item: (() -> NSItemProvider)?

    func body(content: Content) -> some View {
        if let item {
            content.onDrag(item)
        } else {
            content
        }
    }
}

/// A dragged pose. The system lets go of it when the drag is over, dropped or not, so it says when. A drag let go of
/// without a drop never reaches a drop delegate, and the pose would otherwise stay faded as if still being dragged
nonisolated final class PoseDragItem: NSItemProvider {
    var onEnd: (@MainActor @Sendable () -> Void)?

    deinit {
        guard let onEnd else { return }
        Task { @MainActor in onEnd() }
    }
}

/// Where a dragged pose can go: onto another pose's place, or the end of a section (`target` nil). It comes from this
/// section or, when the editor allows it, another one; `othersOnly` takes poses from other sections only
struct PoseDropDelegate: DropDelegate {
    let target: String?
    var othersOnly = false
    let draggingPoseId: Binding<String?>
    /// The section's poses, to tell its own from another section's
    let poses: [PoseEntry]
    let move: (_ id: String, _ target: String?) -> Void

    func performDrop(info: DropInfo) -> Bool {
        draggingPoseId.wrappedValue = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let id = draggingPoseId.wrappedValue, id != target,
              !othersOnly || !poses.contains(where: { $0.id == id }) else { return }
        withAnimation(.default) {
            move(id, target)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 16) {
            SectionEditorView(
                section: .constant(YogaSection(
                    name: "Warm Up",
                    poses: [
                        PoseEntry(poseId: "mountain-pose"),
                        PoseEntry(poseId: "standing-forward-fold"),
                        PoseEntry(poseId: "downward-facing-dog")
                    ]
                )),
                poses: MockPoseData.poses,
                onDelete: {},
                onAddPose: {},
                onPoseTap: { _ in }
            )

            SectionEditorView(
                section: .constant(YogaSection(name: "Empty Section")),
                poses: MockPoseData.poses,
                onDelete: {},
                onAddPose: {}
            )
        }
        .padding()
    }
}
