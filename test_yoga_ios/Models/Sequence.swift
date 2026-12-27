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

    /// How many times practice goes through the poses: 1 unless repeated
    var rounds: Int { repetitions ?? 1 }

    /// One round's pose durations, each as many times as it repeats (ignoring section override)
    var poseDuration: Int {
        poses.reduce(0) { $0 + ($1.duration ?? 0) * $1.reps }
    }

    /// Effective duration: section override if set, otherwise from the poses, for all the rounds
    var effectiveDuration: Int {
        (sectionDuration ?? poseDuration) * rounds
    }

    init(id: String = UUID().uuidString, name: String = "New Section", poses: [PoseEntry] = [], sectionDuration: Int? = nil, repetitions: Int? = nil) {
        self.id = id
        self.name = name
        self.poses = poses
        self.sectionDuration = sectionDuration
        self.repetitions = repetitions
    }

    /// The same section, with copies of its poses, under new ids
    func copy() -> YogaSection {
        YogaSection(name: name, poses: poses.map { $0.copy() }, sectionDuration: sectionDuration, repetitions: repetitions)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, poses, sectionDuration, repetitions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        poses = try container.decode([PoseEntry].self, forKey: .poses)
        sectionDuration = try container.decodeIfPresent(Int.self, forKey: .sectionDuration)
        repetitions = try container.decodeIfPresent(Int.self, forKey: .repetitions)
    }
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

    /// The most times a pose can repeat in a row, or a section can go round; the same as the website
    static let maxRepetitions = 99

    init(id: String = UUID().uuidString, poseId: String, customCues: [String] = [], notes: String = "", duration: Int? = nil, customName: String? = nil, customSanskrit: String? = nil, breath: String = "", repetitions: Int? = nil, mirrored: Bool = false) {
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
    }

    enum CodingKeys: String, CodingKey {
        case id, poseId, customCues, notes, duration, customName, customSanskrit, breath, repetitions, mirrored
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
    }

    /// How many times in a row: 1 unless repeated
    var reps: Int { repetitions ?? 1 }

    /// A repeat count as it's kept: only when it's more than once, and no more than the most allowed
    static func repetitions(_ count: Int?) -> Int? {
        guard let count, count >= 2 else { return nil }
        return min(count, maxRepetitions)
    }

    /// The same pose, with its names, timing and cues, as a new entry
    func copy() -> PoseEntry {
        PoseEntry(poseId: poseId, customCues: customCues, notes: notes, duration: duration, customName: customName,
                  customSanskrit: customSanskrit, breath: breath, repetitions: repetitions, mirrored: mirrored)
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
