//
//  GuidedSequenceBuilderView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/28/26.
//

import SwiftUI

enum GuidedBuilderStep: Int, CaseIterable {
    case chooseStartingPoint
    case selectPoses
    case selectDuration
    case buildSections
}

enum StartingPointChoice: String, CaseIterable {
    case category = "Category"
    case peakPoses = "Peak Poses"
}

enum ClassDuration: Int, CaseIterable {
    case fifteen = 15
    case thirty = 30
    case fortyFive = 45
    case sixty = 60
    case seventyFive = 75

    var displayName: String {
        "\(rawValue) min"
    }

    var feel: String {
        switch self {
        case .fifteen: "A quick reset"
        case .thirty: "A short practice"
        case .fortyFive: "An express class"
        case .sixty: "A full class"
        case .seventyFive: "A long, unhurried class"
        }
    }
}

struct GuidedSequenceBuilderView: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: SequenceViewModel
    let poses: [Pose]
    var groupName: String = "My Sequences"
    var onSave: (() -> Void)?

    @State private var currentStep: GuidedBuilderStep = .chooseStartingPoint
    @State private var startingPointChoice: StartingPointChoice?
    @State private var selectedCategory: PoseCategory?
    @State private var selectedPoses: Set<String> = []
    @State private var selectedDuration: ClassDuration?
    @State private var sequence: YogaSequence
    @State private var currentSectionIndex: Int = 0
    @State private var showingPosePicker = false
    @State private var sequenceName: String = ""
    @State private var selectedPoseForDetail: Pose?
    @State private var cachedRecommendedPoses: [Pose] = []
    @State private var peakPoseTargetSectionIndex: Int?
    @State private var showingPeakSectionPicker = false
    @State private var autoPlacementMessage: String?
    /// The name filled in for them, replaced if they change their choices before naming it themselves
    @State private var lastSuggestedName: String?

    private let sectionNames = ["Integration", "Sun A", "Sun B", "Core", "Standing and Balance", "Hip and Spine", "Surrender"]

    init(viewModel: SequenceViewModel, poses: [Pose], groupName: String = "My Sequences", onSave: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.poses = poses
        self.groupName = groupName
        self.onSave = onSave
        _sequence = State(initialValue: YogaSequence(group: groupName))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Progress indicator
                progressIndicator

                // Content based on current step
                Group {
                    switch currentStep {
                    case .chooseStartingPoint:
                        startingPointView
                    case .selectPoses:
                        selectPosesView
                    case .selectDuration:
                        selectDurationView
                    case .buildSections:
                        buildSectionsView
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color.yogaSurface)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                if currentStep == .buildSections {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            saveSequence()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showingPosePicker) {
                PosePickerView(
                    poses: poses,
                    onSelect: { pose, _, _ in
                        addPoseWithAutoPlacement(pose)
                    },
                    allowMultiSelect: true,
                    onSelectMultiple: { selectedPoses in
                        for pose in selectedPoses {
                            addPoseWithAutoPlacement(pose)
                        }
                    }
                )
            }
            .sheet(item: $selectedPoseForDetail) { pose in
                PoseDetailSheet(pose: pose) { _, _ in
                    addPoseWithAutoPlacement(pose)
                    selectedPoseForDetail = nil
                }
            }
            .sheet(isPresented: $showingPeakSectionPicker) {
                peakSectionPickerView
            }
            .onChange(of: currentSectionIndex) { _, _ in
                updateRecommendedPoses()
            }
        }
    }

    private var navigationTitle: String {
        switch currentStep {
        case .chooseStartingPoint:
            return "Start With"
        case .selectPoses:
            return startingPointChoice == .peakPoses ? "Select Peak Poses" : "Select Category"
        case .selectDuration:
            return "Class Duration"
        case .buildSections:
            return "Build Sections"
        }
    }

    private var progressIndicator: some View {
        HStack(spacing: 8) {
            ForEach(GuidedBuilderStep.allCases, id: \.self) { step in
                Capsule()
                    .fill(step.rawValue <= currentStep.rawValue ? Color.yogaPrimary : Color(.systemGray4))
                    .frame(height: 4)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    // MARK: - Step 1: Choose Starting Point

    private var startingPointView: some View {
        VStack(spacing: 24) {
            Text("How would you like to begin building your sequence?")
                .font(.yogaTitle(22))
                .multilineTextAlignment(.center)
                .padding(.top, 20)
                .padding(.horizontal)

            VStack(spacing: 16) {
                StartingPointButton(
                    title: "By Category",
                    description: "Pick a focus like hips, balance or backbends, and get suggestions for every section",
                    isSelected: startingPointChoice == .category,
                    action: { startingPointChoice = .category }
                ) {
                    PoseFan(poses: categoryFanPoses)
                }

                StartingPointButton(
                    title: "By Peak Pose",
                    description: "Choose the pose you're building toward, and work up to it section by section",
                    isSelected: startingPointChoice == .peakPoses,
                    action: { startingPointChoice = .peakPoses }
                ) {
                    PeakPoseArt(pose: peakCoverPose)
                }
            }
            .padding(.horizontal)

            Spacer()

            Button {
                withAnimation {
                    currentStep = .selectPoses
                }
            } label: {
                Text("Continue")
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(startingPointChoice != nil ? Color.yogaPrimary : Color(.systemGray4))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(startingPointChoice == nil)
            .padding(.horizontal)
            .padding(.bottom)
        }
    }

    // MARK: - Step 2: Select Poses

    private var selectPosesView: some View {
        VStack(spacing: 0) {
            if startingPointChoice == .category {
                categorySelectionView
            } else {
                peakPosesSelectionView
            }
        }
    }

    private var categorySelectionView: some View {
        let covers = categoryCovers
        return VStack(spacing: 16) {
            Text("Select a category to focus on")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top)

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(PoseCategory.allCases, id: \.self) { category in
                        CategoryButton(
                            category: category,
                            coverPose: covers[category],
                            isSelected: selectedCategory == category,
                            poseCount: poses.filter { $0.categories.contains(category.rawValue) }.count
                        ) {
                            selectedCategory = category
                        }
                    }
                }
                .padding(.horizontal)
            }

            navigationButtons
        }
    }

    private var peakPosesSelectionView: some View {
        VStack(spacing: 16) {
            Text("Select one or more advanced poses for your peak")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(advancedPoses) { pose in
                        PoseSelectionRow(
                            pose: pose,
                            isSelected: selectedPoses.contains(pose.id)
                        ) {
                            togglePoseSelection(pose.id)
                        }
                    }
                }
                .padding(.horizontal)
            }

            if !selectedPoses.isEmpty {
                Text("\(selectedPoses.count) pose\(selectedPoses.count > 1 ? "s" : "") selected")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            navigationButtons
        }
    }

    private var advancedPoses: [Pose] {
        poses.filter { $0.difficulty == .advanced }
    }

    /// A photo for each category's card: a beginner pose from it if one has a photo, and one no other category shows
    private var categoryCovers: [PoseCategory: Pose] {
        let withPhotos = poses.filter { $0.imageURL.hasPrefix("http") }
        var covers: [PoseCategory: Pose] = [:]
        var used: Set<String> = []
        for category in PoseCategory.allCases {
            let inCategory = withPhotos.filter { $0.categories.contains(category.rawValue) }
            let unused = inCategory.filter { !used.contains($0.id) }
            if let cover = unused.first(where: { $0.difficulty == .beginner }) ?? unused.first ?? inCategory.first {
                covers[category] = cover
                used.insert(cover.id)
            }
        }
        return covers
    }

    /// Poses from three families, fanned on the "By Category" card
    private var categoryFanPoses: [Pose] {
        let covers = categoryCovers
        return [PoseCategory.standing, .hipOpener, .backbend].compactMap { covers[$0] }
    }

    /// A pose people build up to, on the "By Peak Pose" card
    private var peakCoverPose: Pose? {
        let withPhotos = advancedPoses.filter { $0.imageURL.hasPrefix("http") }
        for term in ["crow", "wheel", "headstand", "dancer"] {
            if let pose = PoseSearch.results(for: term, in: withPhotos).first {
                return pose
            }
        }
        return withPhotos.first
    }

    private func togglePoseSelection(_ poseId: String) {
        if selectedPoses.contains(poseId) {
            selectedPoses.remove(poseId)
        } else {
            selectedPoses.insert(poseId)
        }
    }

    // MARK: - Step 3: Select Duration

    private var selectDurationView: some View {
        VStack(spacing: 24) {
            Text("How long will your class be?")
                .font(.yogaHeadline())
                .padding(.top, 20)

            VStack(spacing: 12) {
                ForEach(ClassDuration.allCases, id: \.self) { duration in
                    DurationButton(
                        duration: duration,
                        isSelected: selectedDuration == duration
                    ) {
                        selectedDuration = duration
                    }
                }
            }
            .padding(.horizontal)

            Spacer()

            navigationButtons
        }
    }

    // MARK: - Step 4: Build Sections

    private var buildSectionsView: some View {
        VStack(spacing: 0) {
            // Sequence name, filled in for them so they can save anytime
            VStack(alignment: .leading, spacing: 4) {
                Text("Sequence name")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("Name your sequence", text: $sequenceName)
                    .font(.title3)
                    .fontWeight(.semibold)
            }
            .padding()
            .background(Color.yogaCardBackground)

            Divider()

            // Info banner
            if startingPointChoice == .peakPoses,
               let targetIndex = peakPoseTargetSectionIndex,
               currentSectionIndex == targetIndex {
                HStack {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.blue)
                    Text("Your peak poses have been added to \(sectionNames[targetIndex]). You can adjust them anytime.")
                        .font(.caption)
                }
                .padding()
                .background(Color.blue.opacity(0.1))
            }

            // Auto-placement toast
            if let message = autoPlacementMessage {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(message)
                        .font(.caption)
                }
                .padding(8)
                .background(Color.green.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal)
                .transition(.opacity)
            }

            // Section tabs
            sectionTabs

            // Current section content
            currentSectionContent

            Spacer()

            // Bottom navigation
            sectionNavigationButtons
        }
    }

    private var sectionTabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<sectionNames.count, id: \.self) { index in
                        Button {
                            currentSectionIndex = index
                        } label: {
                            VStack(spacing: 4) {
                                Text(sectionNames[index])
                                    .font(.subheadline)
                                    .fontWeight(currentSectionIndex == index ? .semibold : .regular)

                                Text("\(sequence.sections[safe: index]?.poses.count ?? 0) poses")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(currentSectionIndex == index ? Color.yogaPrimary.opacity(0.1) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(currentSectionIndex == index ? Color.yogaPrimary : .primary)
                        .id(index)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            // The section being built stays in view, as when Next Section moves past the edge
            .onChange(of: currentSectionIndex) { _, index in
                withAnimation { proxy.scrollTo(index, anchor: .center) }
            }
            .onAppear { proxy.scrollTo(currentSectionIndex, anchor: .center) }
        }
        .background(Color.yogaCardBackground)
    }

    private var currentSectionContent: some View {
        VStack(spacing: 16) {
            if let section = sequence.sections[safe: currentSectionIndex] {
                if section.poses.isEmpty {
                    emptySectionView
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(Array(section.poses.enumerated()), id: \.element.id) { index, poseEntry in
                                if let pose = poses.first(where: { $0.id == poseEntry.poseId }) {
                                    PoseRowInSection(
                                        pose: pose,
                                        onTap: {
                                            selectedPoseForDetail = pose
                                        },
                                        onDelete: {
                                            removePoseFromSection(poseEntry.id)
                                        },
                                        onMoveUp: index > 0 ? {
                                            withAnimation {
                                                sequence.sections[currentSectionIndex].poses.swapAt(index, index - 1)
                                            }
                                        } : nil,
                                        onMoveDown: index < section.poses.count - 1 ? {
                                            withAnimation {
                                                sequence.sections[currentSectionIndex].poses.swapAt(index, index + 1)
                                            }
                                        } : nil
                                    )
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }

            // Recommended poses
            recommendedPosesSection
        }
        .padding(.top)
    }

    /// Suggestions for the section peek out of a dashed outline, waiting to be added
    private var emptySectionView: some View {
        VStack(spacing: 12) {
            HStack(spacing: -14) {
                ForEach(cachedRecommendedPoses.prefix(3)) { pose in
                    PosePhoto(imageURL: pose.imageURL)
                        .frame(width: 58, height: 58)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(Color.yogaSurface, lineWidth: 3))
                }
            }

            Text("\(sectionNames[currentSectionIndex]) is empty")
                .font(.yogaHeadline())

            Text("Add a suggestion below or browse every pose. You can save anytime and finish it later.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.yogaPrimary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .padding(.horizontal)
    }

    private var recommendedPosesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Suggested Poses")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Spacer()

                Button("Browse All") {
                    showingPosePicker = true
                }
                .font(.subheadline)
            }
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(cachedRecommendedPoses.prefix(6)) { pose in
                        RecommendedPoseCard(
                            pose: pose,
                            onTap: {
                                selectedPoseForDetail = pose
                            },
                            onAdd: {
                                addPoseWithAutoPlacement(pose)
                            }
                        )
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical)
        .background(Color.yogaCardBackground)
    }

    private func categoriesForSection(_ index: Int) -> [PoseCategory] {
        switch index {
        case 0: return [.seated, .restorative, .prone]          // Integration
        case 1: return [.standing, .forwardBend]                // Sun A
        case 2: return [.standing, .backbend]                   // Sun B
        case 3: return [.core, .prone]                          // Core
        case 4: return [.standing, .balance, .armBalance]       // Standing and Balance
        case 5: return [.hipOpener, .twist, .inversion, .bind]  // Hip and Spine
        case 6: return [.restorative, .seated, .forwardBend]    // Surrender
        default: return PoseCategory.allCases
        }
    }

    private func generateRecommendedPoses() -> [Pose] {
        let sectionCategories = categoriesForSection(currentSectionIndex)
        let categoryStrings = sectionCategories.map { $0.rawValue }

        var sectionPoses: [Pose]
        // A category picked before switching to peak poses doesn't count
        if startingPointChoice == .category, let category = selectedCategory {
            sectionPoses = poses.filter { pose in
                pose.categories.contains(category.rawValue) ||
                pose.categories.contains(where: { categoryStrings.contains($0) })
            }
        } else {
            sectionPoses = poses.filter { pose in
                pose.categories.contains(where: { categoryStrings.contains($0) })
            }
        }

        if sectionPoses.count < 6 {
            sectionPoses = poses
        }

        return Array(sectionPoses.shuffled().prefix(10))
    }

    private func updateRecommendedPoses() {
        cachedRecommendedPoses = generateRecommendedPoses()
    }

    private var sectionNavigationButtons: some View {
        HStack(spacing: 16) {
            if currentSectionIndex > 0 {
                Button {
                    withAnimation {
                        currentSectionIndex -= 1
                    }
                } label: {
                    HStack {
                        Image(systemName: "chevron.left")
                        Text("Previous")
                    }
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.systemGray5))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            if currentSectionIndex < sectionNames.count - 1 {
                Button {
                    withAnimation {
                        currentSectionIndex += 1
                    }
                } label: {
                    HStack {
                        Text("Next Section")
                        Image(systemName: "chevron.right")
                    }
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.yogaPrimary)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            } else {
                Button(action: saveSequence) {
                    Text("Save Sequence")
                        .font(.yogaHeadline())
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.yogaPrimary)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding()
        .background(Color.yogaCardBackground)
    }

    private var navigationButtons: some View {
        HStack(spacing: 16) {
            Button {
                withAnimation {
                    goToPreviousStep()
                }
            } label: {
                HStack {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
                .font(.yogaHeadline())
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color(.systemGray5))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Button {
                withAnimation {
                    goToNextStep()
                }
            } label: {
                Text("Continue")
                    .font(.yogaHeadline())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(canProceed ? Color.yogaPrimary : Color(.systemGray4))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(!canProceed)
        }
        .padding()
    }

    private var canProceed: Bool {
        switch currentStep {
        case .chooseStartingPoint:
            return startingPointChoice != nil
        case .selectPoses:
            if startingPointChoice == .category {
                return selectedCategory != nil
            } else {
                return !selectedPoses.isEmpty
            }
        case .selectDuration:
            return selectedDuration != nil
        case .buildSections:
            return true
        }
    }

    private func goToPreviousStep() {
        if let previousStep = GuidedBuilderStep(rawValue: currentStep.rawValue - 1) {
            currentStep = previousStep
        }
    }

    private func goToNextStep() {
        if let nextStep = GuidedBuilderStep(rawValue: currentStep.rawValue + 1) {
            if nextStep == .buildSections {
                if startingPointChoice == .peakPoses && peakPoseTargetSectionIndex == nil {
                    showingPeakSectionPicker = true
                    return
                }
                initializeSections()
            }
            currentStep = nextStep
        }
    }

    private func initializeSections() {
        var sections: [YogaSection] = sectionNames.map { YogaSection(name: $0) }

        // If peak poses were selected, add them to the chosen section
        if startingPointChoice == .peakPoses, let targetIndex = peakPoseTargetSectionIndex {
            let peakPoseEntries = selectedPoses.map { id in poses.first { $0.id == id }.map(PoseEntry.init(adding:)) ?? PoseEntry(poseId: id) }
            sections[targetIndex].poses = peakPoseEntries
        }

        sequence = YogaSequence(sections: sections, group: groupName)
        updateRecommendedPoses()

        if sequenceName.isEmpty || sequenceName == lastSuggestedName {
            sequenceName = suggestedName
            lastSuggestedName = suggestedName
        }
    }

    /// A name to start from, as in "45-Minute Hip Opener Flow"
    private var suggestedName: String {
        let length = selectedDuration.map { "\($0.rawValue)-Minute " } ?? ""
        if startingPointChoice == .peakPoses, let peak = poses.first(where: { selectedPoses.contains($0.id) }) {
            return "\(length)Flow to \(peak.nameEnglish)"
        }
        if let category = selectedCategory {
            return "\(length)\(category.displayName) Flow"
        }
        return "\(length)Yoga Flow"
    }

    private func addPoseToCurrentSection(_ pose: Pose) {
        guard currentSectionIndex < sequence.sections.count else { return }
        let poseEntry = PoseEntry(adding: pose)
        withAnimation {
            sequence.sections[currentSectionIndex].poses.append(poseEntry)
        }
    }

    private func addPoseWithAutoPlacement(_ pose: Pose) {
        guard startingPointChoice == .category else {
            addPoseToCurrentSection(pose)
            return
        }

        if let autoIndex = bestSectionIndex(for: pose), autoIndex < sequence.sections.count {
            let poseEntry = PoseEntry(adding: pose)
            withAnimation {
                sequence.sections[autoIndex].poses.append(poseEntry)
            }
            if autoIndex != currentSectionIndex {
                autoPlacementMessage = "Added to \(sectionNames[autoIndex])"
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    withAnimation { autoPlacementMessage = nil }
                }
            }
        } else {
            addPoseToCurrentSection(pose)
        }
    }

    private func bestSectionIndex(for pose: Pose) -> Int? {
        let categoryToSection: [String: Int] = [
            PoseCategory.seated.rawValue: 0,
            PoseCategory.restorative.rawValue: 6,
            PoseCategory.standing.rawValue: 4,
            PoseCategory.balance.rawValue: 4,
            PoseCategory.core.rawValue: 3,
            PoseCategory.prone.rawValue: 3,
            PoseCategory.hipOpener.rawValue: 5,
            PoseCategory.twist.rawValue: 5,
            PoseCategory.backbend.rawValue: 2,
            PoseCategory.forwardBend.rawValue: 1,
            PoseCategory.chest.rawValue: 2,
            PoseCategory.armBalance.rawValue: 4,
            PoseCategory.inversion.rawValue: 5,
            PoseCategory.bind.rawValue: 5,
        ]

        if let category = selectedCategory, pose.categories.contains(category.rawValue) {
            return categoryToSection[category.rawValue]
        }

        for cat in pose.categories {
            if let sectionIdx = categoryToSection[cat] {
                return sectionIdx
            }
        }

        return nil
    }

    private var peakSectionPickerView: some View {
        NavigationStack {
            List {
                ForEach(Array(sectionNames.enumerated()), id: \.offset) { index, name in
                    Button {
                        peakPoseTargetSectionIndex = index
                        showingPeakSectionPicker = false
                        initializeSections()
                        currentStep = .buildSections
                    } label: {
                        HStack {
                            Text(name)
                                .font(.subheadline)
                            Spacer()
                            if peakPoseTargetSectionIndex == index {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.yogaPrimary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Place Peak Poses In")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }

    private func removePoseFromSection(_ poseEntryId: String) {
        guard currentSectionIndex < sequence.sections.count else { return }
        withAnimation {
            sequence.sections[currentSectionIndex].poses.removeAll { $0.id == poseEntryId }
        }
    }

    /// Saves whatever is there so far; empty sections stay, to fill in later
    private func saveSequence() {
        let name = sequenceName.trimmingCharacters(in: .whitespacesAndNewlines)
        sequence.name = name.isEmpty ? suggestedName : name
        if let duration = selectedDuration {
            sequence.targetDuration = duration.rawValue * 60
        }
        viewModel.addSequence(sequence)
        onSave?()
        dismiss()
    }
}

// MARK: - Helper Views

struct StartingPointButton<Artwork: View>: View {
    let title: String
    let description: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.yogaTitle(20))
                            .foregroundStyle(.primary)
                        if isSelected {
                            SelectedBadge()
                        }
                    }

                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                artwork()
                    .frame(width: 124, height: 124)
            }
            .padding(16)
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(isSelected ? Color.yogaPrimary : Color.primary.opacity(0.08), lineWidth: isSelected ? 2.5 : 1)
            }
            .yogaCardShadow()
        }
        .buttonStyle(.plain)
    }
}

/// Three pose photos fanned like a hand of cards, for choosing by category
struct PoseFan: View {
    let poses: [Pose]

    private let angles: [Double] = [-15, 13, 0]
    private let offsets: [CGSize] = [CGSize(width: -34, height: 10), CGSize(width: 34, height: 10), CGSize(width: 0, height: -6)]

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Group {
                    if let pose = poses[safe: index] {
                        PosePhoto(imageURL: pose.imageURL)
                    } else {
                        Color.yogaPrimary.opacity(0.12 + Double(index) * 0.06)
                    }
                }
                .frame(width: 66, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.yogaCardBackground, lineWidth: 3)
                }
                .shadow(color: .black.opacity(0.16), radius: 6, y: 3)
                .rotationEffect(.degrees(angles[index]))
                .offset(offsets[index])
            }
        }
    }
}

/// A peak pose inside rings, like a summit to work toward
struct PeakPoseArt: View {
    let pose: Pose?

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .strokeBorder(
                        (ring == 1 ? Color.yogaSecondary : Color.yogaPrimary).opacity(0.45 - Double(ring) * 0.12),
                        lineWidth: 1.5
                    )
                    .frame(width: 84 + CGFloat(ring) * 20, height: 84 + CGFloat(ring) * 20)
            }

            Group {
                if let pose {
                    PosePhoto(imageURL: pose.imageURL)
                } else {
                    Color.yogaPrimary.opacity(0.15)
                }
            }
            .frame(width: 78, height: 78)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.yogaCardBackground, lineWidth: 3))
            .shadow(color: .black.opacity(0.16), radius: 6, y: 3)

            Text("PEAK")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.yogaPrimary, in: Capsule())
                .offset(y: 42)
        }
    }
}

/// The check on a chosen card
private struct SelectedBadge: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.caption.weight(.heavy))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Color.yogaPrimary, in: Circle())
            .overlay(Circle().strokeBorder(Color.yogaCardBackground, lineWidth: 2))
    }
}

struct CategoryButton: View {
    let category: PoseCategory
    let coverPose: Pose?
    let isSelected: Bool
    let poseCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let coverPose {
                        PosePhoto(imageURL: coverPose.imageURL)
                    } else {
                        Color.yogaPrimary.opacity(0.12)
                    }
                }
                .frame(height: 96)
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayName)
                        .font(.yogaHeadline(15))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text("\(poseCount) poses")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Color.yogaPrimary : Color.primary.opacity(0.08), lineWidth: isSelected ? 2.5 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    SelectedBadge()
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct PoseSelectionRow: View {
    let pose: Pose
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                PoseImageView(imageURL: pose.imageURL, size: 44, cornerRadius: 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(pose.nameEnglish)
                        .font(.subheadline)
                        .fontWeight(.medium)

                    Text(pose.nameSanskrit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.yogaPrimary : .secondary)
            }
            .padding()
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

struct DurationButton: View {
    let duration: ClassDuration
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                ClockRing(minutes: duration.rawValue, isSelected: isSelected)
                    .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    Text(duration.displayName)
                        .font(.yogaHeadline())
                    Text(duration.feel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isSelected {
                    SelectedBadge()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(isSelected ? Color.yogaPrimary.opacity(0.08) : Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Color.yogaPrimary : Color.primary.opacity(0.08), lineWidth: isSelected ? 2.5 : 1)
            }
        }
        .buttonStyle(.plain)
    }
}

/// The class length on a clock face: a quarter of the ring for 15 minutes, all of it for an hour, and a second
/// lap beyond that
private struct ClockRing: View {
    let minutes: Int
    let isSelected: Bool

    var body: some View {
        let hours = Double(minutes) / 60
        ZStack {
            Circle()
                .stroke(Color.yogaPrimary.opacity(0.14), lineWidth: 6)
            Circle()
                .trim(from: 0, to: min(hours, 1))
                .stroke(Color.yogaPrimary.opacity(isSelected ? 1 : 0.7), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if hours > 1 {
                Circle()
                    .trim(from: 0, to: hours - 1)
                    .stroke(Color.yogaSecondary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(3)
    }
}

struct PoseRowInSection: View {
    let pose: Pose
    let onTap: () -> Void
    let onDelete: () -> Void
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            // Move up/down buttons
            VStack(spacing: 4) {
                Button {
                    onMoveUp?()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption)
                        .foregroundStyle(onMoveUp != nil ? Color.yogaPrimary : Color(.systemGray4))
                }
                .disabled(onMoveUp == nil)

                Button {
                    onMoveDown?()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundStyle(onMoveDown != nil ? Color.yogaPrimary : Color(.systemGray4))
                }
                .disabled(onMoveDown == nil)
            }
            .buttonStyle(.plain)

            // Tappable area for details
            Button(action: onTap) {
                HStack(spacing: 12) {
                    PoseImageView(imageURL: pose.imageURL, size: 40, cornerRadius: 8)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(pose.nameEnglish)
                            .font(.subheadline)
                            .fontWeight(.medium)

                        Text(pose.categoriesDisplayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red)
            }
        }
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct RecommendedPoseCard: View {
    let pose: Pose
    let onTap: () -> Void
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            // Tappable area for details
            Button(action: onTap) {
                VStack(spacing: 8) {
                    PoseImageView(imageURL: pose.imageURL, size: 60, cornerRadius: 12)

                    Text(pose.nameEnglish)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .buttonStyle(.plain)

            // Add button
            Button(action: onAdd) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.yogaPrimary)
            }
        }
        .frame(width: 100)
        .padding()
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Array Extension

extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

#Preview {
    GuidedSequenceBuilderView(viewModel: SequenceViewModel(), poses: MockPoseData.poses)
}
