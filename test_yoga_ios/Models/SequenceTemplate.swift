//
//  SequenceTemplate.swift
//  test_yoga_ios
//

import SwiftUI

/// One of YogaGeek's ready-made sequences in the Templates tab, kept in Firestore and changed by admins in
/// TemplateEditorView (or by seed_templates.py). It's a starting point: poses in sections, which an admin can rename,
/// flip, repeat or time as in a sequence, and about how long it takes.
struct SequenceTemplate: Identifiable, Hashable {
    let id: String
    let name: String
    let description: String
    /// What it's for, such as "Morning Stretch"; the Templates tab groups templates by it
    let goal: String
    let minutes: Int
    let level: String
    let sections: [Section]
    /// Where its goal comes in the Templates tab, at its first template's place; within a goal, shorter templates come
    /// first, and this breaks ties
    var order = 0
    /// Shown to everyone once an admin has reviewed it; until then only admins see it
    var published = false

    struct Section: Hashable {
        let name: String
        /// About how long the section takes over all its rounds: its own time, its poses', or a share of the minutes
        let seconds: Int
        /// The poses with what an admin set for each, as in a sequence; older templates keep only the pose ids
        let poses: [PoseEntry]
        /// Seconds for each round, when an admin gave the section a time of its own
        var sectionDuration: Int?
        /// Rounds of the poses, 2 or more
        var repetitions: Int?
        /// Each round after the first works the other side of the one-sided poses
        var switchSides = false

        var poseIds: [String] { poses.map(\.poseId) }
        var rounds: Int { repetitions ?? 1 }
        /// Whether the section has its own time or its poses have durations, rather than a share of the minutes
        var isTimed: Bool { sectionDuration != nil || poses.contains { $0.duration != nil } }
    }

    var poseIds: [String] { sections.flatMap(\.poseIds) }

    /// The goal whose templates anyone can see; the others open with a free account, as on the website
    static let freeGoal = "Morning Stretch"

    /// The levels an admin can choose from
    static let levels = ["Beginner", "All levels", "Intermediate", "Advanced"]

    /// Splits the minutes between sections by their number of poses, rounded to 15 seconds, the longest section
    /// taking what rounding leaves; the same as seed_templates.py and the website
    static func sectionSeconds(poseCounts: [Int], minutes: Int) -> [Int] {
        sectionSeconds(poseCounts: poseCounts, total: minutes * 60)
    }

    private static func sectionSeconds(poseCounts: [Int], total: Int) -> [Int] {
        let poses = poseCounts.reduce(0, +), step = 15.0
        guard poses > 0 else { return poseCounts.map { _ in 0 } }
        var seconds = poseCounts.map { Int((Double(total * $0) / Double(poses) / step).rounded(.toNearestOrEven) * step) }
        if let longest = poseCounts.firstIndex(of: poseCounts.max() ?? 0) {
            seconds[longest] += total - seconds.reduce(0, +)
        }
        return seconds
    }

    /// Each section's time over all its rounds: a section with a time of its own, or poses with durations, takes
    /// that long, and the others share what's left of the minutes by how many poses practice goes through
    static func sectionSeconds(for sections: [YogaSection], minutes: Int) -> [Int] {
        let timed = sections.map { section -> Int? in
            section.sectionDuration != nil || section.poses.contains { $0.duration != nil } ? section.effectiveDuration : nil
        }
        let untimed = sections.indices.filter { timed[$0] == nil }
        let left = max(0, minutes * 60 - timed.compactMap(\.self).reduce(0, +))
        let shares = sectionSeconds(
            poseCounts: untimed.map { sections[$0].poses.reduce(0) { $0 + $1.timesThrough } * sections[$0].rounds },
            total: left
        )
        var seconds = timed.map { $0 ?? 0 }
        for (index, share) in zip(untimed, shares) {
            seconds[index] = share
        }
        return seconds
    }

    /// A new sequence of the template's poses, to practice as is or to save and make your own
    func makeSequence(group: String = "My Sequences") -> YogaSequence {
        YogaSequence(
            name: name,
            description: description,
            sections: sections.map { section in
                YogaSection(
                    name: section.name,
                    poses: section.poses.map { $0.copy() },
                    // A section without a time of its own practices for its share of the minutes, each round alike
                    sectionDuration: section.sectionDuration
                        ?? (section.isTimed || section.seconds == 0 ? nil : section.seconds / section.rounds),
                    repetitions: section.repetitions,
                    switchSides: section.switchSides
                )
            },
            group: group,
            targetDuration: sections.reduce(0) { $0 + $1.seconds }
        )
    }

    var goalStyle: TemplateGoalStyle { TemplateGoalStyle(goal: goal) }
}

/// Each goal's symbol and color; a goal added after this version of the app gets sparkles in sage
struct TemplateGoalStyle {
    let symbol: String
    let color: Color

    init(goal: String) {
        switch goal {
        case "Morning Stretch": (symbol, color) = ("sunrise.fill", Color(red: 0.89, green: 0.62, blue: 0.27))
        case "Warm-Up": (symbol, color) = ("flame.fill", Color(red: 0.86, green: 0.47, blue: 0.33))
        case "Peak Pose Prep": (symbol, color) = ("mountain.2.fill", Color(red: 0.56, green: 0.42, blue: 0.68))
        case "Full Body Flow": (symbol, color) = ("figure.flexibility", Color.yogaPrimary)
        case "Core Strength": (symbol, color) = ("bolt.fill", Color(red: 0.85, green: 0.39, blue: 0.38))
        case "Hips & Hamstrings": (symbol, color) = ("figure.cooldown", Color(red: 0.79, green: 0.44, blue: 0.60))
        // A column of vertebrae, like the website's spine icon
        case "Back & Posture": (symbol, color) = ("lines.measurement.vertical", Color(red: 0.27, green: 0.58, blue: 0.60))
        case "Balance & Focus": (symbol, color) = ("scope", Color(red: 0.35, green: 0.53, blue: 0.78))
        case "Wind Down": (symbol, color) = ("moon.stars.fill", Color(red: 0.42, green: 0.43, blue: 0.72))
        // Heart openers, as on the website
        case "Shoulders & Chest": (symbol, color) = ("heart.fill", Color(red: 0.35, green: 0.64, blue: 0.51))
        default: (symbol, color) = ("sparkles", Color.yogaPrimary)
        }
    }
}
