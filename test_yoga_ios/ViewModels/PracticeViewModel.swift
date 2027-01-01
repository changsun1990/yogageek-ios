//
//  PracticeViewModel.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import Foundation
import SwiftUI
import AVFoundation

/// What practice says out loud
enum PracticeVoice: String, CaseIterable {
    case silent
    case poseNames
    case namesAndCues

    var title: String {
        switch self {
        case .silent: "Silent"
        case .poseNames: "Pose Names"
        case .namesAndCues: "Pose Names & Cues"
        }
    }

    var systemImage: String {
        switch self {
        case .silent: "speaker.slash.fill"
        case .poseNames: "speaker.wave.1.fill"
        case .namesAndCues: "speaker.wave.3.fill"
        }
    }
}

/// For sections with a time: shared between their poses, or one timer while the user moves on by themselves
enum PracticeTiming: String, CaseIterable {
    case smart
    case section

    var title: String {
        switch self {
        case .smart: "Smart Timing"
        case .section: "Section Timer"
        }
    }

    var detail: String {
        switch self {
        case .smart: "Shares each section's time between its poses and moves on for you"
        case .section: "One timer for the section; you move between poses"
        }
    }

    var systemImage: String {
        switch self {
        case .smart: "sparkles"
        case .section: "clock"
        }
    }
}

enum TimingMode {
    case perPose      // individual pose timers
    case sectionLevel // one timer for the whole section, all poses visible
    case flow         // no timer, poses scroll slowly
}

/// One pose, once. A pose repeated several times, each side of a one-sided pose, and each round of a repeated
/// section are steps of their own, as on the website
struct PracticeStep {
    let sectionIndex: Int
    let sectionName: String
    let poseEntry: PoseEntry
    let pose: Pose?
    /// Which round of the section this is, from 1, of how many
    let round: Int
    let rounds: Int
    /// Which time in a row for the pose, from 1, of how many
    let rep: Int
    let reps: Int
    /// For a one-sided pose, the side this step works
    let side: BodySide?
}

@Observable
class PracticeViewModel {
    // Practice data
    let sequence: YogaSequence
    let poses: [Pose]
    private let posesById: [String: Pose]
    let isSectionPractice: Bool
    /// Whether a section has a time to share, so there's a timing to choose
    let canChooseTiming: Bool
    private(set) var flattenedPoses: [PracticeStep] = []
    /// Effective section durations, for each round (may include distributed sequence target)
    private var effectiveSectionDurations: [String: Int] = [:]
    /// With smart timing, each pose's seconds by section, then by entry
    private var shares: [String: [String: Int]] = [:]
    /// Where practice starts, and starts again
    private var startIndex = 0

    // Current state
    var currentIndex: Int = 0
    var timeRemaining: Int = 0
    var sectionTimeRemaining: Int = 0
    /// Total seconds elapsed while playing — never resets between poses.
    var sessionTimeElapsed: Int = 0
    var isPlaying: Bool = false
    var isComplete: Bool = false
    /// Remembered between sessions
    private(set) var voice = PracticeVoice(rawValue: UserDefaults.standard.string(forKey: PracticeViewModel.voiceKey) ?? "") ?? .poseNames
    var audioEnabled: Bool { voice != .silent }
    var readCuesEnabled: Bool { voice == .namesAndCues }
    /// Remembered between sessions, as on the website
    private(set) var timing = PracticeTiming(rawValue: UserDefaults.standard.string(forKey: PracticeViewModel.timingKey) ?? "") ?? .smart
    /// How many of its cues the current pose has got through, over the times it's repeated
    private var cuesSaid = 0

    private static let voiceKey = "practiceVoice"
    private static let timingKey = "practiceTiming"

    // Timer
    private var timer: Timer?

    // Audio
    private let speaker = PhraseSpeaker()
    private var audioPlayer: AVAudioPlayer?

    // MARK: - Timing Mode

    var currentTimingMode: TimingMode {
        currentStep.map { timingMode(forSection: $0.sectionIndex) } ?? .flow
    }

    func timingMode(forSection index: Int) -> TimingMode {
        guard sequence.sections.indices.contains(index) else { return .flow }
        let section = sequence.sections[index]
        // If its time is shared between its poses, or any pose has an explicit duration → perPose
        if shares[section.id] != nil || section.poses.contains(where: { $0.duration != nil }) {
            return .perPose
        }
        // If section has a duration (set or distributed from sequence) → sectionLevel
        if effectiveSectionDurations[section.id] != nil || section.sectionDuration != nil {
            return .sectionLevel
        }
        // No duration anywhere → flow
        return .flow
    }

    // MARK: - Computed Properties

    var currentStep: PracticeStep? {
        flattenedPoses.indices.contains(currentIndex) ? flattenedPoses[currentIndex] : nil
    }

    var currentSectionName: String {
        currentStep?.sectionName ?? ""
    }

    var currentPoseEntry: PoseEntry? {
        currentStep?.poseEntry
    }

    var currentPose: Pose? {
        currentStep?.pose
    }

    var upcomingPose: Pose? {
        guard currentIndex + 1 < flattenedPoses.count else { return nil }
        return flattenedPoses[currentIndex + 1].pose
    }

    var currentPoseIsTimed: Bool {
        currentTimingMode == .perPose && durationForPose(at: currentIndex) > 0
    }

    var currentPoseTotalDuration: Int {
        durationForPose(at: currentIndex)
    }

    var progress: Double {
        let duration = durationForPose(at: currentIndex)
        guard duration > 0 else { return 0 }
        return Double(duration - timeRemaining) / Double(duration)
    }

    /// This round's poses, each once (for section-level and flow display)
    var currentSectionPoses: [(poseEntry: PoseEntry, pose: Pose?)] {
        guard let current = currentStep else { return [] }
        return flattenedPoses
            .filter { $0.sectionIndex == current.sectionIndex && $0.round == current.round && $0.rep == 1 }
            .map { (poseEntry: $0.poseEntry, pose: $0.pose) }
    }

    /// Total duration of the whole session, used for the session countdown.
    /// Priority: sequence.targetDuration → sum of pose durations → sum of section durations.
    var sessionTotalDuration: Int {
        // With smart timing, exactly what it runs, when every section has a time
        let withPoses = sequence.sections.filter { !$0.poses.isEmpty }
        if !shares.isEmpty, withPoses.allSatisfy({ shares[$0.id] != nil }) {
            return withPoses.reduce(0) { $0 + SmartTiming.sharedRoundSeconds($1, shares: shares[$1.id] ?? [:]) * $1.rounds }
        }
        if sequence.targetDuration > 0 { return sequence.targetDuration }
        // Every time a pose repeats, in every round
        let poseDurations = flattenedPoses.reduce(0) { $0 + ($1.poseEntry.duration ?? 0) }
        if poseDurations > 0 { return poseDurations }
        return sequence.sections.reduce(0) {
            $0 + (effectiveSectionDurations[$1.id] ?? $1.sectionDuration ?? 0) * $1.rounds
        }
    }

    /// The current section's timer, for one round
    var sectionTotalDuration: Int {
        guard let current = currentStep else { return 0 }
        let section = sequence.sections[current.sectionIndex]
        return effectiveSectionDurations[section.id] ?? section.sectionDuration ?? 0
    }

    var sectionProgress: Double {
        let total = sectionTotalDuration
        guard total > 0 else { return 0 }
        return Double(total - sectionTimeRemaining) / Double(total)
    }

    var totalPoses: Int {
        flattenedPoses.count
    }

    var currentPoseNumber: Int {
        currentIndex + 1
    }

    var hasNext: Bool {
        currentIndex < flattenedPoses.count - 1
    }

    var hasPrevious: Bool {
        currentIndex > 0
    }

    var currentSectionIndex: Int {
        currentStep?.sectionIndex ?? 0
    }

    var totalSections: Int {
        sequence.sections.count
    }

    /// 1-based step number within the current section, over all its rounds
    var currentPoseIndexInSection: Int {
        let sectionStart = flattenedPoses.firstIndex { $0.sectionIndex == currentSectionIndex } ?? currentIndex
        return currentIndex - sectionStart + 1
    }

    var totalPosesInSection: Int {
        flattenedPoses.filter { $0.sectionIndex == currentSectionIndex }.count
    }

    var hasNextSection: Bool {
        flattenedPoses.contains { $0.sectionIndex > currentSectionIndex }
    }

    var hasPreviousSection: Bool {
        flattenedPoses.contains { $0.sectionIndex < currentSectionIndex }
    }

    // MARK: - Init

    init(sequence: YogaSequence, poses: [Pose], startAtSection: Int? = nil) {
        self.sequence = sequence
        self.poses = poses
        let posesById = Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.posesById = posesById
        self.isSectionPractice = startAtSection != nil
        let seconds = SmartTiming.sectionSeconds(sequence, poses: posesById)
        canChooseTiming = sequence.sections.contains { seconds[$0.id] != nil && $0.poses.contains { $0.duration == nil } }
        workOutTiming()
        flattenPoses()
        setupAudioSession()

        if let sectionIndex = startAtSection,
           let index = flattenedPoses.firstIndex(where: { $0.sectionIndex == sectionIndex }) {
            startIndex = index
            currentIndex = index
        }

        initializeTimers()
    }

    private func initializeTimers() {
        let mode = currentTimingMode
        switch mode {
        case .perPose:
            timeRemaining = durationForPose(at: currentIndex)
        case .sectionLevel:
            sectionTimeRemaining = sectionTotalDuration
        case .flow:
            break
        }
    }

    /// Each section's timer for one round, and with smart timing each pose's share of it
    private func workOutTiming() {
        effectiveSectionDurations = [:]
        shares = [:]
        guard timing == .smart else {
            distributeSequenceDuration()
            return
        }
        effectiveSectionDurations = SmartTiming.sectionSeconds(sequence, poses: posesById)
        for section in sequence.sections {
            if let seconds = effectiveSectionDurations[section.id] {
                shares[section.id] = SmartTiming.poseShares(section, seconds: seconds, poses: posesById)
            }
        }
    }

    /// If sequence has targetDuration and no sections/poses have durations,
    /// distribute evenly across sections as implicit sectionDuration, shared between a section's rounds.
    private func distributeSequenceDuration() {
        guard sequence.targetDuration > 0 else { return }
        let allSectionsEmpty = sequence.sections.allSatisfy { section in
            section.sectionDuration == nil && section.poses.allSatisfy { $0.duration == nil }
        }
        guard allSectionsEmpty else { return }

        let nonEmptySections = sequence.sections.filter { !$0.poses.isEmpty }
        guard !nonEmptySections.isEmpty else { return }

        let perSection = sequence.targetDuration / nonEmptySections.count
        for section in nonEmptySections {
            effectiveSectionDurations[section.id] = perSection / section.rounds
        }
    }

    private func setupAudioSession() {
        AudioSessionQueue.enqueue { session in
            // Don't downgrade from .playAndRecord — VoiceCommandService may have
            // already configured the session for recording. SwiftUI re-creates view
            // structs on every @Observable change, causing this init to run on
            // discarded instances; resetting the category here would break the mic.
            guard session.category != .playAndRecord else { return }
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
            try session.setActive(true)
        }
    }

    private func flattenPoses() {
        flattenedPoses = []
        for (sectionIndex, section) in sequence.sections.enumerated() {
            for round in 1...section.rounds {
                for poseEntry in section.poses {
                    let pose = poses.first { $0.id == poseEntry.poseId }
                    // Each side in turn, all its times in a row
                    let sides: [BodySide?] = poseEntry.sides(round: round, switchSides: section.rounds > 1 && section.switchSides,
                                                             oneSided: pose?.oneSided == true) ?? [nil]
                    for side in sides {
                        for rep in 1...poseEntry.reps {
                            flattenedPoses.append(PracticeStep(
                                sectionIndex: sectionIndex, sectionName: section.name, poseEntry: poseEntry, pose: pose,
                                round: round, rounds: section.rounds, rep: rep, reps: poseEntry.reps, side: side
                            ))
                        }
                    }
                }
            }
        }
    }

    /// The pose's own duration, or its share of the section's time with smart timing. A pose with neither in a
    /// perPose section still moves on, after the default, rather than getting stuck; elsewhere it's 0
    private func durationForPose(at index: Int) -> Int {
        guard index < flattenedPoses.count else { return 0 }
        let step = flattenedPoses[index]
        let sectionId = sequence.sections[step.sectionIndex].id
        return step.poseEntry.duration ?? shares[sectionId]?[step.poseEntry.id]
            ?? (timingMode(forSection: step.sectionIndex) == .perPose ? SmartTiming.defaultPoseDuration : 0)
    }

    /// Switches the timing partway: the pose starts over, or the section's timer has what this pose and the rest had
    func setTiming(_ newTiming: PracticeTiming) {
        guard newTiming != timing else { return }
        if newTiming == .section, let current = currentStep, shares[sequence.sections[current.sectionIndex].id] != nil {
            let rest = flattenedPoses.indices
                .filter { $0 > currentIndex && flattenedPoses[$0].sectionIndex == current.sectionIndex && flattenedPoses[$0].round == current.round }
                .reduce(0) { $0 + durationForPose(at: $1) }
            sectionTimeRemaining = timeRemaining + rest
        }
        timing = newTiming
        UserDefaults.standard.set(newTiming.rawValue, forKey: Self.timingKey)
        workOutTiming()
        timeRemaining = durationForPose(at: currentIndex)
        // What's being said was fitted to the time before
        if isPlaying {
            announcePose()
        }
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard !isComplete else { return }
        isPlaying = true
        announcePose(seconds: timeRemaining)
        // In flow too, to count the session's time
        startTimer()
    }

    func pause() {
        isPlaying = false
        stopTimer()
        // Don't keep reading cues while paused; resuming announces the pose again
        speaker.stop()
    }

    func next() {
        nextPose()
    }

    func previous() {
        previousPose()
    }

    private func nextPose() {
        guard currentIndex < flattenedPoses.count - 1 else {
            complete()
            return
        }
        move(to: currentIndex + 1)
    }

    private func previousPose() {
        guard currentIndex > 0 else { return }
        move(to: currentIndex - 1)
    }

    func nextSection() {
        guard let target = flattenedPoses.firstIndex(where: { $0.sectionIndex > currentSectionIndex }) else {
            complete()
            return
        }
        move(to: target)
    }

    /// The next round of this section, or the next section after its last round
    func nextRound() {
        guard let current = currentStep,
              let target = flattenedPoses.indices.first(where: {
                  $0 > currentIndex && (flattenedPoses[$0].sectionIndex != current.sectionIndex || flattenedPoses[$0].round != current.round)
              }) else {
            complete()
            return
        }
        move(to: target)
    }

    func previousSection() {
        guard let sectionStart = flattenedPoses.firstIndex(where: { $0.sectionIndex == currentSectionIndex }) else { return }
        // Partway through a section, back goes to its start first
        if currentIndex > sectionStart {
            move(to: sectionStart, resetSection: true)
        } else if sectionStart > 0 {
            let previousSection = flattenedPoses[sectionStart - 1].sectionIndex
            if let previousStart = flattenedPoses.firstIndex(where: { $0.sectionIndex == previousSection }) {
                move(to: previousStart)
            }
        }
    }

    /// Goes to a step: each round of a section starts like a new section, with its timer from the top
    private func move(to index: Int, resetSection: Bool = false) {
        guard flattenedPoses.indices.contains(index), let previous = currentStep else { return }
        let target = flattenedPoses[index]
        let newRound = previous.sectionIndex != target.sectionIndex || previous.round != target.round
        stopTimer()
        currentIndex = index
        timeRemaining = durationForPose(at: index)
        if newRound || resetSection {
            sectionTimeRemaining = sectionTotalDuration
        }
        playChime()

        guard isPlaying else { return }
        announcePose()
        startTimer()
    }

    func restart() {
        stopTimer()
        currentIndex = startIndex
        isComplete = false
        sessionTimeElapsed = 0
        initializeTimers()
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        sessionTimeElapsed += 1
        switch currentTimingMode {
        case .perPose:
            tickPose()
        case .sectionLevel:
            tickSection()
        case .flow:
            break
        }
    }

    private func tickPose() {
        guard timeRemaining > 0 else {
            nextPose()
            return
        }
        timeRemaining -= 1
        if timeRemaining == 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.nextPose()
            }
        }
    }

    private func tickSection() {
        guard sectionTimeRemaining > 0 else {
            nextRound()
            return
        }
        sectionTimeRemaining -= 1
        if sectionTimeRemaining == 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.nextRound()
            }
        }
    }

    private func complete() {
        isPlaying = false
        isComplete = true
        stopTimer()
        // Nothing more to read, like the rest of the last pose's cues
        speaker.stop()
        playCompletionSound()
    }

    /// Stops the timer and anything being read, for when practice is closed
    func end() {
        isPlaying = false
        stopTimer()
        speaker.stop()
    }

    // MARK: - Audio

    /// Says the pose, with the cues that fit the seconds it has; all of them when it isn't timed
    private func announcePose(seconds: Int? = nil) {
        guard audioEnabled, let step = currentStep else { return }
        // A repeated pose goes on with the cues there wasn't time for before
        if step.rep == 1 {
            cuesSaid = 0
        }
        let from = cuesSaid
        let timed = currentTimingMode == .perPose
        let cues = readCuesEnabled && (step.rep == 1 || timed) ? Array(cuesForSpeech(at: currentIndex).dropFirst(from)) : []
        speaker.speak(phrases(at: currentIndex), cues: cues, seconds: timed ? seconds ?? durationForPose(at: currentIndex) : nil) { [weak self] cue in
            self?.cuesSaid = from + cue + 1
        }
    }

    /// What practice says for a step, before its cues: the round when one starts, and the pose's name and how many times
    private func phrases(at index: Int) -> [String] {
        let step = flattenedPoses[index]
        // After the first time, a repeated pose is counted rather than named again
        if step.rep > 1 { return [String(step.rep)] }
        var phrases: [String] = []
        let before = index > 0 ? flattenedPoses[index - 1] : nil
        if step.rounds > 1, before?.sectionIndex != step.sectionIndex || before?.round != step.round {
            phrases.append("Round \(step.round) of \(step.rounds)")
        }
        phrases.append(spokenName(at: index))
        if let side = step.side {
            phrases.append("\(side.name) side")
        }
        if step.reps > 1 {
            phrases.append("\(step.reps) times")
        }
        return phrases
    }

    /// Whether practice itself just said `word` (like "back" in a cue), so voice commands can ignore it
    func isSaying(_ word: String) -> Bool {
        speaker.isSaying(word)
    }

    /// Reads pose names and cues through voice commands' audio while they're on, so the microphone
    /// can tell them from the user (nil once voice commands are off)
    func readAloud(through voiceCommands: VoiceCommandService?) {
        speaker.voiceCommands = voiceCommands
    }

    /// Fetches natural-voice recordings for everything practice will say, starting with the current pose
    func prepareSpeech() async {
        let upcoming = Array(flattenedPoses.indices.dropFirst(currentIndex)) + Array(flattenedPoses.indices.prefix(currentIndex))
        let upcomingPhrases = upcoming.flatMap { phrases(at: $0) + (readCuesEnabled ? cuesForSpeech(at: $0) : []) }
        await SpeechClipService.shared.prefetch(upcomingPhrases)
    }

    /// The user's cues for a pose, or the library cues when they haven't written any, for the step's side, as plain text
    private func cuesForSpeech(at index: Int) -> [String] {
        guard index < flattenedPoses.count else { return [] }
        let step = flattenedPoses[index]
        let cues = step.poseEntry.cues(for: step.pose, on: step.side)
        let plain = step.poseEntry.customCues.isEmpty
            ? cues
            : cues.map { String(CueMarkdown.attributedString(from: [$0], separator: "").characters) }
        return plain
            .map { cue in
                // Bullets are for the eye, not the voice
                let trimmed = cue.trimmingCharacters(in: .whitespaces)
                return trimmed.hasPrefix("•") ? trimmed.dropFirst().trimmingCharacters(in: .whitespaces) : trimmed
            }
            .filter { !$0.isEmpty }
            .map(Self.spoken)
    }

    private func spokenName(at index: Int) -> String {
        Self.spoken(flattenedPoses[index].poseEntry.displayName(for: flattenedPoses[index].pose))
    }

    /// How a name or cue is said aloud: "Warrior I" as "Warrior one" rather than the letter I
    private static func spoken(_ text: String) -> String {
        let numbers = ["I": "one", "II": "two", "III": "three", "IV": "four"]
        // A numeral right after a capitalized word, like "Twist II", but not "I'm"
        return text.replacing(#/\b([A-Z][\w'’]*) (IV|III|II|I)\b(?![\w'’])/#) { match in
            "\(match.1) \(numbers[String(match.2)] ?? String(match.2))"
        }
    }

    private func playChime() {
        guard audioEnabled else { return }
        AudioServicesPlaySystemSound(1057)
    }

    private func playCompletionSound() {
        guard audioEnabled else { return }
        AudioServicesPlaySystemSound(1025)
    }

    func setVoice(_ newVoice: PracticeVoice) {
        let addsCues = newVoice == .namesAndCues && voice != .namesAndCues
        voice = newVoice
        UserDefaults.standard.set(newVoice.rawValue, forKey: Self.voiceKey)

        guard addsCues else {
            // Stop anything that's no longer wanted, like cues mid-sentence
            if newVoice != .namesAndCues {
                speaker.stop()
            }
            return
        }
        Task { await prepareSpeech() }
        if isPlaying {
            // Read the current pose's cues now rather than waiting for the next pose, in the time it has left
            cuesSaid = 0
            speaker.speak([], cues: cuesForSpeech(at: currentIndex), seconds: currentTimingMode == .perPose ? timeRemaining : nil) { [weak self] cue in
                self?.cuesSaid = cue + 1
            }
        }
    }

    deinit {
        stopTimer()
        speaker.stop()
    }
}
