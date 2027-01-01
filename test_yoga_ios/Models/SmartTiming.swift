//
//  SmartTiming.swift
//  test_yoga_ios
//

import Foundation

/// Smart timing: shares a section's time between its poses, so practice moves on by itself. Resting poses get longer,
/// arm balances and passing poses like Chaturanga shorter, and each side of a pose the same. A pose with a duration
/// of its own keeps it, and the others share the rest. The same as the website's lib/smartTiming.ts
enum SmartTiming {
    /// Poses without a duration, in a section where others have one but the section has no time, get this many seconds
    static let defaultPoseDuration = 30
    /// No pose gets less than this, even when the section then runs over its time
    private static let shortest = 3

    /// Poses passed through on the way to the next one
    private static let passing: Set<String> = [
        "four-limbed-staff-pose", "knees-chest-chin", "upward-facing-dog", "half-forward-fold-with-hands-on-shins",
    ]

    /// How long a pose is held, next to an ordinary one at 1
    private static func weight(_ entry: PoseEntry, _ pose: Pose?) -> Double {
        if entry.poseId == "corpse-pose" { return 3 }
        // Several times in a row are movements rather than holds
        let each = entry.reps > 1 ? 0.5 : 1
        let has = { (category: String) in pose?.categories.contains(category) == true }
        if passing.contains(entry.poseId) { return 0.5 * each }
        if has("Restorative") && !has("Standing") { return 1.5 * each }
        if has("Arm Balance") { return 0.6 * each }
        return each
    }

    private static func roundWeight(_ section: YogaSection, _ poses: [String: Pose]) -> Double {
        section.poses.reduce(0) { $0 + weight($1, poses[$1.poseId]) * Double($1.timesThrough) }
    }

    /// One round of a section whose poses have durations but which has no time of its own, as practice runs it
    private static func ownSeconds(_ section: YogaSection) -> Int {
        section.poses.reduce(0) { $0 + ($1.duration ?? defaultPoseDuration) * $1.timesThrough }
    }

    /// The time for one round of each section, by id: its own, or a share of what the timed sections leave of the
    /// sequence's target length, bigger for a section with more to do. Sections with neither aren't in it
    static func sectionSeconds(_ sequence: YogaSequence, poses: [String: Pose]) -> [String: Int] {
        var result: [String: Int] = [:]
        let withPoses = sequence.sections.filter { !$0.poses.isEmpty }
        var left = sequence.targetDuration
        for section in withPoses where section.isTimed {
            if let seconds = section.sectionDuration { result[section.id] = seconds }
            left -= (section.sectionDuration ?? ownSeconds(section)) * section.rounds
        }
        let untimed = withPoses.filter { !$0.isTimed }
        let total = untimed.reduce(0) { $0 + roundWeight($1, poses) * Double($1.rounds) }
        if left > 0 {
            for section in untimed {
                result[section.id] = Int((Double(left) * roundWeight(section, poses) / total).rounded(.down))
            }
        }
        return result
    }

    /// Seconds for each time through each pose without a duration, by entry id, so that one round takes `seconds`.
    /// Both sides and every repeat of a pose always get the same, so a round can end a second or so early
    static func poseShares(_ section: YogaSection, seconds: Int, poses: [String: Pose]) -> [String: Int] {
        let open = section.poses.filter { $0.duration == nil }
        let left = max(0, seconds - section.poses.reduce(0) { $0 + ($1.duration ?? 0) * $1.timesThrough })
        let total = open.reduce(0) { $0 + weight($1, poses[$1.poseId]) * Double($1.timesThrough) }
        var parts = open.enumerated().map { order, entry -> Part in
            let exact = Double(left) * weight(entry, poses[entry.poseId]) / total
            let whole = exact.rounded(.down)
            return Part(order: order, id: entry.id, times: entry.timesThrough, seconds: max(shortest, Int(whole)), lost: exact - whole)
        }
        // The seconds lost to rounding go to the poses that lost the most
        var spare = left - parts.reduce(0) { $0 + $1.seconds * $1.times }
        parts.sort { $0.lost != $1.lost ? $0.lost > $1.lost : $0.order < $1.order }
        while parts.contains(where: { $0.times <= spare }) {
            for index in parts.indices where parts[index].times <= spare {
                parts[index].seconds += 1
                spare -= parts[index].times
            }
        }
        return Dictionary(uniqueKeysWithValues: parts.map { ($0.id, $0.seconds) })
    }

    /// A pose's share while it's worked out: its seconds for each time through, and what rounding down took off
    private struct Part {
        let order: Int
        let id: String
        let times: Int
        var seconds: Int
        let lost: Double
    }

    /// One round of a section with its poses' shares: longer than its time when that's too short for its poses
    static func sharedRoundSeconds(_ section: YogaSection, shares: [String: Int]) -> Int {
        section.poses.reduce(0) { $0 + ($1.duration ?? shares[$1.id] ?? 0) * $1.timesThrough }
    }

    /// "45s", "1 min", "1 min 5s", as the website writes a share
    static func exactDuration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        let rest = seconds % 60
        return "\(seconds / 60) min" + (rest > 0 ? " \(rest)s" : "")
    }
}

extension YogaSection {
    /// Whether the section has a time of its own or its poses have durations
    var isTimed: Bool { sectionDuration != nil || poses.contains { $0.duration != nil } }
}
