//
//  PoseDetailView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI
import AVFoundation

struct PoseDetailView: View {
    let pose: Pose
    let poses: [Pose]
    var sequenceViewModel: SequenceViewModel
    var onShowMySequences: () -> Void = {}

    @Environment(\.account) private var account
    @State private var library = TemplateLibrary.shared
    @State private var showingAddToSequence = false
    @State private var premiumAction: PremiumAction?
    @State private var showingConfirmation = false
    @State private var confirmationMessage = ""
    @State private var showingFullscreenImage = false
    @State private var speechSynthesizer = AVSpeechSynthesizer()
    @State private var audioPlayer: AVPlayer?
    @State private var pronunciationTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Hero Image
                VStack(spacing: 16) {
                    PoseImageView(imageURL: pose.imageURL, size: nil, maxSize: 300, cornerRadius: 16)
                        .frame(maxWidth: .infinity)
                        .onTapGesture {
                            showingFullscreenImage = true
                        }

                    VStack(spacing: 4) {
                        Text(pose.nameEnglish)
                            .font(.yogaTitle())

                        Text(pose.nameSanskrit)
                            .font(.title3)
                            .foregroundStyle(.secondary)

                        if !pose.pronunciation.isEmpty {
                            Button {
                                playPronunciation()
                            } label: {
                                HStack(spacing: 6) {
                                    Text(pose.pronunciation)
                                        .italic()
                                    Image(systemName: "speaker.wave.2.fill")
                                        .foregroundStyle(Color.yogaPrimary)
                                }
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Hear pronunciation of \(pose.nameSanskrit)")
                        }
                    }

                    HStack(spacing: 12) {
                        Label(pose.categoriesDisplayName, systemImage: "tag")
                        Label(pose.difficulty.displayName, systemImage: "chart.bar")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    // Add to Sequence Button
                    Button {
                        // Sequences belong to an account, so a guest signs in first; after subscribing,
                        // the add sheet opens right away
                        account.require {
                            if SubscriptionService.shared.isPremium {
                                showingAddToSequence = true
                            } else {
                                premiumAction = PremiumAction { showingAddToSequence = true }
                            }
                        }
                    } label: {
                        Label("Add to Sequence", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.yogaPrimary)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // A sequence made with the pose, when a template has it
                    if SearchSequence.make(with: pose, templates: library.templates) != nil {
                        NavigationLink {
                            SearchSequenceView(pose: pose, poses: poses, sequenceViewModel: sequenceViewModel, onShowMySequences: onShowMySequences)
                        } label: {
                            MakeSequenceCard(
                                title: "Make a sequence with \(pose.nameEnglish)",
                                subtitle: "From YogaGeek's templates that have it, a whole section at a time"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)

                Divider()

                // Description
                if !pose.description.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Description", systemImage: "text.alignleft")

                        Text(pose.description)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                }

                // Benefits
                if !pose.benefit.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Benefits", systemImage: "heart.fill")

                        Text(pose.benefit)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                }

                // Muscle Groups
                if !pose.muscleGroups.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Muscle Groups", systemImage: "figure.strengthtraining.traditional")

                        MuscleGroupList(muscles: pose.muscleGroups)
                    }
                    .padding(.horizontal)
                }

                // Mechanics
                if !pose.mechanics.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Mechanics", systemImage: "gearshape.2")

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
                    .padding(.horizontal)
                }

                // Sample Cues
                if !pose.sampleCues.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Teaching Cues", systemImage: "quote.bubble")

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(pose.sampleCues.enumerated()), id: \.offset) { index, cue in
                                HStack(alignment: .top, spacing: 12) {
                                    Text("\(index + 1)")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundStyle(.white)
                                        .frame(width: 24, height: 24)
                                        .background(Color.yogaPrimary)
                                        .clipShape(Circle())

                                    Text(cue)
                                        .font(.body)
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                // Variations
                if !pose.variations.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Variations", systemImage: "arrow.triangle.branch")

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(pose.variations, id: \.self) { variation in
                                if let matchingPose = findPose(named: variation) {
                                    // Tappable variation - links to existing pose
                                    NavigationLink(value: matchingPose) {
                                        HStack(alignment: .center, spacing: 12) {
                                            Image(systemName: "arrow.right.circle.fill")
                                                .font(.system(size: 16))
                                                .foregroundStyle(Color.yogaPrimary)

                                            Text(variation)
                                                .font(.body)
                                                .foregroundStyle(.primary)

                                            Spacer()

                                            Image(systemName: "chevron.right")
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                        }
                                        .padding(10)
                                        .background(Color.yogaCardBackground)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    // Non-tappable variation - not in Firestore
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: "circle.fill")
                                            .font(.system(size: 6))
                                            .foregroundStyle(Color.yogaPrimary)
                                            .padding(.top, 6)

                                        Text(variation)
                                            .font(.body)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                Spacer().frame(height: 32)
            }
            .padding(.top)
        }
        .navigationBarTitleDisplayMode(.inline)
        .paywallSheet(for: $premiumAction)
        .sheet(isPresented: $showingAddToSequence) {
            AddToSequenceView(pose: pose, poses: poses, viewModel: sequenceViewModel) { sequenceName, sectionName in
                confirmationMessage = "Added to \(sectionName) in \(sequenceName)"
                showingConfirmation = true
            }
        }
        .overlay(alignment: .top) {
            if showingConfirmation {
                confirmationBanner
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                            withAnimation {
                                showingConfirmation = false
                            }
                        }
                    }
            }
        }
        .animation(.easeInOut, value: showingConfirmation)
        .fullScreenCover(isPresented: $showingFullscreenImage) {
            FullscreenImageView(imageURL: pose.imageURL, poseName: pose.nameEnglish)
        }
        .task {
            await library.load()
        }
        .onDisappear {
            if pronunciationTask != nil {
                stopPronunciation()
            }
        }
    }

    private func playPronunciation() {
        pronunciationTask?.cancel()
        pronunciationTask = Task {
            // The app's default audio is muted when the phone is on silent; a tapped
            // pronunciation should play anyway, with any music lowered underneath
            try? await AudioSessionQueue.perform { session in
                guard session.category != .playAndRecord else { return }
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
                try session.setActive(true)
            }
            guard !Task.isCancelled else { return }

            // Prefer the recorded clip; the on-device voice covers poses without one
            if !pose.pronunciationAudioURL.isEmpty, let url = URL(string: pose.pronunciationAudioURL) {
                speechSynthesizer.stopSpeaking(at: .immediate)
                let player = AVPlayer(url: url)
                audioPlayer = player
                player.play()
                // Paused once it has played to the end (or couldn't load)
                while !Task.isCancelled && player.timeControlStatus != .paused {
                    try? await Task.sleep(for: .milliseconds(100))
                }
            } else {
                speakPronunciation()
                while !Task.isCancelled && speechSynthesizer.isSpeaking {
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
            // A newer tap carries on with the audio as it is
            guard !Task.isCancelled else { return }
            restoreOtherAudio()
            pronunciationTask = nil
        }
    }

    private func stopPronunciation() {
        pronunciationTask?.cancel()
        pronunciationTask = nil
        speechSynthesizer.stopSpeaking(at: .immediate)
        audioPlayer?.pause()
        restoreOtherAudio()
    }

    /// Brings music lowered for the pronunciation back up
    private func restoreOtherAudio() {
        AudioSessionQueue.enqueue { session in
            guard session.category != .playAndRecord else { return }
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func speakPronunciation() {
        speechSynthesizer.stopSpeaking(at: .immediate)

        // Lowercase so stressed syllables like "DAH" aren't spelled out letter by letter
        let utterance = AVSpeechUtterance(string: pose.pronunciation.lowercased())
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.8
        // Same voice choice as practice mode: highest-quality installed en-US voice
        utterance.voice = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-US" }
            .max(by: { $0.quality.rawValue < $1.quality.rawValue })
            ?? AVSpeechSynthesisVoice(language: "en-US")

        speechSynthesizer.speak(utterance)
    }

    // Find the other pose a variation refers to. Variations name poses as "English Name (Sanskrit)",
    // sometimes shortened or with a note in place of the Sanskrit
    private func findPose(named variation: String) -> Pose? {
        let text = variation.lowercased()
        let others = poses.filter { $0.id != pose.id }
        let othersNames = others.map { ($0, Self.names(of: $0)) }

        // 1. Starts with a pose's name, alone or followed by parentheses. The longest name wins
        // ("Warrior III" over "Warrior I"), and the Sanskrit tells apart poses sharing a name
        var named: [Pose] = []
        var namedLength = 0
        for (candidate, names) in othersNames {
            for name in names where text == name || text.hasPrefix(name + " (") {
                if name.count > namedLength {
                    named = [candidate]
                    namedLength = name.count
                } else if name.count == namedLength && !named.contains(where: { $0.id == candidate.id }) {
                    named.append(candidate)
                }
            }
        }
        if let first = named.first {
            return named.first { !$0.nameSanskrit.isEmpty && text.contains($0.nameSanskrit.lowercased()) } ?? first
        }

        // 2. Sanskrit in parentheses that only one pose has
        let bySanskrit = others.filter { candidate in
            let sanskrit = candidate.nameSanskrit.lowercased()
            return !sanskrit.isEmpty && sanskrit != "n/a" && text.contains("(\(sanskrit))")
        }
        if bySanskrit.count == 1 {
            return bySanskrit[0]
        }

        // 3. A name missing its last word ("Tabletop" for Tabletop Pose), unless that word is
        // a variant letter or numeral like the "D" or "II" that sets poses apart
        let english = text.components(separatedBy: " (")[0]
        let shortened = othersNames.filter { _, names in
            names.contains { name in
                guard name.hasPrefix(english + " ") else { return false }
                let rest = name.dropFirst(english.count + 1)
                return !rest.contains(" ") && rest.range(of: "^([a-d]|[ivx]+)$", options: .regularExpression) == nil
            }
        }.map(\.0)
        if let match = shortened.min(by: { $0.nameEnglish.count < $1.nameEnglish.count }) {
            return match
        }

        // 4. The longest pose name in the text, unless it describes this pose ("Tree Pose with hands in mudra").
        // Sanskrit in the text that isn't the pose's marks a different pose ("...with Hands on Hips (Prasarita Padottanasana B)")
        if Self.names(of: pose).contains(where: { Self.text(text, containsWords: $0) }) {
            return nil
        }
        let ownSanskrit = Self.sanskritNote(in: text)
        return others
            .filter { candidate in
                guard Self.text(text, containsWords: candidate.nameEnglish.lowercased()) else { return false }
                let sanskrit = candidate.nameSanskrit.lowercased() == "n/a" ? "" : Self.letters(of: candidate.nameSanskrit)
                guard let ownSanskrit, !sanskrit.isEmpty else { return true }
                return ownSanskrit.contains(sanskrit) || sanskrit.contains(ownSanskrit)
            }
            .max { $0.nameEnglish.count < $1.nameEnglish.count }
    }

    /// A pose's lowercased name, plus the name without its notes, like "(Tiger Curl)" or the "(Prayer Twist)"
    /// in "Revolved Chair (Prayer Twist) Pose", which variations often leave out
    private static func names(of pose: Pose) -> [String] {
        let name = pose.nameEnglish.lowercased()
        var names = [name]
        if name.hasSuffix(")"), let note = name.range(of: " (", options: .backwards) {
            names.append(String(name[..<note.lowerBound]))
        }
        var depth = 0
        let withoutNotes = String(name.filter { character in
            if character == "(" { depth += 1 } else if character == ")" { depth = max(depth - 1, 0) } else { return depth == 0 }
            return false
        }).split(separator: " ").joined(separator: " ")
        if !names.contains(withoutNotes) {
            names.append(withoutNotes)
        }
        return names
    }

    /// The Sanskrit in a variation's first parentheses, as letters only, when there is some
    private static func sanskritNote(in text: String) -> String? {
        guard let open = text.firstIndex(of: "("), let close = text[open...].firstIndex(of: ")") else { return nil }
        let note = text[text.index(after: open)..<close]
        return note.contains("asana") ? letters(of: String(note)) : nil
    }

    private static func letters(of text: String) -> String {
        String(text.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }

    /// Whether the phrase appears as whole words, so "Warrior I" isn't found in "Warrior III"
    private static func text(_ text: String, containsWords phrase: String) -> Bool {
        text.contains(phrase) &&
            text.range(of: #"(?<!\w)"# + NSRegularExpression.escapedPattern(for: phrase) + #"(?!\w)"#, options: .regularExpression) != nil
    }

    private var confirmationBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.white)

            Text(confirmationMessage)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.white)
        }
        .padding()
        .background(Color.green)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .yogaFloatingShadow()
        .padding(.horizontal)
        .padding(.top, 8)
    }
}

struct SectionHeader: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.yogaHeadline())
    }
}

struct MechanicsRow: View {
    let title: String
    let content: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.primary)

            Text(content)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.yogaPrimary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// Muscle groups as a two-column list of tiles; a row grows to fit its longer name
struct MuscleGroupList: View {
    let muscles: [String]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: muscles.count, by: 2)), id: \.self) { start in
                HStack(spacing: 8) {
                    tile(muscles[start])
                    if start + 1 < muscles.count {
                        tile(muscles[start + 1])
                    } else {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func tile(_ muscle: String) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.yogaPrimary)
                .frame(width: 6, height: 6)

            Text(muscle)
                .font(.subheadline)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.yogaPrimary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct FullscreenImageView: View {
    let imageURL: String
    let poseName: String
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ZStack {
                    Color.black.ignoresSafeArea()

                    if imageURL.hasPrefix("http://") || imageURL.hasPrefix("https://") {
                        AsyncImage(url: URL(string: imageURL)) { phase in
                            switch phase {
                            case .empty:
                                ProgressView()
                                    .tint(.white)
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .scaleEffect(scale)
                                    .offset(offset)
                                    .gesture(
                                        MagnificationGesture()
                                            .onChanged { value in
                                                scale = lastScale * value
                                            }
                                            .onEnded { _ in
                                                lastScale = scale
                                                if scale < 1.0 {
                                                    withAnimation {
                                                        scale = 1.0
                                                        lastScale = 1.0
                                                    }
                                                }
                                            }
                                    )
                                    .simultaneousGesture(
                                        DragGesture()
                                            .onChanged { value in
                                                if scale > 1.0 {
                                                    offset = CGSize(
                                                        width: lastOffset.width + value.translation.width,
                                                        height: lastOffset.height + value.translation.height
                                                    )
                                                }
                                            }
                                            .onEnded { _ in
                                                lastOffset = offset
                                            }
                                    )
                                    .onTapGesture(count: 2) {
                                        withAnimation {
                                            if scale > 1.0 {
                                                scale = 1.0
                                                lastScale = 1.0
                                                offset = .zero
                                                lastOffset = .zero
                                            } else {
                                                scale = 2.0
                                                lastScale = 2.0
                                            }
                                        }
                                    }
                            case .failure:
                                VStack(spacing: 12) {
                                    Image(systemName: "figure.yoga")
                                        .font(.system(size: 80))
                                        .foregroundStyle(.gray)
                                    Text("Unable to load image")
                                        .foregroundStyle(.gray)
                                }
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height)
                    } else {
                        Image(systemName: imageURL)
                            .font(.system(size: 120))
                            .foregroundStyle(.white)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(poseName)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}

#Preview {
    NavigationStack {
        PoseDetailView(pose: MockPoseData.poses[0], poses: MockPoseData.poses, sequenceViewModel: SequenceViewModel())
    }
}
