//
//  PhraseSpeaker.swift
//  test_yoga_ios
//

import AVFoundation

/// Speaks practice phrases one after another in the natural voice, using the
/// device voice for any phrase whose recording isn't on the device in time
final class PhraseSpeaker {
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var task: Task<Void, Never>?
    /// What's being said and what was just said where the microphone can hear it,
    /// so voice commands can tell this voice from the user's
    private var currentPhrase: String?
    private var previousPhrase: (text: String, endedAt: ContinuousClock.Instant)?

    /// While voice commands are on, recordings play through their audio, so the microphone
    /// can take this voice out of what it hears
    weak var voiceCommands: VoiceCommandService?

    /// Whether `word` is in what's being said, or what was said in the last 2 seconds
    /// (speech recognition can take that long to report a word)
    func isSaying(_ word: String) -> Bool {
        var recent = [currentPhrase]
        if let previousPhrase, ContinuousClock.now - previousPhrase.endedAt < .seconds(2) {
            recent.append(previousPhrase.text)
        }
        return recent.compactMap { $0 }.contains { phrase in
            phrase.lowercased().split(whereSeparator: { !$0.isLetter }).contains(Substring(word))
        }
    }

    /// A short pause between phrases so they don't run together, in seconds
    private static let pause = 0.5
    /// The longest silence between cues when a pose has time to spare, in seconds
    private static let longestGap = 5.0
    /// A phrase's length until its recording is on the device: about this long for each letter
    private static let secondsPerLetter = 0.07
    /// Each recording's length, once measured
    private var lengths: [String: Double] = [:]

    /// Replaces whatever is being spoken: the phrases in turn, then the cues, in order. Given the seconds there are,
    /// it only starts a cue that will finish in time, and with time to spare it leaves room to breathe between them,
    /// as on the website. `onCue` is told each cue's place in the list once it has been said in full
    func speak(_ phrases: [String], cues: [String] = [], seconds: Int? = nil, onCue: ((Int) -> Void)? = nil) {
        stop()
        let deadline = seconds.map { ContinuousClock.now + .seconds(Double($0) - min(1, Double($0) / 10)) }
        let all = phrases + cues
        task = Task { [weak self] in
            var gap = 0.0
            var anyCue = false
            for (index, phrase) in all.enumerated() {
                let isCue = index >= phrases.count
                if index > 0 {
                    try? await Task.sleep(for: .seconds(Self.pause + (anyCue ? gap : 0)))
                }
                guard let self, !Task.isCancelled else { return }
                // Wait a moment for a recording that's still downloading, so the voice doesn't keep switching
                let clip = await SpeechClipService.shared.clip(for: phrase, timeout: .seconds(4))
                guard !Task.isCancelled else { return }
                if isCue, let deadline {
                    let left = (deadline - .now) / .seconds(1)
                    if self.length(of: phrase, clip: clip) > left {
                        // Later cues build on this one, so they aren't said without it, unless nothing would be said at all
                        if anyCue { break }
                        continue
                    }
                    // Once, before the first cue: the time the cues won't need goes between them
                    if !anyCue {
                        let rest = all[index...]
                        let needed = rest.reduce(0) { $0 + self.length(of: $1) } + Self.pause * Double(rest.count - 1)
                        gap = min(Self.longestGap - Self.pause, max(0, (left - needed) / Double(rest.count)))
                    }
                }
                await self.play(phrase, clip: clip)
                guard !Task.isCancelled else { return }
                if isCue {
                    anyCue = true
                    onCue?(index - phrases.count)
                }
            }
        }
    }

    /// A phrase's length in seconds: measured from its recording, or guessed from its letters until there is one
    private func length(of phrase: String, clip: URL? = nil) -> Double {
        if let known = lengths[phrase] { return known }
        if let clip = clip ?? SpeechClipService.shared.cachedClip(for: phrase),
           let seconds = try? AVAudioPlayer(contentsOf: clip).duration, seconds > 0 {
            lengths[phrase] = seconds
            return seconds
        }
        return Double(phrase.count) * Self.secondsPerLetter
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        voiceCommands?.stopAppSpeech()
        synthesizer.stopSpeaking(at: .immediate)
        finishPhrase()
    }

    private func finishPhrase() {
        guard let currentPhrase else { return }
        previousPhrase = (currentPhrase, .now)
        self.currentPhrase = nil
    }

    private func play(_ phrase: String, clip: URL?) async {
        var startAt: TimeInterval = 0
        if let clip, let voiceCommands {
            // The microphone doesn't hear it this way, so it isn't tracked in currentPhrase
            switch await voiceCommands.playAppSpeech(clip, volume: 0.8) {
            case .finished:
                return
            case .stopped(let time):
                // Carry on from there the usual way
                startAt = time
            case .unavailable:
                break
            }
            guard !Task.isCancelled else { return }
        }

        currentPhrase = phrase
        // stop() has already finished a cancelled phrase, and a newer one may have started since
        defer { if !Task.isCancelled { finishPhrase() } }
        if let clip, let player = try? AVAudioPlayer(contentsOf: clip) {
            self.player = player
            player.volume = 0.8
            player.currentTime = startAt
            player.play()
            // A change to the audio settings (like voice commands turning on) pauses the recording
            // partway; carry on from there rather than skipping the rest of the phrase
            var resumes = 0
            while !Task.isCancelled {
                if player.isPlaying {
                    try? await Task.sleep(for: .milliseconds(100))
                    continue
                }
                guard player.currentTime > 0, player.duration - player.currentTime > 0.1, resumes < 3 else { break }
                resumes += 1
                print("[PhraseSpeaker] resuming after an interruption")
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { break }
                player.play()
            }
            return
        }

        guard !Task.isCancelled else { return }
        // Record it for next time
        await SpeechClipService.shared.prefetch([phrase])
        synthesizer.speak(Self.deviceUtterance(phrase))
        while synthesizer.isSpeaking && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private static func deviceUtterance(_ phrase: String) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: phrase)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        // Pick the highest-quality installed en-US voice (premium > enhanced > default).
        // If none found, utterance.voice stays nil → system default, still speaks.
        utterance.voice = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-US" }
            .max(by: { $0.quality.rawValue < $1.quality.rawValue })
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.volume = 0.8
        return utterance
    }
}
