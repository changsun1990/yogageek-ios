//
//  Sequence.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import Foundation

struct YogaSequence: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var description: String
    var sections: [YogaSection]
    var group: String
    let createdAt: Date
    var updatedAt: Date
    var targetDuration: Int // seconds, user-settable sequence-level duration (default 0)
    var isTemplate: Bool

    var totalDuration: Int {
        let computed = sections.reduce(0) { $0 + $1.effectiveDuration }
        return computed > 0 ? computed : targetDuration
    }

    var totalPoseCount: Int {
        sections.reduce(0) { $0 + $1.poses.count }
    }

    init(id: String = UUID().uuidString, name: String = "", description: String = "", sections: [YogaSection] = [], group: String = "My Sequences", createdAt: Date = Date(), updatedAt: Date = Date(), targetDuration: Int = 0, isTemplate: Bool = false) {
        self.id = id
        self.name = name
        self.description = description
        self.sections = sections
        self.group = group
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.targetDuration = targetDuration
        self.isTemplate = isTemplate
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, sections, group, createdAt, updatedAt, targetDuration, isTemplate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decode(String.self, forKey: .description)
        sections = try container.decode([YogaSection].self, forKey: .sections)
        group = try container.decode(String.self, forKey: .group)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        targetDuration = try container.decodeIfPresent(Int.self, forKey: .targetDuration) ?? 0
        isTemplate = try container.decodeIfPresent(Bool.self, forKey: .isTemplate) ?? false
    }
}

struct YogaSection: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var poses: [PoseEntry]
    var sectionDuration: Int? // seconds for each round, optional override for the whole section
    var repetitions: Int? // rounds of the section's poses, 2 or more; nil means once
    var switchSides: Bool // each round after the first works the other side of the one-sided poses, as on the website

    /// How many times practice goes through the poses: 1 unless repeated
    var rounds: Int { repetitions ?? 1 }

    /// One round's pose durations, each as many times as practice goes through it (ignoring section override)
    var poseDuration: Int {
        poses.reduce(0) { $0 + ($1.duration ?? 0) * $1.timesThrough }
    }

    /// Effective duration: section override if set, otherwise from the poses, for all the rounds
    var effectiveDuration: Int {
        (sectionDuration ?? poseDuration) * rounds
    }

    init(id: String = UUID().uuidString, name: String = "New Section", poses: [PoseEntry] = [], sectionDuration: Int? = nil, repetitions: Int? = nil, switchSides: Bool = false) {
        self.id = id
        self.name = name
        self.poses = poses
        self.sectionDuration = sectionDuration
        self.repetitions = repetitions
        self.switchSides = switchSides
    }

    /// The same section, with copies of its poses, under new ids
    func copy() -> YogaSection {
        YogaSection(name: name, poses: poses.map { $0.copy() }, sectionDuration: sectionDuration, repetitions: repetitions, switchSides: switchSides)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, poses, sectionDuration, repetitions, switchSides
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        poses = try container.decode([PoseEntry].self, forKey: .poses)
        sectionDuration = try container.decodeIfPresent(Int.self, forKey: .sectionDuration)
        repetitions = try container.decodeIfPresent(Int.self, forKey: .repetitions)
        switchSides = try container.decodeIfPresent(Bool.self, forKey: .switchSides) ?? false
    }
}

extension [YogaSection] {
    /// Copies of the poses at the end of a section
    mutating func copyPoses(_ entries: [PoseEntry], to sectionId: String) {
        guard let target = firstIndex(where: { $0.id == sectionId }) else { return }
        self[target].poses += entries.map { $0.copy() }
    }

    /// The poses taken out of one section and put at the end of another
    mutating func movePoses(_ entries: [PoseEntry], from sourceId: String, to sectionId: String) {
        guard let source = firstIndex(where: { $0.id == sourceId }), let target = firstIndex(where: { $0.id == sectionId }) else { return }
        let ids = Set(entries.map(\.id))
        self[source].poses.removeAll { ids.contains($0.id) }
        self[target].poses += entries
    }

    /// A dragged pose moved to where another pose is, in its own section or another one, or to the end of a section
    /// when `target` is nil
    mutating func movePose(_ id: String, onto target: String?, in sectionId: String) {
        guard let source = firstIndex(where: { $0.poses.contains { $0.id == id } }),
              let destination = firstIndex(where: { $0.id == sectionId }),
              let from = self[source].poses.firstIndex(where: { $0.id == id }) else { return }
        let found = target.flatMap { target in self[destination].poses.firstIndex { $0.id == target } }
        // In its own section it takes the other pose's place, which moves up or down one
        let to = found ?? (source == destination ? self[destination].poses.count - 1 : self[destination].poses.count)
        guard source != destination || to != from else { return }
        let entry = self[source].poses.remove(at: from)
        self[destination].poses.insert(entry, at: to)
    }
}

/// A side of the body, for poses done one side at a time, like Warrior II
enum BodySide: String, Codable, Hashable {
    case right, left

    var name: String { self == .right ? "Right" : "Left" }
    var other: BodySide { self == .right ? .left : .right }

    /// A cue for the other side: "your right foot" becomes "your left foot", keeping capitals, while "right next to
    /// your hips" and "if it feels right" stay. The same as the website's sides.ts
    static func swapped(_ text: String) -> String {
        text.replacing(#/(?i)\b(right|left)\b/#) { match in
            let word = String(match.output.0)
            if text[match.range.upperBound...].prefixMatch(of: #/(?i)\s+(next|away|here|now|there)\b/#) != nil
                || text[..<match.range.lowerBound].firstMatch(of: #/(?i)\b(feels?|just|all)\s+$/#) != nil {
                return word
            }
            let other = word.lowercased() == "right" ? "left" : "right"
            if word == word.uppercased() { return other.uppercased() }
            return word.first?.isUppercase == true ? other.capitalized : other
        }
    }
}

/// The side a one-sided pose works in a sequence, or both, one after the other; stored as on the website
enum EntrySide: String, Codable, Hashable {
    case right, left
    case rightThenLeft = "right-left"
    case leftThenRight = "left-right"

    /// Both sides, starting with the given one
    static func both(first: BodySide) -> EntrySide { first == .right ? .rightThenLeft : .leftThenRight }

    var sides: [BodySide] {
        switch self {
        case .right: [.right]
        case .left: [.left]
        case .rightThenLeft: [.right, .left]
        case .leftThenRight: [.left, .right]
        }
    }

    var worksBoth: Bool { sides.count == 2 }
}

struct PoseEntry: Identifiable, Codable, Hashable {
    let id: String
    let poseId: String
    var customCues: [String]
    var notes: String
    var duration: Int? // seconds, nil means no specific duration
    var customName: String? // user's name for the pose; always set for user-created poses not in the library
    var customSanskrit: String? // user's Sanskrit name; "" hides the library one
    var breath: String // breathing instruction (e.g. "Inhale arms up, exhale fold")
    var repetitions: Int? // times in a row, 2 or more, the duration being for each one; nil means once
    var mirrored: Bool // shows the photo flipped, so the pose faces the same way as the ones around it
    var side: EntrySide? // for a pose done one side at a time: the side this one works, or both in order

    /// The most times a pose can repeat in a row, or a section can go round; the same as the website
    static let maxRepetitions = 99

    init(id: String = UUID().uuidString, poseId: String, customCues: [String] = [], notes: String = "", duration: Int? = nil, customName: String? = nil, customSanskrit: String? = nil, breath: String = "", repetitions: Int? = nil, mirrored: Bool = false, side: EntrySide? = nil) {
        self.id = id
        self.poseId = poseId
        self.customCues = customCues
        self.notes = notes
        self.duration = duration
        self.customName = customName
        self.customSanskrit = customSanskrit
        self.breath = breath
        self.repetitions = repetitions
        self.mirrored = mirrored
        self.side = side
    }

    enum CodingKeys: String, CodingKey {
        case id, poseId, customCues, notes, duration, customName, customSanskrit, breath, repetitions, mirrored, side
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        poseId = try container.decode(String.self, forKey: .poseId)
        customCues = try container.decode([String].self, forKey: .customCues)
        notes = try container.decode(String.self, forKey: .notes)
        duration = try container.decodeIfPresent(Int.self, forKey: .duration)
        customName = try container.decodeIfPresent(String.self, forKey: .customName)
        customSanskrit = try container.decodeIfPresent(String.self, forKey: .customSanskrit)
        breath = try container.decode(String.self, forKey: .breath)
        repetitions = try container.decodeIfPresent(Int.self, forKey: .repetitions)
        mirrored = try container.decodeIfPresent(Bool.self, forKey: .mirrored) ?? false
        side = try? container.decodeIfPresent(EntrySide.self, forKey: .side)
    }

    /// A library pose as it's added to a sequence. A one-sided one has no side until the user picks one (the user
    /// found both sides by default confusing), so practice does it once without naming a side, except in a section
    /// that switches sides, where it goes one side a round. The same as the website
    init(adding pose: Pose) {
        self.init(poseId: pose.id)
    }

    /// How many times in a row: 1 unless repeated
    var reps: Int { repetitions ?? 1 }

    /// How many times practice goes through the pose: its repeats, on each side when it works both
    var timesThrough: Int { reps * (side?.worksBoth == true ? 2 : 1) }

    /// The sides the pose works, in order: as chosen, or as its name says ("Left Thread the Needle"); nil when neither
    /// says. A flipped photo says nothing about the side: flipping only turns which way the person faces. The same as
    /// the website's sides.ts
    var sides: [BodySide]? {
        if let side { return side.sides }
        guard let name = customName,
              let range = name.range(of: #"\b(left|right)\b"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return BodySide(rawValue: name[range].lowercased()).map { [$0] }
    }

    /// The sides in a given round, from 1: a section that switches sides works the other ones every second round. In
    /// such a section a one-sided pose whose side isn't chosen yet starts on the right, then the left the next round;
    /// elsewhere it has no side until the user picks one. The same as the website's sides.ts
    func sides(round: Int, switchSides: Bool, oneSided: Bool) -> [BodySide]? {
        guard let sides = sides ?? (switchSides && oneSided ? [.right] : nil) else { return nil }
        return switchSides && round % 2 == 0 ? sides.map(\.other) : sides
    }

    /// Whether the pose is done one side at a time: the pose library says so, or a side is chosen or named
    func isOneSided(_ pose: Pose?) -> Bool {
        pose?.oneSided == true || sides != nil
    }

    /// The side the pose works first, which the user's own cues are written for: as chosen or named, else the right
    var firstSide: BodySide { sides?.first ?? .right }

    /// The cues to follow on a side, the first one when none is given: the user's own, written for the first side,
    /// or the library's. On the other side, right and left switch. The same as the website's sides.ts
    func cues(for pose: Pose?, on side: BodySide? = nil) -> [String] {
        let side = side ?? firstSide
        if customCues.isEmpty {
            return pose?.sampleCues(on: side) ?? []
        }
        return side == firstSide ? customCues : customCues.map(BodySide.swapped)
    }

    /// Chooses the side. The user's own cues follow the first side, so when a chosen or named side changes, their
    /// right and left switch too; cues written before any side was chosen are taken as they are
    mutating func choose(_ newSide: EntrySide) {
        let before = sides?.first
        side = newSide
        if let before, before != firstSide {
            customCues = customCues.map(BodySide.swapped)
        }
    }

    /// A repeat count as it's kept: only when it's more than once, and no more than the most allowed
    static func repetitions(_ count: Int?) -> Int? {
        guard let count, count >= 2 else { return nil }
        return min(count, maxRepetitions)
    }

    /// The same pose, with its names, timing and cues, as a new entry
    func copy() -> PoseEntry {
        PoseEntry(poseId: poseId, customCues: customCues, notes: notes, duration: duration, customName: customName,
                  customSanskrit: customSanskrit, breath: breath, repetitions: repetitions, mirrored: mirrored, side: side)
    }

    /// The user's own names take priority over the library pose's names
    func displayName(for pose: Pose?) -> String {
        customName ?? pose?.nameEnglish ?? "Unknown Pose"
    }

    func displaySanskrit(for pose: Pose?) -> String {
        customSanskrit ?? pose?.nameSanskrit ?? ""
    }

    /// Keeps the name only if it differs from the library pose's; an empty name falls back to the library one
    mutating func setName(_ name: String, for pose: Pose?) {
        let name = name.trimmingCharacters(in: .whitespaces)
        if let pose {
            customName = name.isEmpty || name == pose.nameEnglish ? nil : name
        } else if !name.isEmpty {
            // Poses the user created have no library name to fall back on
            customName = name
        }
    }

    /// An empty Sanskrit name hides the library one
    mutating func setSanskrit(_ sanskrit: String, for pose: Pose?) {
        let sanskrit = sanskrit.trimmingCharacters(in: .whitespaces)
        customSanskrit = sanskrit == (pose?.nameSanskrit ?? "") ? nil : sanskrit
    }
}
