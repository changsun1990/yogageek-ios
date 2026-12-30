//
//  NewSequenceOptionsView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/28/26.
//

import SwiftUI

enum SequenceCreationOption: Identifiable {
    case guided
    case selfCreate
    case copyExisting
    case fromTemplate

    var id: Self { self }
}

struct NewSequenceOptionsView: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: SequenceViewModel
    let poses: [Pose]
    var groupName: String = "My Sequences"
    var communityViewModel: CommunityViewModel?

    @State private var selectedOption: SequenceCreationOption?
    @State private var shouldDismissAfterSave = false
    @State private var library = TemplateLibrary.shared

    private var templateDescription: String {
        if !viewModel.templates.isEmpty {
            return "Start from one of your saved templates or one of YogaGeek's"
        }
        if !library.templates.isEmpty {
            return "Start from one of YogaGeek's ready-made sequences"
        }
        return "Save a sequence as a template in My Sequences to start new ones from it"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("How would you like to create your sequence?")
                        .font(.yogaTitle(22))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                        .padding(.horizontal)

                    VStack(spacing: 14) {
                        OptionCard(
                            title: "Guided Creation",
                            description: "Let YogaGeek guide you step by step, by category or peak pose",
                            isUnavailable: false,
                            action: { selectedOption = .guided }
                        ) {
                            GuidedPathArt(poses: photoPoses(named: ["mountain", "warrior ii", "crow"]))
                        }

                        OptionCard(
                            title: "Build From Scratch",
                            description: "Create your own sections and add poses manually",
                            isUnavailable: false,
                            action: { selectedOption = .selfCreate }
                        ) {
                            BlankCanvasArt(pose: photoPoses(named: ["tree"]).first)
                        }

                        OptionCard(
                            title: "Copy From Existing",
                            description: viewModel.sequences.isEmpty
                                ? "Save a sequence first, then start new ones from its sections"
                                : "Start with sections from your existing sequences",
                            isUnavailable: viewModel.sequences.isEmpty,
                            action: { selectedOption = .copyExisting }
                        ) {
                            StackedSequencesArt(poses: copyArtPoses)
                        }

                        OptionCard(
                            title: "From Template",
                            description: templateDescription,
                            isUnavailable: viewModel.templates.isEmpty && library.templates.isEmpty,
                            action: { selectedOption = .fromTemplate }
                        ) {
                            TemplateArt(poses: templateArtPoses)
                        }
                    }
                }
                .padding()
            }
            .background(Color.yogaSurface)
            .navigationTitle("New Sequence")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .task {
                await library.load()
            }
            .fullScreenCover(item: $selectedOption, onDismiss: {
                if shouldDismissAfterSave {
                    dismiss()
                }
            }) { option in
                switch option {
                case .guided:
                    GuidedSequenceBuilderView(
                        viewModel: viewModel,
                        poses: poses,
                        groupName: groupName,
                        onSave: {
                            shouldDismissAfterSave = true
                        }
                    )
                case .selfCreate:
                    SequenceEditorView(
                        viewModel: viewModel,
                        poses: poses,
                        communityViewModel: communityViewModel,
                        sequence: viewModel.createNewSequence(inGroup: groupName),
                        isNew: true,
                        onSave: {
                            shouldDismissAfterSave = true
                        }
                    )
                case .copyExisting:
                    CopyFromExistingView(
                        viewModel: viewModel,
                        poses: poses,
                        groupName: groupName,
                        communityViewModel: communityViewModel,
                        onSave: {
                            shouldDismissAfterSave = true
                        }
                    )
                case .fromTemplate:
                    TemplatePickerView(
                        viewModel: viewModel,
                        poses: poses,
                        groupName: groupName,
                        communityViewModel: communityViewModel,
                        onSave: {
                            shouldDismissAfterSave = true
                        }
                    )
                }
            }
        }
    }

    // MARK: - Artwork

    private var posesWithPhotos: [Pose] {
        poses.filter { $0.imageURL.hasPrefix("http") }
    }

    /// Library poses with photos found by name, a different one for each name, for the cards' artwork
    private func photoPoses(named names: [String]) -> [Pose] {
        let candidates = posesWithPhotos
        var picked: [Pose] = []
        for name in names {
            let match = PoseSearch.results(for: name, in: candidates).first { pose in !picked.contains { $0.id == pose.id } }
            if let match {
                picked.append(match)
            }
        }
        return picked
    }

    /// The poses of the given sequences, those with photos, in order
    private func photoPoses(in sequences: [YogaSequence]) -> [Pose] {
        let byId = Dictionary(posesWithPhotos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return sequences.flatMap { $0.sections.flatMap(\.poses) }.compactMap { byId[$0.poseId] }
    }

    /// Their own sequences' poses on the copy card when they have some
    private var copyArtPoses: [Pose] {
        let own = photoPoses(in: viewModel.sequences)
        return own.count >= 8 ? own : own + photoPoses(named: ["downward dog", "cobra", "child", "triangle", "pigeon", "bridge", "chair", "boat"])
    }

    /// Their first template's poses on the template card when they have one
    private var templateArtPoses: [Pose] {
        let own = photoPoses(in: Array(viewModel.templates.prefix(1)))
        return own.count >= 3 ? own : own + photoPoses(named: ["cat", "low lunge", "seated forward"])
    }
}

/// A way to start, drawn like guided creation's cards: a title and description with artwork beside them
struct OptionCard<Artwork: View>: View {
    let title: String
    let description: String
    /// Nothing to start from yet, as with no saved templates
    let isUnavailable: Bool
    let action: () -> Void
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.yogaTitle(20))
                        .foregroundStyle(isUnavailable ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if isUnavailable {
                        Text("None yet")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .clipShape(Capsule())
                            .foregroundStyle(.secondary)
                    }

                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                artwork()
                    .frame(width: 116, height: 112)
                    .saturation(isUnavailable ? 0 : 1)
                    .opacity(isUnavailable ? 0.45 : 1)
            }
            .padding(16)
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
            .yogaCardShadow()
        }
        .buttonStyle(PressableCardStyle())
        .disabled(isUnavailable)
    }
}

/// A card that sinks a little under the finger
struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Artwork

/// A pose photo with a white edge and a soft shadow, as on guided creation's cards
private struct FramedPhoto<S: InsettableShape>: View {
    let pose: Pose?
    let shape: S
    var border: CGFloat = 3

    var body: some View {
        Group {
            if let pose {
                PosePhoto(imageURL: pose.imageURL)
            } else {
                Color.yogaPrimary.opacity(0.15)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.yogaCardBackground, lineWidth: border))
        .shadow(color: .black.opacity(0.16), radius: 5, y: 3)
    }
}

/// Three poses climbing a dotted path, one step at a time, for guided creation
struct GuidedPathArt: View {
    let poses: [Pose]

    // The path, a curve rising from the bottom left to the top right
    private let start = CGPoint(x: 6, y: 106)
    private let control1 = CGPoint(x: 66, y: 112)
    private let control2 = CGPoint(x: 44, y: 6)
    private let end = CGPoint(x: 112, y: 6)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: start)
                path.addCurve(to: end, control1: control1, control2: control2)
            }
            .stroke(Color.yogaPrimary.opacity(0.75), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.5, 6]))

            ForEach(0..<3, id: \.self) { index in
                let size: CGFloat = index == 2 ? 46 : 38
                FramedPhoto(pose: poses[safe: index], shape: Circle())
                    .frame(width: size, height: size)
                    .position(point(at: [0.16, 0.5, 0.84][index]))
            }

            Image(systemName: "sparkles")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.yogaSecondary)
                .position(x: 22, y: 22)
        }
        .frame(width: 116, height: 112)
    }

    /// The point a fraction `t` of the way along the curve
    private func point(at t: CGFloat) -> CGPoint {
        let u = 1 - t
        let x = u * u * u * start.x + 3 * u * u * t * control1.x + 3 * u * t * t * control2.x + t * t * t * end.x
        let y = u * u * u * start.y + 3 * u * u * t * control1.y + 3 * u * t * t * control2.y + t * t * t * end.y
        return CGPoint(x: x, y: y)
    }
}

/// An empty dashed page with a plus, and a pose about to land on it, for building from scratch
struct BlankCanvasArt: View {
    let pose: Pose?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.yogaCardBackground)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.yogaPrimary.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                }
                .frame(width: 74, height: 94)
                .rotationEffect(.degrees(-6))
                .offset(x: -12)

            Image(systemName: "plus")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Color.yogaPrimary, in: Circle())
                .offset(x: -14, y: -4)

            FramedPhoto(pose: pose, shape: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(width: 46, height: 58)
                .rotationEffect(.degrees(11))
                .offset(x: 32, y: 26)
        }
    }
}

/// Two of their sequences stacked like cards, for copying from one
struct StackedSequencesArt: View {
    let poses: [Pose]

    var body: some View {
        ZStack {
            miniSequence(Array(poses.dropFirst(4).prefix(4)))
                .rotationEffect(.degrees(-10))
                .offset(x: -14, y: -6)

            miniSequence(Array(poses.prefix(4)))
                .rotationEffect(.degrees(5))
                .offset(x: 12, y: 4)

            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color.yogaSecondary, in: Circle())
                .overlay(Circle().strokeBorder(Color.yogaCardBackground, lineWidth: 2))
                .offset(x: 42, y: 42)
        }
    }

    /// A sequence card: four of its poses in a grid
    private func miniSequence(_ poses: [Pose]) -> some View {
        VStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<2, id: \.self) { column in
                        Group {
                            if let pose = poses[safe: row * 2 + column] {
                                PosePhoto(imageURL: pose.imageURL)
                            } else {
                                Color.yogaPrimary.opacity(0.15)
                            }
                        }
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
        }
        .padding(6)
        .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
    }
}

/// A saved layout with a bookmark ribbon: a few poses, each with its lines of notes, for starting from a template
struct TemplateArt: View {
    let poses: [Pose]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: 7) {
                    FramedPhoto(pose: poses[safe: index], shape: Circle(), border: 2)
                        .frame(width: 22, height: 22)

                    VStack(alignment: .leading, spacing: 4) {
                        Capsule()
                            .fill(Color.primary.opacity(0.16))
                            .frame(width: index == 1 ? 30 : 38, height: 5)
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                            .frame(width: index == 1 ? 22 : 26, height: 5)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(width: 88, height: 104, alignment: .leading)
        .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 22))
                .foregroundStyle(Color.yogaSecondary)
                .offset(x: -8, y: -4)
        }
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
        .rotationEffect(.degrees(4))
    }
}

#Preview {
    NewSequenceOptionsView(viewModel: SequenceViewModel(), poses: MockPoseData.poses)
}
