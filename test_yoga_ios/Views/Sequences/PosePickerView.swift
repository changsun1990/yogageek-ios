//
//  PosePickerView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI

/// Adds library poses, or a pose of the user's own, to a section. Before a search, the poses suggested for the section
/// come first (PoseSuggestions), changing with each pose added
struct PosePickerView: View {
    @Environment(\.dismiss) private var dismiss
    let poses: [Pose]
    /// Where the poses go, as the sequence is now, for suggesting poses
    var place: PoseSuggestions.Place?
    /// The user's own sequences, whose habits count in the suggestions
    var sequences: [YogaSequence] = []
    /// Called with the names to use for the pose: the library names unless the user changed them
    let onSelect: (_ pose: Pose, _ name: String, _ sanskrit: String) -> Void
    var allowMultiSelect: Bool = false
    var onSelectMultiple: (([Pose]) -> Void)? = nil
    /// Off for YogaGeek's templates, which use only library poses
    var allowsCustomPoses: Bool = true

    @State private var searchText = ""
    @State private var selectedPoseForDetail: Pose?
    @State private var showingConfirmation = false
    @State private var addedPoseName = ""
    @State private var showingCustomPose = false
    @State private var customPoseName = ""
    @State private var selectedPoseIds: Set<String> = []
    @State private var library = TemplateLibrary.shared

    private var searchResults: PoseFinder.Results {
        PoseFinder.search(searchText, in: poses)
    }

    /// A library pose to pick, ticked while choosing several, or added with its button
    @ViewBuilder
    private func poseRow(_ pose: Pose, use: PoseSuggestions.Use) -> some View {
        let popular = use.hot.contains(pose.id) ? use.templates[pose.id] : nil
        if allowMultiSelect {
            Button {
                toggleMultiSelect(pose.id)
            } label: {
                HStack(spacing: 12) {
                    Button {
                        selectedPoseForDetail = pose
                    } label: {
                        HStack(spacing: 12) {
                            PoseImageView(imageURL: pose.imageURL, size: 44, cornerRadius: 8)

                            PosePickerRowText(pose: pose, popular: popular)

                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)

                    Image(systemName: selectedPoseIds.contains(pose.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(selectedPoseIds.contains(pose.id) ? Color.yogaPrimary : .secondary)
                }
            }
            .buttonStyle(.plain)
        } else {
            PosePickerRow(
                pose: pose,
                popular: popular,
                onTap: {
                    selectedPoseForDetail = pose
                },
                onAdd: {
                    addPose(pose)
                }
            )
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // Custom pose section
                if allowsCustomPoses {
                    Section {
                        if showingCustomPose {
                            HStack(spacing: 10) {
                                Image(systemName: "person.fill.questionmark")
                                    .font(.title3)
                                    .foregroundStyle(Color.yogaPrimary)
                                    .frame(width: 44, height: 44)
                                    .background(Color.yogaPrimary.opacity(0.1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                TextField("Pose name", text: $customPoseName)
                                    .font(.subheadline)
                                    .textFieldStyle(.roundedBorder)
                                    .submitLabel(.done)
                                    .onSubmit {
                                        addCustomPose()
                                    }

                                Button {
                                    addCustomPose()
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(Color.yogaPrimary)
                                }
                                .buttonStyle(.plain)
                                .disabled(customPoseName.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        } else {
                            Button {
                                withAnimation {
                                    showingCustomPose = true
                                }
                            } label: {
                                Label("Create Custom Pose", systemImage: "plus.square.dashed")
                                    .foregroundStyle(Color.yogaPrimary)
                            }
                        }
                    }
                }

                let use = PoseSuggestions.Use(templates: library.all, sequences: sequences)
                let suggestions = suggestions(use: use)
                if !suggestions.isEmpty {
                    Section {
                        ForEach(suggestions) { pose in
                            poseRow(pose, use: use)
                        }
                    } header: {
                        Label("Suggested for \(place.map { $0.sections[$0.index].name } ?? "")", systemImage: "sparkles")
                    }
                }

                // Pose library: by name, and for what the search asks for ("core", "warm-up"), whichever fits better first
                let results = searchResults
                Section {
                    ForEach(results.foundFirst ? results.found : results.byName) { pose in
                        poseRow(pose, use: use)
                    }
                } header: {
                    if results.foundFirst {
                        Text("Poses for \(results.meaning.joined(separator: " · "))")
                    } else if !suggestions.isEmpty {
                        Text("All Poses")
                    }
                }
                let more = results.foundFirst ? results.byName : results.found
                if !more.isEmpty {
                    Section(results.foundFirst ? "By name" : "More for \(results.meaning.joined(separator: " · "))") {
                        ForEach(more) { pose in
                            poseRow(pose, use: use)
                        }
                    }
                }
            }
            .navigationTitle(allowMultiSelect ? "Select Poses" : "Add Pose")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search poses")
            .logsSearch(searchText, screen: "add_pose") { searchResults }
            .task { await library.load() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(allowMultiSelect ? "Cancel" : "Done") {
                        dismiss()
                    }
                }
            }
            .sheet(item: $selectedPoseForDetail) { pose in
                PoseDetailSheet(pose: pose, allowsRenaming: !allowMultiSelect) { name, sanskrit in
                    if allowMultiSelect {
                        selectedPoseIds.insert(pose.id)
                    } else {
                        addPose(pose, name: name, sanskrit: sanskrit)
                    }
                    selectedPoseForDetail = nil
                }
            }
            .safeAreaInset(edge: .bottom) {
                if allowMultiSelect && !selectedPoseIds.isEmpty {
                    HStack {
                        Text("\(selectedPoseIds.count) pose\(selectedPoseIds.count > 1 ? "s" : "") selected")
                            .font(.subheadline)
                            .fontWeight(.medium)

                        Spacer()

                        Button("Add Selected") {
                            let selected = poses.filter { selectedPoseIds.contains($0.id) }
                            onSelectMultiple?(selected)
                            dismiss()
                        }
                        .font(.yogaHeadline())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.yogaPrimary)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .padding()
                    .background(.ultraThinMaterial)
                }
            }
            .overlay(alignment: .bottom) {
                if showingConfirmation && !allowMultiSelect {
                    confirmationBanner
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut, value: showingConfirmation)
        }
    }

    /// The poses suggested for the section before a search
    private func suggestions(use: PoseSuggestions.Use) -> [Pose] {
        guard let place, searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let posesById = Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return PoseSuggestions.suggest(at: place, from: poses, posesById: posesById, use: use)
    }

    private func toggleMultiSelect(_ poseId: String) {
        if selectedPoseIds.contains(poseId) {
            selectedPoseIds.remove(poseId)
        } else {
            selectedPoseIds.insert(poseId)
        }
    }

    private func addCustomPose() {
        let name = customPoseName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let customId = "custom-\(UUID().uuidString)"
        let pose = Pose(
            id: customId,
            nameEnglish: name,
            nameSanskrit: "",
            pronunciation: "",
            pronunciationAudioURL: "",
            description: "",
            benefit: "",
            sampleCues: [],
            mechanics: .empty,
            muscleGroup: "",
            variations: [],
            imageURL: "",
            categories: ["Custom"],
            difficulty: .beginner
        )
        onSelect(pose, name, "")
        addedPoseName = name
        customPoseName = ""
        showingConfirmation = true
        withAnimation { showingCustomPose = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { showingConfirmation = false }
        }
    }

    private func addPose(_ pose: Pose, name: String? = nil, sanskrit: String? = nil) {
        let name = name ?? pose.nameEnglish
        onSelect(pose, name, sanskrit ?? pose.nameSanskrit)
        addedPoseName = name.trimmingCharacters(in: .whitespaces).isEmpty ? pose.nameEnglish : name
        showingConfirmation = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation {
                showingConfirmation = false
            }
        }
    }

    private var confirmationBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.white)

            Text("\(addedPoseName) added")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.white)
        }
        .padding()
        .background(Color.green)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .yogaFloatingShadow()
        .padding()
    }
}

/// A pose's names in the picker
struct PosePickerRowText: View {
    let pose: Pose
    /// The templates using it, when it's one of the most used
    var popular: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // The flame follows the name's last word, however it wraps
            Group {
                if popular != nil {
                    Text("\(pose.nameEnglish) \(Text(Image(systemName: "flame.fill")).foregroundStyle(.orange))")
                } else {
                    Text(pose.nameEnglish)
                }
            }
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundStyle(.primary)
            .accessibilityLabel(popular.map { "\(pose.nameEnglish), popular: in \($0) of YogaGeek's templates" } ?? pose.nameEnglish)

            Text(pose.nameSanskrit)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// On the poses YogaGeek's templates use most
struct PopularFlame: View {
    let templates: Int

    var body: some View {
        Image(systemName: "flame.fill")
            .font(.caption)
            .foregroundStyle(.orange)
            .accessibilityLabel("Popular: in \(templates) of YogaGeek's templates")
    }
}

struct PosePickerRow: View {
    let pose: Pose
    var popular: Int?
    let onTap: () -> Void
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Tappable area for details
            Button(action: onTap) {
                HStack(spacing: 12) {
                    PoseImageView(imageURL: pose.imageURL, size: 44, cornerRadius: 8)

                    PosePickerRowText(pose: pose, popular: popular)

                    Spacer()

                    Text(pose.categoriesDisplayName)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(.systemGray5))
                        .clipShape(Capsule())
                }
            }
            .buttonStyle(.plain)

            // Add button
            Button(action: onAdd) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.yogaPrimary)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Pose Detail Sheet for Picker

struct PoseDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let pose: Pose
    /// Lets the user change the pose's names before adding it
    var allowsRenaming = false
    /// Called with the names to use: the library names unless the user changed them
    let onAdd: (_ name: String, _ sanskrit: String) -> Void

    @State private var name = ""
    @State private var sanskrit = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Hero section, the photo as large as on the pose's page in Explore
                    VStack(spacing: 16) {
                        PoseImageView(imageURL: pose.imageURL, size: nil, maxSize: 300, cornerRadius: 16)
                            .frame(maxWidth: .infinity)

                        VStack(spacing: 4) {
                            Text(pose.nameEnglish)
                                .font(.title2)
                                .fontWeight(.bold)

                            Text(pose.nameSanskrit)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 12) {
                            Label(pose.categoriesDisplayName, systemImage: "tag")
                            Label(pose.difficulty.displayName, systemImage: "chart.bar")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    // Names used in the sequence, for variations the library name doesn't cover
                    if allowsRenaming {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Name in Your Sequence")
                                .font(.yogaHeadline())

                            TextField(pose.nameEnglish, text: $name)
                                .font(.subheadline)
                                .padding(10)
                                .background(Color(.systemGray6))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                            TextField("Sanskrit name", text: $sanskrit)
                                .font(.subheadline)
                                .italic()
                                .padding(10)
                                .background(Color(.systemGray6))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                            Text("Change these to describe your variation. The pose library isn't changed.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Divider()

                    // Benefits
                    if !pose.benefit.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Benefits")
                                .font(.yogaHeadline())

                            Text(pose.benefit)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Muscle Groups
                    if !pose.muscleGroups.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Muscle Groups")
                                .font(.yogaHeadline())

                            MuscleGroupList(muscles: pose.muscleGroups)
                        }
                    }

                    // Mechanics
                    if !pose.mechanics.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Mechanics")
                                .font(.yogaHeadline())

                            VStack(alignment: .leading, spacing: 12) {
                                if !pose.mechanics.alignmentPrinciple.isEmpty {
                                    MechanicsRow(title: "Alignment Principle", content: pose.mechanics.alignmentPrinciple, icon: "arrow.up.and.down.and.arrow.left.and.right")
                                }
                                if !pose.mechanics.keyEngagement.isEmpty {
                                    MechanicsRow(title: "Key Engagement", content: pose.mechanics.keyEngagement, icon: "figure.strengthtraining.functional")
                                }
                                if !pose.mechanics.commonCorrection.isEmpty {
                                    MechanicsRow(title: "Common Correction", content: pose.mechanics.commonCorrection, icon: "exclamationmark.triangle")
                                }
                            }
                        }
                    }

                    // Sample Cues
                    if !pose.sampleCues.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Teaching Cues")
                                .font(.yogaHeadline())

                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(pose.sampleCues.enumerated()), id: \.offset) { index, cue in
                                    HStack(alignment: .top, spacing: 12) {
                                        Text("\(index + 1)")
                                            .font(.caption2)
                                            .fontWeight(.bold)
                                            .foregroundStyle(.white)
                                            .frame(width: 20, height: 20)
                                            .background(Color.yogaPrimary)
                                            .clipShape(Circle())

                                        Text(cue)
                                            .font(.subheadline)
                                    }
                                }
                            }
                        }
                    }

                    // Variations
                    if !pose.variations.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Variations")
                                .font(.yogaHeadline())

                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(pose.variations, id: \.self) { variation in
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: "circle.fill")
                                            .font(.system(size: 6))
                                            .foregroundStyle(Color.yogaPrimary)
                                            .padding(.top, 6)

                                        Text(variation)
                                            .font(.subheadline)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Pose Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onAdd(name, sanskrit)
                    } label: {
                        Label("Add", systemImage: "plus.circle.fill")
                    }
                }
            }
            .onAppear {
                name = pose.nameEnglish
                sanskrit = pose.nameSanskrit
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    onAdd(name, sanskrit)
                } label: {
                    Label("Add to Section", systemImage: "plus.circle.fill")
                        .font(.yogaHeadline())
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.yogaPrimary)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding()
                .background(.ultraThinMaterial)
            }
        }
    }
}

#Preview {
    PosePickerView(poses: MockPoseData.poses, onSelect: { _, name, _ in
        print("Selected: \(name)")
    })
}
