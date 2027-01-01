//
//  PracticeView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI
import UIKit

struct PracticeView: View {
    @Environment(\.dismiss) private var dismiss
    @State var viewModel: PracticeViewModel
    @State private var musicManager = MusicManager.shared
    @State private var showingMusicPicker = false
    @State private var goingForward = true
    @State private var voiceService = VoiceCommandService()
    @State private var voiceEnabled = false
    @State private var voiceCommandFeedback: String? = nil
    @State private var showVoiceHelp = false
    /// The whole photo filling the screen, as on the website
    @State private var immersive = false
    /// In full screen, the buttons fade while practice plays, until the screen is tapped
    @State private var controlsHidden = false
    @State private var fadeTask: Task<Void, Never>?

    /// How long the buttons stay in full screen after the last tap
    private static let fadeAfter: Duration = .seconds(3)

    init(sequence: YogaSequence, poses: [Pose], startAtSection: Int? = nil) {
        _viewModel = State(initialValue: PracticeViewModel(sequence: sequence, poses: poses, startAtSection: startAtSection))
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ZStack {
                    Color.yogaSurface.ignoresSafeArea()

                    if viewModel.isComplete {
                        completionView
                    } else if immersive {
                        immersiveLayout(landscape: geo.size.width > geo.size.height)
                    } else if geo.size.width > geo.size.height {
                        landscapeLayout(geo: geo)
                    } else {
                        portraitLayout(geo: geo)
                    }

                    if let feedback = voiceCommandFeedback {
                        VStack {
                            Spacer()
                            Text(feedback)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(.regularMaterial)
                                .clipShape(Capsule())
                                .padding(.bottom, 110)
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .statusBarHidden(immersive)
            .persistentSystemOverlays(immersive ? .hidden : .automatic)
            .task {
                await viewModel.prepareSpeech()
            }
            .task(id: viewModel.upcomingPose?.imageURL) {
                // The next photo is ready when its pose comes
                guard let url = viewModel.upcomingPose.flatMap({ URL(string: $0.imageURL) }), url.scheme?.hasPrefix("http") == true else { return }
                _ = try? await URLSession.shared.data(from: url)
            }
            .onChange(of: viewModel.isComplete) { _, complete in
                if complete {
                    setImmersive(false)
                }
            }
            .onChange(of: viewModel.isPlaying) {
                showControls()
            }
            .sheet(isPresented: $showingMusicPicker) {
                MusicPickerView(musicManager: musicManager)
            }
            .sheet(isPresented: $showVoiceHelp) {
                VoiceCommandHelpView()
            }
            .onDisappear {
                viewModel.end()
                fadeTask?.cancel()
                UIApplication.shared.isIdleTimerDisabled = false
                voiceService.stop()
                viewModel.readAloud(through: nil)
                if musicManager.activeService == .appleMusic {
                    musicManager.stop()
                }
            }
            .onChange(of: voiceService.isListening) { _, listening in
                // Voice commands turned themselves off, like when speech recognition stopped working
                guard !listening, voiceEnabled else { return }
                voiceEnabled = false
                showVoiceHelp = false
                viewModel.readAloud(through: nil)
                showFeedback("Voice commands aren't available right now")
            }
        }
    }

    // MARK: - Portrait Layout

    private func portraitLayout(geo: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            topBar(withSettings: false)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 10)

            progressBar
                .padding(.horizontal, 20)
                .padding(.bottom, 20)

            slidingPoseImage
                // Smaller while music has its bar below
                .frame(height: geo.size.height * (musicManager.activeService == .none ? 0.45 : 0.36))
                .padding(.horizontal, 20)

            textBlock
                .padding(.horizontal, 28)
                .padding(.top, 22)

            Spacer(minLength: 8)

            if musicManager.activeService != .none {
                MiniMusicPlayerView(musicManager: musicManager) {
                    showingMusicPicker = true
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }

            controlsRow()
                .padding(.bottom, 18)

            settingsRow
                .padding(.horizontal, 28)
                .padding(.bottom, 16)
        }
        .contentShape(Rectangle())
        .gesture(swipeGesture)
    }

    // MARK: - Landscape Layout

    private func landscapeLayout(geo: GeometryProxy) -> some View {
        HStack(spacing: 0) {
            slidingPoseImage
                .padding(.leading, 16)
                .padding(.vertical, 12)
                .frame(width: geo.size.width * 0.55)

            VStack(spacing: 0) {
                topBar(withSettings: true)
                    .padding(.bottom, 8)

                progressBar
                    .padding(.bottom, 12)

                Spacer(minLength: 0)

                textBlock

                Spacer(minLength: 0)

                if musicManager.activeService != .none {
                    MiniMusicPlayerView(musicManager: musicManager) {
                        showingMusicPicker = true
                    }
                    .padding(.bottom, 4)
                }

                landscapeControls
                    .padding(.bottom, 8)
            }
            .frame(width: geo.size.width * 0.45)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .contentShape(Rectangle())
        .gesture(swipeGesture)
    }

    // MARK: - Top Bar

    /// On a phone held upright the settings have a row of their own (settingsRow), so they aren't squeezed in here
    private func topBar(withSettings: Bool) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 14) {
                Button { dismiss() } label: {
                    Text("Done")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(immersive ? Color.white : Color.primary.opacity(0.65))
                        .fixedSize()
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if withSettings {
                    voiceMenu(roomy: immersive)
                    timingMenu(roomy: immersive)
                    musicButton(roomy: immersive)
                    voiceCommandsButton(roomy: immersive)
                }
            }
            .frame(maxWidth: withSettings ? nil : .infinity, alignment: .leading)

            if withSettings { Spacer() }

            // Pose / section counter
            Text(counterText)
                .font(.subheadline)
                .foregroundStyle(immersive ? Color.white.opacity(0.85) : .secondary)
                .fixedSize()

            if withSettings { Spacer() }

            // Timer pill
            timerPill
                .frame(maxWidth: withSettings ? nil : .infinity, alignment: .trailing)
        }
    }

    // MARK: - Settings

    /// Under the play button on a phone held upright, with full screen in the corner, where video players have it
    private var settingsRow: some View {
        HStack(spacing: 0) {
            voiceMenu(roomy: true)
            Spacer(minLength: 0)
            if viewModel.canChooseTiming {
                timingMenu(roomy: true)
                Spacer(minLength: 0)
            }
            musicButton(roomy: true)
            Spacer(minLength: 0)
            voiceCommandsButton(roomy: true)
            Spacer(minLength: 0)
            immersiveButton
        }
    }

    /// On a phone on its side the settings stay at the top, and full screen is in the same corner
    private var landscapeControls: some View {
        HStack(spacing: 30) {
            controlsRow(spacing: 36)
            immersiveButton
        }
    }

    /// One choice for what's said out loud, so sound and cues can't conflict
    private func voiceMenu(roomy: Bool) -> some View {
        Menu {
            Picker("Voice", selection: Binding(get: { viewModel.voice }, set: { viewModel.setVoice($0) })) {
                ForEach(PracticeVoice.allCases, id: \.self) { voice in
                    Label(voice.title, systemImage: voice.systemImage)
                }
            }
        } label: {
            settingIcon(viewModel.voice.systemImage, roomy: roomy)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Voice: \(viewModel.voice.title)")
    }

    /// Only when a section has a time its poses could share
    @ViewBuilder
    private func timingMenu(roomy: Bool) -> some View {
        if viewModel.canChooseTiming {
            Menu {
                Picker("Timing", selection: Binding(get: { viewModel.timing }, set: { viewModel.setTiming($0) })) {
                    ForEach(PracticeTiming.allCases, id: \.self) { timing in
                        Label {
                            Text(timing.title)
                            Text(timing.detail)
                        } icon: {
                            Image(systemName: timing.systemImage)
                        }
                    }
                }
            } label: {
                settingIcon(viewModel.timing.systemImage, roomy: roomy)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("Timing: \(viewModel.timing.title)")
        }
    }

    private func musicButton(roomy: Bool) -> some View {
        let isOn = musicManager.activeService != .none
        return Button { showingMusicPicker = true } label: {
            settingIcon(isOn ? "music.note.list" : "music.note", isOn: isOn, roomy: roomy)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Music")
    }

    private func voiceCommandsButton(roomy: Bool) -> some View {
        Button { Task { await toggleVoice() } } label: {
            // A person speaking rather than a microphone: commands are heard, not recorded
            settingIcon(voiceEnabled ? "person.wave.2.fill" : "person.wave.2", isOn: voiceEnabled, roomy: roomy)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceEnabled ? "Turn off voice commands" : "Turn on voice commands")
    }

    /// Fills the screen with the pose, or goes back: the corners video players use, among the playing buttons rather
    /// than on the photo, where it looked like a way to enlarge it
    private var immersiveButton: some View {
        Button { setImmersive(!immersive) } label: {
            ScreenCorners(inward: immersive)
                .stroke(Color.primary.opacity(0.75), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                .frame(width: 18, height: 18)
                .frame(width: 46, height: 46)
                .background(settingBackground, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(immersive ? "Exit full screen" : "Full screen")
    }

    @ViewBuilder
    private func settingIcon(_ systemImage: String, isOn: Bool = false, roomy: Bool) -> some View {
        if roomy {
            Image(systemName: systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(isOn ? Color.yogaPrimary : Color.primary.opacity(0.75))
                .frame(width: 46, height: 46)
                .background(settingBackground, in: Circle())
                .contentShape(Circle())
        } else {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(isOn ? Color.yogaPrimary : .secondary)
        }
    }

    private var settingBackground: Color {
        immersive ? .black.opacity(0.35) : Color(uiColor: .systemGray5)
    }

    private var counterText: String {
        if viewModel.isSectionPractice {
            return "\(viewModel.currentPoseIndexInSection) of \(viewModel.totalPosesInSection)"
        }
        return "\(viewModel.currentPoseNumber) of \(viewModel.totalPoses)"
    }

    @ViewBuilder
    private var timerPill: some View {
        let total = viewModel.sessionTotalDuration
        if total > 0 {
            // Countdown from total session duration
            timerCapsule(seconds: max(0, total - viewModel.sessionTimeElapsed))
        } else {
            // No duration defined — show elapsed time
            timerCapsule(seconds: viewModel.sessionTimeElapsed, countUp: true)
        }
    }

    private func timerCapsule(seconds: Int, countUp: Bool = false) -> some View {
        HStack(spacing: 3) {
            if countUp {
                Image(systemName: "timer")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(formatTime(seconds))
                .font(.subheadline.monospacedDigit())
                .fontWeight(.medium)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(uiColor: .systemGray5))
        .clipShape(Capsule())
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    // MARK: - Progress Bar

    private var sequenceProgress: Double {
        guard viewModel.totalPoses > 0 else { return 0 }
        return Double(viewModel.currentPoseNumber) / Double(viewModel.totalPoses)
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(uiColor: .systemGray5))
                    .frame(height: 4)

                Capsule()
                    .fill(Color.yogaPrimary)
                    .frame(width: geo.size.width * sequenceProgress, height: 4)
                    .animation(.easeInOut(duration: 0.35), value: viewModel.currentIndex)
            }
        }
        .frame(height: 4)
    }

    // MARK: - Sliding Image

    private var slidingPoseImage: some View {
        // GeometryReader gives exact pixel dimensions so the fill image has a
        // concrete frame and doesn't expand the ZStack beyond its container.
        GeometryReader { proxy in
            ZStack {
                Color.yogaCardBackground

                poseImageContent(size: proxy.size)
                    .scaleEffect(x: viewModel.currentPoseEntry?.mirrored == true ? -1 : 1)
                    .id(viewModel.currentIndex)
                    .transition(.asymmetric(
                        insertion: .move(edge: goingForward ? .trailing : .leading),
                        removal: .move(edge: goingForward ? .leading : .trailing)
                    ))
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
            .animation(.easeInOut(duration: 0.35), value: viewModel.currentIndex)
        }
    }

    // MARK: - Full Screen

    /// The whole photo fills the screen, with the pose's name and timer in the bottom corner. The other buttons fade
    /// while practice plays, until the screen is tapped, as on the website
    private func immersiveLayout(landscape: Bool) -> some View {
        ZStack {
            Color(red: 0.09, green: 0.125, blue: 0.106).ignoresSafeArea()

            immersivePhoto
                .ignoresSafeArea()

            // Darker behind the words and buttons
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 130)
                    .opacity(controlsHidden ? 0 : 1)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    .frame(height: landscape ? 150 : 340)
                    .opacity(controlsHidden ? 0.75 : 1)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                progressBar
                    .padding(.horizontal, 20)
                    .padding(.top, 4)

                topBar(withSettings: landscape)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .fadesWhenIdle(controlsHidden)

                Spacer()

                if landscape {
                    HStack(alignment: .bottom, spacing: 20) {
                        immersiveInfo
                        Spacer(minLength: 0)
                        VStack(spacing: 8) {
                            immersiveMusic
                            landscapeControls
                        }
                        .fadesWhenIdle(controlsHidden)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        immersiveInfo
                        VStack(spacing: 16) {
                            immersiveMusic
                            controlsRow()
                                .frame(maxWidth: .infinity)
                            settingsRow
                                .padding(.horizontal, 8)
                        }
                        .fadesWhenIdle(controlsHidden)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        // A tap anywhere brings the buttons back; one where a faded button was doesn't press it
        .simultaneousGesture(TapGesture().onEnded { showControls() })
        .gesture(swipeGesture)
        .transition(.opacity)
    }

    @ViewBuilder
    private var immersivePhoto: some View {
        GeometryReader { proxy in
            ZStack {
                if let pose = viewModel.currentPose, let url = URL(string: pose.imageURL), url.scheme?.hasPrefix("http") == true {
                    // The photo again, blurred, behind the edges the whole photo leaves
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width + 80, height: proxy.size.height + 80)
                            .blur(radius: 28)
                            .overlay(Color.black.opacity(0.4))
                    } placeholder: {
                        Color.clear
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)

                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .scaleEffect(x: viewModel.currentPoseEntry?.mirrored == true ? -1 : 1)
                        case .empty:
                            ProgressView().tint(.white)
                        default:
                            yogaFallbackIcon
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    // Upright, above the middle, clear of the name and buttons
                    .offset(y: proxy.size.height > proxy.size.width ? -proxy.size.height * 0.1 : 0)
                } else {
                    poseImageContent(size: proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .id(viewModel.currentIndex)
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.5), value: viewModel.currentIndex)
    }

    /// The pose's name and timer, which stay while the buttons fade
    private var immersiveInfo: some View {
        HStack(spacing: 14) {
            immersiveTimer

            VStack(alignment: .leading, spacing: 4) {
                if let sanskrit = viewModel.currentPoseEntry?.displaySanskrit(for: viewModel.currentPose), !sanskrit.isEmpty {
                    Text(sanskrit.uppercased())
                        .font(.caption2)
                        .kerning(2)
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                }
                Text(currentPoseName)
                    .font(.system(size: 28, weight: .light, design: .serif))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
                if let step = viewModel.currentStep, step.rounds > 1 || step.reps > 1 || step.side != nil {
                    HStack(spacing: 6) {
                        if step.rounds > 1 {
                            repeatBadge("Round \(step.round) of \(step.rounds)", systemImage: "repeat")
                        }
                        if step.reps > 1 {
                            repeatBadge("\(step.rep) of \(step.reps) times", systemImage: nil)
                        }
                        if let side = step.side {
                            sideBadge(side)
                        }
                    }
                }
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
    }

    /// The pose's time, or in a section on one timer the section's; none in free flow
    @ViewBuilder
    private var immersiveTimer: some View {
        let ring: (remaining: Int, total: Int)? = switch viewModel.currentTimingMode {
        case .perPose: (viewModel.timeRemaining, viewModel.currentPoseTotalDuration)
        case .sectionLevel: (viewModel.sectionTimeRemaining, viewModel.sectionTotalDuration)
        case .flow: nil
        }
        if let ring, ring.total > 0 {
            ZStack {
                Circle()
                    .fill(.black.opacity(0.45))
                Circle()
                    .stroke(.white.opacity(0.25), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: Double(ring.total - ring.remaining) / Double(ring.total))
                    .stroke(Color(red: 0.66, green: 0.83, blue: 0.71), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: ring.remaining)
                Text(formatTime(ring.remaining))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
            }
            .frame(width: 76, height: 76)
        }
    }

    @ViewBuilder
    private var immersiveMusic: some View {
        if musicManager.activeService != .none {
            MiniMusicPlayerView(musicManager: musicManager) {
                showingMusicPicker = true
            }
        }
    }

    private func setImmersive(_ on: Bool) {
        withAnimation(.easeInOut(duration: 0.3)) { immersive = on }
        // Nobody touches the phone while the photo fills the screen, so it stays on
        UIApplication.shared.isIdleTimerDisabled = on
        showControls()
    }

    /// Brings the buttons back, and fades them again after a few seconds while practice plays in full screen
    private func showControls() {
        fadeTask?.cancel()
        if controlsHidden {
            withAnimation(.easeInOut(duration: 0.3)) { controlsHidden = false }
        }
        guard immersive, viewModel.isPlaying else { return }
        fadeTask = Task {
            try? await Task.sleep(for: Self.fadeAfter)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.4)) { controlsHidden = true }
        }
    }

    @ViewBuilder
    private func poseImageContent(size: CGSize) -> some View {
        if let pose = viewModel.currentPose, !pose.imageURL.isEmpty {
            if pose.imageURL.hasPrefix("http://") || pose.imageURL.hasPrefix("https://") {
                AsyncImage(url: URL(string: pose.imageURL)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height)
                    case .empty:
                        ProgressView()
                    default:
                        yogaFallbackIcon
                    }
                }
            } else {
                Image(systemName: pose.imageURL)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.yogaPrimary)
                    .padding(32)
            }
        } else {
            yogaFallbackIcon
        }
    }

    private var yogaFallbackIcon: some View {
        Image(systemName: "figure.yoga")
            .font(.system(size: 80, weight: .light))
            .foregroundStyle(Color.yogaPrimary)
    }

    // MARK: - Text Block

    private var textBlock: some View {
        VStack(spacing: 6) {
            // Sanskrit name — tracked uppercase in accent color
            if let sanskrit = viewModel.currentPoseEntry?.displaySanskrit(for: viewModel.currentPose), !sanskrit.isEmpty {
                Text(sanskrit.uppercased())
                    .font(.caption)
                    .kerning(3)
                    .foregroundStyle(Color.yogaPrimary)
            }

            // English name — large, light-weight, serif
            Text(currentPoseName)
                .font(.system(size: 44, weight: .light, design: .serif))
                .minimumScaleFactor(0.55)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .id(viewModel.currentIndex)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: viewModel.currentIndex)

            // Which round, which time in a row, and which side, as on the website
            if let step = viewModel.currentStep, step.rounds > 1 || step.reps > 1 || step.side != nil {
                HStack(spacing: 6) {
                    if step.rounds > 1 {
                        repeatBadge("Round \(step.round) of \(step.rounds)", systemImage: "repeat")
                    }
                    if step.reps > 1 {
                        repeatBadge("\(step.rep) of \(step.reps) times", systemImage: nil)
                    }
                    if let side = step.side {
                        sideBadge(side)
                    }
                }
                .padding(.top, 2)
            }

            // Cue text (user custom cues first, then pose sample cues)
            let cues = activeCues
            if !cues.characters.isEmpty {
                Text(cues)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.top, 6)
            }
        }
    }

    /// The photo isn't flipped for a side: flipping only turns which way the person faces
    private func sideBadge(_ side: BodySide) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(side.color)
                .frame(width: 7, height: 7)
            Text("\(side.name) side")
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(side.color.opacity(0.14), in: Capsule())
    }

    private func repeatBadge(_ text: String, systemImage: String?) -> some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.yogaPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.yogaPrimary.opacity(0.12), in: Capsule())
    }

    private var currentPoseName: String {
        viewModel.currentPoseEntry?.displayName(for: viewModel.currentPose) ?? ""
    }

    /// The first cues, for the side being worked
    private var activeCues: AttributedString {
        guard let step = viewModel.currentStep else { return AttributedString() }
        let cues = Array(step.poseEntry.cues(for: step.pose, on: step.side).prefix(2))
        return step.poseEntry.customCues.isEmpty
            ? AttributedString(cues.joined(separator: " "))
            : CueMarkdown.attributedString(from: cues, separator: " ")
    }

    // MARK: - Controls

    private func controlsRow(spacing: CGFloat = 52) -> some View {
        HStack(spacing: spacing) {
            Button {
                goingForward = false
                viewModel.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.title2)
                    .foregroundStyle(viewModel.hasPrevious ? Color.primary.opacity(0.55) : Color.primary.opacity(0.2))
            }
            .disabled(!viewModel.hasPrevious)

            // Large filled play/pause circle
            Button {
                viewModel.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.yogaPrimary)
                        .frame(width: 72, height: 72)
                    Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .offset(x: viewModel.isPlaying ? 0 : 2)
                }
            }

            Button {
                goingForward = true
                viewModel.next()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.title2)
                    .foregroundStyle(viewModel.hasNext ? Color.primary.opacity(0.55) : Color.primary.opacity(0.2))
            }
            .disabled(!viewModel.hasNext)
        }
    }

    // MARK: - Swipe Gesture

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width < 0, viewModel.hasNext {
                    goingForward = true
                    viewModel.next()
                } else if value.translation.width > 0, viewModel.hasPrevious {
                    goingForward = false
                    viewModel.previous()
                }
            }
    }

    // MARK: - Voice Commands

    private func toggleVoice() async {
        if voiceEnabled {
            voiceService.stop()
            voiceEnabled = false
            viewModel.readAloud(through: nil)
        } else {
            let granted = await voiceService.requestPermissions()
            if granted {
                voiceService.onCommand = { command in
                    handleVoiceCommand(command)
                }
                // Pose names and cues keep playing; their words aren't taken as commands
                voiceService.isAppSpeech = { word in
                    viewModel.isSaying(word)
                }
                if await voiceService.start() {
                    voiceEnabled = true
                    showVoiceHelp = true
                    viewModel.readAloud(through: voiceService)
                } else {
                    showFeedback("Voice commands aren't available right now")
                }
            }
        }
    }

    private func handleVoiceCommand(_ command: VoiceCommand) {
        let label: String
        switch command {
        case .next:
            label = "▶ Next"
            goingForward = true
            viewModel.next()
        case .previous:
            label = "◀ Back"
            goingForward = false
            viewModel.previous()
        case .pause:
            label = "⏸ Pause"
            viewModel.pause()
        case .resume:
            label = "▶ Resume"
            viewModel.play()
        }
        showFeedback(label)
    }

    private func showFeedback(_ text: String) {
        withAnimation { voiceCommandFeedback = text }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { voiceCommandFeedback = nil }
        }
    }

    // MARK: - Completion

    private var completionView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(Color.yogaPrimary)

            Text("Practice Complete")
                .font(.system(size: 40, weight: .light, design: .serif))

            Text("You completed \(viewModel.totalPoses) poses")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            VStack(spacing: 12) {
                Button {
                    viewModel.restart()
                } label: {
                    Label("Practice Again", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.yogaPrimary)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(uiColor: .systemGray5))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 32)
        }
    }
}

private extension View {
    /// Fades away, and takes no taps, while the full-screen photo is left alone
    func fadesWhenIdle(_ hidden: Bool) -> some View {
        opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
    }
}

// MARK: - Voice Command Help Sheet

private struct VoiceCommandHelpView: View {
    @Environment(\.dismiss) private var dismiss

    private let commands: [(icon: String, words: String, action: String)] = [
        ("forward.end.fill",  "\"next\" · \"forward\"",               "Advance to next pose"),
        ("backward.end.fill", "\"back\" · \"previous\"",              "Go to previous pose"),
        ("pause.fill",        "\"pause\" · \"hold\" · \"stop\"",      "Pause the timer"),
        ("play.fill",         "\"play\" · \"resume\" · \"continue\"", "Resume the timer"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Handle
            Capsule()
                .fill(Color(uiColor: .systemGray4))
                .frame(width: 36, height: 4)
                .padding(.top, 12)
                .padding(.bottom, 20)

            Image(systemName: "person.wave.2.fill")
                .font(.system(size: 36))
                .foregroundStyle(Color.yogaPrimary)
                .padding(.bottom, 8)

            Text("Voice Commands")
                .font(.title3.weight(.semibold))
                .padding(.bottom, 4)

            Text("Say these words while voice commands are on")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 24)

            VStack(spacing: 0) {
                ForEach(commands, id: \.words) { cmd in
                    HStack(spacing: 14) {
                        Image(systemName: cmd.icon)
                            .font(.subheadline)
                            .foregroundStyle(Color.yogaPrimary)
                            .frame(width: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(cmd.words)
                                .font(.subheadline.weight(.medium))
                            Text(cmd.action)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)

                    if cmd.words != commands.last?.words {
                        Divider().padding(.leading, 56)
                    }
                }
            }
            .background(Color.yogaCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 20)

            Label("Your voice is understood on your iPhone. Nothing is recorded or saved.", systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
                .padding(.top, 12)

            Button {
                dismiss()
            } label: {
                Text("Got it")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.yogaPrimary)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            Spacer()
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }
}

#Preview {
    PracticeView(
        sequence: YogaSequence(
            name: "Morning Flow",
            sections: [
                YogaSection(name: "Warm Up", poses: [
                    PoseEntry(poseId: "mountain", duration: 10),
                    PoseEntry(poseId: "cat-cow", duration: 15)
                ]),
                YogaSection(name: "Standing", poses: [
                    PoseEntry(poseId: "warrior-1", duration: 30),
                    PoseEntry(poseId: "warrior-2", duration: 30)
                ])
            ]
        ),
        poses: MockPoseData.poses
    )
}

/// Four corners of a screen, pointing out to fill it or in to go back, as on video players
private struct ScreenCorners: Shape {
    let inward: Bool

    func path(in rect: CGRect) -> Path {
        let arm = rect.width * (inward ? 0.3 : 0.34)
        var path = Path()
        for (x, y) in [(0.0, 0.0), (1, 0), (1, 1), (0, 1)] {
            let corner = CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
            // Toward the middle from this corner
            let dx = x == 0 ? arm : -arm, dy = y == 0 ? arm : -arm
            let bend = inward ? CGPoint(x: corner.x + dx, y: corner.y + dy) : corner
            path.move(to: inward ? CGPoint(x: corner.x, y: bend.y) : CGPoint(x: corner.x + dx, y: corner.y))
            path.addLine(to: bend)
            path.addLine(to: inward ? CGPoint(x: bend.x, y: corner.y) : CGPoint(x: corner.x, y: corner.y + dy))
        }
        return path
    }
}
