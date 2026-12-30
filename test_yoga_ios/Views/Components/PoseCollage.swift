//
//  PoseCollage.swift
//  test_yoga_ios
//

import SwiftUI

/// Three of a sequence's poses fanned out, the one furthest along in the middle and a little larger, over a wash of a
/// color with its symbol in the corner: a template's goal, or the group one of your own sequences is in
struct PoseCollage: View {
    let poseIds: [String]
    let posesById: [String: Pose]
    let color: Color
    let symbol: String
    var photoHeight: CGFloat

    var body: some View {
        let featured = Self.featured(poseIds, posesById: posesById)
        let width = photoHeight * 0.8
        let spread = width * 0.82

        ZStack {
            LinearGradient(
                colors: [color.opacity(0.32), color.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: symbol)
                .font(.system(size: photoHeight * 0.9, weight: .bold))
                .foregroundStyle(color.opacity(0.18))
                .rotationEffect(.degrees(-12))
                .offset(x: photoHeight * 1.25, y: photoHeight * 0.35)

            // Drawn from the sides in, so the middle photo sits on top
            ForEach([0, 2, 1], id: \.self) { slot in
                if slot < featured.count {
                    let isMiddle = slot == 1
                    photo(featured[slot])
                        .frame(width: isMiddle ? width * 1.12 : width, height: isMiddle ? photoHeight * 1.12 : photoHeight)
                        .rotationEffect(.degrees(isMiddle ? 0 : slot == 0 ? -9 : 9))
                        .offset(x: isMiddle ? 0 : slot == 0 ? -spread : spread, y: isMiddle ? -2 : 6)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func photo(_ pose: Pose) -> some View {
        PosePhoto(imageURL: pose.imageURL)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.yogaCardBackground, lineWidth: 3))
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }

    /// Different poses from early, late and the middle of the sequence, in the order left, middle, right
    static func featured(_ poseIds: [String], posesById: [String: Pose]) -> [Pose] {
        guard !poseIds.isEmpty else { return [] }
        var picked: [String] = []
        for share in [0.25, 0.8, 0.5] {
            let start = Int((Double(poseIds.count - 1) * share).rounded())
            // The nearest pose not picked yet, looking further along first
            let order = Array(poseIds[start...]) + Array(poseIds[..<start].reversed())
            if let id = order.first(where: { !picked.contains($0) && posesById[$0] != nil }) {
                picked.append(id)
            }
        }
        return picked.compactMap { posesById[$0] }
    }
}

/// One pose from late in a sequence, where its peak usually is, as a cover photo fading into its group's color at the
/// bottom. The user's own sequences use it, so they look like their own beside the templates' fanned photos
struct SequenceCover: View {
    let sequence: YogaSequence
    let posesById: [String: Pose]
    let style: SequenceGroupStyle
    /// How far up the color reaches, from the bottom
    var fade: CGFloat = 0.65

    var body: some View {
        ZStack {
            LinearGradient(colors: [style.color.opacity(0.35), style.color.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let entry = coverEntry, let pose = posesById[entry.poseId] {
                PosePhoto(imageURL: pose.imageURL)
                    .scaleEffect(x: entry.mirrored ? -1 : 1)
            } else {
                Image(systemName: style.symbol)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(style.color.opacity(0.4))
            }
        }
        .overlay {
            LinearGradient(
                stops: [.init(color: style.color.opacity(0), location: 1 - fade), .init(color: style.color.opacity(0.92), location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var coverEntry: PoseEntry? {
        let entries = sequence.sections.flatMap(\.poses).filter { posesById[$0.poseId] != nil }
        guard !entries.isEmpty else { return nil }
        return entries[Int((Double(entries.count - 1) * 0.7).rounded())]
    }
}

/// A sequence's first few poses as overlapping circles, then how many more there are
struct PoseBubbles: View {
    let sequence: YogaSequence
    let posesById: [String: Pose]
    var size: CGFloat = 26
    var shown = 4

    var body: some View {
        // Each pose once, in order
        var seen = Set<String>()
        let poses = sequence.poseIds.filter { seen.insert($0).inserted }.compactMap { posesById[$0] }
        return HStack(spacing: -size * 0.32) {
            ForEach(poses.prefix(shown)) { pose in
                PosePhoto(imageURL: pose.imageURL)
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.yogaCardBackground, lineWidth: 2))
            }
            if poses.count > shown {
                Text("+\(poses.count - shown)")
                    .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: size, minHeight: size)
                    .padding(.horizontal, 4)
                    .background(Color(.systemGray6), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.yogaCardBackground, lineWidth: 2))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A color and symbol for each group of the user's sequences, from the same palette as the templates' goals: the
/// groups take the colors in turn, in the order they're listed, so no two share one until there are more groups than
/// colors. The group sequences go in by default is sage
struct SequenceGroupStyle {
    let symbol: String
    let color: Color

    /// The same colors and symbols, in the same order, as the website's groupStyle.ts
    private static let palette: [(String, Color)] = [
        ("sunrise.fill", Color(red: 0.89, green: 0.62, blue: 0.27)),
        ("flame.fill", Color(red: 0.86, green: 0.47, blue: 0.33)),
        ("mountain.2.fill", Color(red: 0.56, green: 0.42, blue: 0.68)),
        ("bolt.fill", Color(red: 0.85, green: 0.39, blue: 0.38)),
        ("heart.fill", Color(red: 0.79, green: 0.44, blue: 0.60)),
        ("scope", Color(red: 0.27, green: 0.58, blue: 0.60)),
        ("wind", Color(red: 0.35, green: 0.53, blue: 0.78)),
        ("moon.stars.fill", Color(red: 0.42, green: 0.43, blue: 0.72)),
        ("leaf.fill", Color(red: 0.35, green: 0.64, blue: 0.51)),
    ]

    /// `groups` is every group, as listed; a group not among them gets a color from its name
    init(group: String, groups: [String]) {
        guard group != YogaSequence.defaultGroup else {
            (symbol, color) = ("sparkles", Color.yogaPrimary)
            return
        }
        let others = groups.filter { $0 != YogaSequence.defaultGroup }
        // Swift's own hash changes from launch to launch, so the name's is worked out here
        let index = others.firstIndex(of: group)
            ?? group.utf8.reduce(2_166_136_261) { ($0 ^ Int($1)) &* 16_777_619 & 0xffff_ffff }
        (symbol, color) = Self.palette[index % Self.palette.count]
    }
}

extension YogaSequence {
    /// Where sequences go when they aren't made inside a group
    static let defaultGroup = "My Sequences"

    /// Its group's color and symbol, among all of the user's groups
    func groupStyle(among groups: [String]) -> SequenceGroupStyle { SequenceGroupStyle(group: group, groups: groups) }

    var displayName: String { name.isEmpty ? "Untitled Sequence" : name }

    /// Every pose, in order, for its collage
    var poseIds: [String] { sections.flatMap { $0.poses.map(\.poseId) } }

    /// "N poses · N sections", for cards
    var sizeSummary: String {
        let poses = totalPoseCount == 1 ? "1 pose" : "\(totalPoseCount) poses"
        let sectionCount = sections.count == 1 ? "1 section" : "\(sections.count) sections"
        return "\(poses) · \(sectionCount)"
    }

    /// "12 min", or "45 sec" for a short one; nil when there's no time to show yet
    var durationLabel: String? {
        guard totalDuration > 0 else { return nil }
        return totalDuration < 60 ? "\(totalDuration) sec" : "\(totalDuration / 60) min"
    }
}
