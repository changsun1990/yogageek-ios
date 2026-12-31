//
//  PoseSuggestions.swift
//  test_yoga_ios
//

import Foundation

/// Suggests poses to add to a section. Ones that follow easily from the pose before come first, then ones that fit what
/// the section is for, by its name ("Integration", "Sun A", "Cool Down"), then ones most people know and use; the
/// first pose of a sequence is an easy one to warm up with. What follows what, and what goes in each kind of section,
/// comes from YogaGeek's templates and the user's own sequences, and a pose is popular ("hot") by how many templates
/// use it, until there are people's sequences to count. The same as the website's poseSuggestions.ts
enum PoseSuggestions {

    // MARK: - Kinds of section

    enum Kind {
        case start, warmUp, sunA, sunB, standing, balance, core, peak, hips, twist, backbend, floor, coolDown, rest
    }

    private struct SectionKind {
        let kind: Kind
        /// Ways a section's name says it; any of them among the name's words
        let phrases: [String]
        /// Not when the name also says this, as "Sun B" isn't "Sun A"
        var unless: Kind?
        /// Poses a teacher reaches for first
        var poses: [String] = []
        var categories: [String] = []
        var positions: [Position] = []
        /// Easy poses: harder ones fit less
        var gentle = false
        /// Poses to build up to: harder ones fit more
        var challenging = false
    }

    private static let sectionKinds: [SectionKind] = [
        // The very beginning, gathering energy and heat before stronger movement
        SectionKind(
            kind: .start,
            phrases: [
                "integration", "integrate", "arrive", "arrival", "arriving", "centering", "center", "centre", "begin",
                "beginning", "intention", "welcome", "check in", "breathe", "breath", "breathing", "landing",
            ],
            poses: [
                "child-pose", "cat-cow-flow", "easy-pose", "easy-pose-with-side-bend", "tabletop-pose", "easy-pose-with-a-twist",
                "seated-cat-cow", "hands-at-heart-center", "seated-mountain-pose", "thread-the-needle-pose", "reclined-bound-angle-pose",
            ],
            categories: ["Seated", "Restorative"],
            positions: [.seat, .knees, .kneel, .supine],
            gentle: true
        ),
        SectionKind(
            kind: .warmUp,
            phrases: [
                "warm", "warm up", "warmup", "warming", "wake", "awaken", "awake", "mobilize", "mobilise", "mobility", "loosen",
                "activate", "activation", "energize", "energise", "rise", "reach", "get moving", "morning",
            ],
            poses: [
                "cat-cow-flow", "downward-facing-dog", "child-pose", "tabletop-pose", "low-lunge", "bird-dog-pose", "mountain-pose",
                "arms-overhead", "standing-side-stretch", "thread-needle-flow",
            ],
            positions: [.knees, .dog, .stand, .seat, .lunge],
            gentle: true
        ),
        // Sun Salutation B: a stronger flow for the whole body, lunges and the arms moving with them
        SectionKind(
            kind: .sunB,
            phrases: ["sun b", "salutation b", "surya b", "namaskar b"],
            poses: [
                "chair-pose", "warrior-i", "high-lunge", "low-lunge", "runners-lunge", "warrior-ii", "reverse-warrior",
                "extended-side-angle", "four-limbed-staff-pose", "upward-facing-dog", "downward-facing-dog", "standing-forward-fold",
                "half-forward-fold-with-hands-on-shins", "mountain-pose",
            ],
            categories: ["Standing"],
            positions: [.stand, .lunge, .dog]
        ),
        // Sun Salutation A: the first long warm-up, standing and steady, moving mostly the arms and legs, with some core
        // and spine
        SectionKind(
            kind: .sunA,
            phrases: ["sun a", "salutation a", "surya a", "namaskar a", "sun salutation", "salutation", "surya", "namaskar", "sun"],
            unless: .sunB,
            poses: [
                "mountain-pose", "arms-overhead", "standing-forward-fold", "half-forward-fold-with-hands-on-shins", "plank-pose",
                "four-limbed-staff-pose", "upward-facing-dog", "cobra-pose", "baby-cobra-pose", "downward-facing-dog",
            ],
            categories: ["Standing", "Forward Bend"],
            positions: [.stand, .dog, .prone]
        ),
        SectionKind(
            kind: .standing,
            phrases: ["standing", "stand", "warrior", "lunge", "leg", "lower body", "build", "strength", "strong", "power"],
            categories: ["Standing"],
            positions: [.stand, .lunge, .squat]
        ),
        SectionKind(kind: .balance, phrases: ["balance", "balancing", "focus", "steady", "stability"], categories: ["Balance"]),
        SectionKind(
            kind: .core,
            phrases: ["core", "abs", "ab", "abdominal", "plank", "fire", "strength", "strong", "power"],
            categories: ["Core"],
            positions: [.dog, .supine, .seat]
        ),
        SectionKind(
            kind: .peak,
            phrases: ["peak", "apex", "challenge", "arm balance", "inversion", "invert", "crow", "headstand", "handstand"],
            categories: ["Arm Balance", "Inversion"],
            positions: [.arm, .invert],
            challenging: true
        ),
        SectionKind(kind: .hips, phrases: ["hip", "hip opener", "pigeon", "groin", "lower body"], categories: ["Hip Opener"]),
        SectionKind(kind: .twist, phrases: ["twist", "spine", "spinal", "detox", "wring"], categories: ["Twist"]),
        SectionKind(
            kind: .backbend,
            phrases: ["backbend", "back bend", "chest", "heart", "upper body", "shoulder", "wheel"],
            categories: ["Backbend", "Chest"]
        ),
        SectionKind(
            kind: .floor,
            phrases: [
                "floor", "seated", "sit", "sitting", "mat", "kneeling", "kneel", "tabletop", "table", "on your back", "reclined",
                "reclining", "supine", "lie down", "lying", "belly", "prone",
            ],
            positions: [.seat, .supine, .prone, .knees, .kneel]
        ),
        SectionKind(
            kind: .coolDown,
            phrases: [
                "cool", "cool down", "cooldown", "wind down", "unwind", "release", "soften", "recover", "recovery", "restore",
                "stretch", "fold", "slow", "slow down",
            ],
            categories: ["Forward Bend", "Hip Opener", "Twist", "Restorative"],
            positions: [.seat, .supine, .knees],
            gentle: true
        ),
        SectionKind(
            kind: .rest,
            phrases: [
                "rest", "surrender", "savasana", "shavasana", "final", "relax", "relaxation", "close", "closing", "finish", "end",
                "ending", "sleep", "bedtime", "meditation", "meditate", "stillness", "corpse",
            ],
            poses: [
                "corpse-pose", "legs-up-the-wall", "happy-baby-pose", "supine-spinal-twist", "child-pose", "wind-relieving-pose",
                "reclined-bound-angle-pose", "supported-bridge-pose",
            ],
            categories: ["Restorative"],
            positions: [.supine, .knees, .seat],
            gentle: true
        ),
    ]

    private static let phrases: [Kind: [String]] = Dictionary(uniqueKeysWithValues: sectionKinds.map { kind in
        (kind.kind, kind.phrases.map { " \(PoseFinder.words(in: $0).joined(separator: " ")) " })
    })

    /// What a section is for, by its name: none for a name like "Test", several for "Standing and Balance"
    static func kinds(of sectionName: String) -> [Kind] {
        let text = " \(PoseFinder.words(in: sectionName).joined(separator: " ")) "
        let found = sectionKinds.filter { kind in phrases[kind.kind]?.contains { text.contains($0) } == true }
        return found.filter { kind in !found.contains { $0.kind == kind.unless } }.map(\.kind)
    }

    // MARK: - Moving from one pose to the next

    /// How the body rests in a pose, as the 3D teacher has it (PosePositions.swift)
    enum Position: CaseIterable {
        case stand, lunge, squat, dog, arm, invert, knees, kneel, seat, supine, prone, shoulders
    }

    /// Positions one easy move apart, such as stepping from standing into a lunge
    private static let nextTo: [Position: [Position]] = [
        .stand: [.lunge, .squat, .dog],
        .lunge: [.dog, .knees],
        .squat: [.seat, .arm],
        .dog: [.knees, .prone, .invert, .arm],
        .invert: [.knees],
        .knees: [.kneel, .seat, .prone],
        .kneel: [.seat],
        .seat: [.supine],
        .supine: [.shoulders],
    ]

    /// Moves from each position to each other, the fewest
    private static let moves: [Position: [Position: Int]] = {
        var near: [Position: Set<Position>] = [:]
        for (from, list) in nextTo {
            for to in list {
                near[from, default: []].insert(to)
                near[to, default: []].insert(from)
            }
        }
        var moves: [Position: [Position: Int]] = [:]
        for start in Position.allCases {
            var found = [start: 0]
            var queue = [start]
            while !queue.isEmpty {
                let at = queue.removeFirst()
                for next in near[at] ?? [] where found[next] == nil {
                    found[next] = found[at]! + 1
                    queue.append(next)
                }
            }
            moves[start] = found
        }
        return moves
    }()

    private static let positionOfPose: [String: Position] = Dictionary(
        Position.poses.flatMap { position, ids in ids.map { ($0, position) } },
        uniquingKeysWith: { first, _ in first }
    )

    /// For a pose the 3D teacher doesn't know yet, by its first category that says
    private static let categoryPosition: [String: Position] = [
        "Standing": .stand, "Balance": .stand, "Seated": .seat, "Prone": .prone, "Inversion": .invert, "Arm Balance": .arm,
        "Restorative": .supine, "Forward Bend": .stand,
    ]

    private static func position(of pose: Pose) -> Position? {
        positionOfPose[pose.id] ?? pose.categories.lazy.compactMap { categoryPosition[$0] }.first
    }

    /// How easily the body gets from one pose to the other: 1 in the same position, nothing when it's far
    private static func ease(from: Pose, to: Pose) -> Double {
        guard let a = position(of: from), let b = position(of: to) else { return 0.5 }
        switch moves[a]?[b] {
        case 0: return 1
        case 1: return 0.7
        case 2: return 0.3
        default: return 0
        }
    }

    // MARK: - What people use

    struct Use {
        /// How many templates have each pose
        var templates: [String: Int] = [:]
        /// How many times each pose comes straight after another, in templates and the user's sequences
        var next: [String: [String: Int]] = [:]
        /// How many of the templates' sections of each kind there are, and how many have each pose
        var inKind: [Kind: (sections: Int, poses: [String: Int])] = [:]
        /// How many templates open with each pose, among their first three
        var opening: [String: Int] = [:]
        /// How many of the user's sequences have each pose
        var yours: [String: Int] = [:]
        /// The poses templates use most, shown with a flame
        var hot: Set<String> = []

        /// Up to this many poses are hot, the ones in the most templates, if they're in at least `hotLeast`
        private static let hotCount = 10
        private static let hotLeast = 5

        init() {}

        init(templates: [SequenceTemplate], sequences: [YogaSequence]) {
            for template in templates {
                let ids = Self.libraryIds(template.sections.flatMap(\.poses))
                Set(ids).forEach { self.templates[$0, default: 0] += 1 }
                Set(ids.prefix(3)).forEach { opening[$0, default: 0] += 1 }
                follow(ids)
                for section in template.sections {
                    for kind in PoseSuggestions.kinds(of: section.name) {
                        var counts = inKind[kind] ?? (sections: 0, poses: [:])
                        counts.sections += 1
                        Set(Self.libraryIds(section.poses)).forEach { counts.poses[$0, default: 0] += 1 }
                        inKind[kind] = counts
                    }
                }
            }
            for sequence in sequences {
                let ids = Self.libraryIds(sequence.sections.flatMap(\.poses))
                Set(ids).forEach { yours[$0, default: 0] += 1 }
                follow(ids)
            }
            let most = self.templates.values.sorted(by: >)
            let least = max(Self.hotLeast, most.count >= Self.hotCount ? most[Self.hotCount - 1] : 0)
            hot = Set(self.templates.filter { $0.value >= least }.keys)
        }

        private static func libraryIds(_ poses: [PoseEntry]) -> [String] {
            poses.map(\.poseId).filter { !$0.hasPrefix("custom-") }
        }

        private mutating func follow(_ ids: [String]) {
            for (id, after) in zip(ids, ids.dropFirst()) where after != id {
                next[id, default: [:]][after, default: 0] += 1
            }
        }
    }

    // MARK: - Suggestions

    /// Where poses are being added: at the end of one of a sequence's sections
    struct Place {
        var sections: [YogaSection]
        var index: Int
        /// The category a guided sequence is built around
        var focus: String?
    }

    /// Poses most practitioners know
    private static let familiar: Set<String> = [
        "downward-facing-dog", "child-pose", "mountain-pose", "warrior-i", "warrior-ii", "warrior-iii", "reverse-warrior",
        "triangle-pose", "extended-side-angle", "tree-pose", "chair-pose", "plank-pose", "four-limbed-staff-pose",
        "upward-facing-dog", "cobra-pose", "cat-cow-flow", "tabletop-pose", "standing-forward-fold", "arms-overhead",
        "half-forward-fold-with-hands-on-shins", "low-lunge", "high-lunge", "runners-lunge", "bridge-pose", "half-pigeon-pose",
        "seated-forward-fold", "butterfly-pose", "happy-baby-pose", "supine-spinal-twist", "corpse-pose", "easy-pose",
        "boat-pose", "crow-pose", "camel-pose", "half-moon-pose-(ardha-chandrasana)", "eagle-pose", "garland-pose",
        "half-cobra-on-forearms", "locust-pose", "dancers-pose", "legs-up-the-wall", "shoulder-stand", "bound-headstand",
        "full-wheel-pose-(chakrasana)", "side-plank-pose", "pyramid-pose",
    ]

    private static let rules: [Kind: SectionKind] = Dictionary(uniqueKeysWithValues: sectionKinds.map { ($0.kind, $0) })

    /// How well a pose fits a kind of section, about 0 to 3
    private static func fit(_ kind: Kind, _ pose: Pose, _ use: Use) -> Double {
        guard let rule = rules[kind] else { return 0 }
        var score = rule.poses.contains(pose.id) ? 1.0 : 0
        if let learned = use.inKind[kind], learned.sections > 0 {
            score += min(1, 2 * Double(learned.poses[pose.id] ?? 0) / Double(learned.sections))
        }
        if let index = rule.categories.compactMap({ pose.categories.firstIndex(of: $0) }).min() {
            score += index == 0 ? 0.6 : 0.4
        }
        // Staying on the floor to cool down, standing to salute the sun
        if let position = position(of: pose), !rule.positions.isEmpty {
            score += rule.positions.contains(position) ? 0.3 : -0.3
        }
        if rule.gentle {
            score -= pose.difficulty == .advanced ? 1.5 : pose.difficulty == .intermediate ? 0.5 : 0
        }
        if rule.challenging {
            score += pose.difficulty == .advanced ? 0.5 : pose.difficulty == .beginner ? -0.5 : 0
        }
        return score
    }

    private static func startBonus(_ difficulty: PoseDifficulty) -> Double {
        switch difficulty {
        case .beginner: 1
        case .intermediate: 0
        case .advanced: -1.5
        }
    }

    /// The poses to suggest adding at a place, best first, from the poses given (the library, or some of it)
    static func suggest(at place: Place, from poses: [Pose], posesById: [String: Pose], use: Use, count: Int = 8) -> [Pose] {
        guard place.sections.indices.contains(place.index) else { return [] }
        let section = place.sections[place.index]
        let before = place.sections.prefix(place.index + 1).flatMap(\.poses).filter { posesById[$0.poseId] != nil }
        let previous = before.last.flatMap { posesById[$0.poseId] }
        let named = kinds(of: section.name)
        // The first pose of all is an easy one to warm up with
        let kinds: [Kind] = !named.isEmpty || previous != nil ? named : [.start, .warmUp]
        var inSection: [String: Int] = [:]
        section.poses.forEach { inSection[$0.poseId, default: 0] += 1 }

        let scored: [(pose: Pose, score: Double)] = poses.compactMap { pose in
            if pose.id == previous?.id { return nil }
            // Moving on easily from the pose before matters most
            var score = 0.0
            if let previous {
                let times = use.next[previous.id]?[pose.id] ?? 0
                let learned = times > 0 ? 0.6 + 0.4 * min(1, Double(times - 1) / 3) : 0
                let easy = ease(from: previous, to: pose)
                score += 1.8 * learned + 1.2 * easy - (learned > 0 || easy > 0 ? 0 : 1.5)
            }
            score += 1.2 * (kinds.map { fit($0, pose, use) }.max() ?? 0)
            score += (familiar.contains(pose.id) ? 0.5 : 0) + 0.8 * Double(min(use.templates[pose.id] ?? 0, 15)) / 15
                + 0.4 * Double(min(use.yours[pose.id] ?? 0, 5)) / 5
            if previous == nil {
                score += startBonus(pose.difficulty) + 0.8 * Double(min(use.opening[pose.id] ?? 0, 5)) / 5
            }
            if let focus = place.focus, pose.categories.contains(focus) { score += 0.8 }
            score -= 0.6 * Double(inSection[pose.id] ?? 0)
            return (pose, score)
        }

        return scored
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                let usesA = use.templates[a.pose.id] ?? 0, usesB = use.templates[b.pose.id] ?? 0
                if usesA != usesB { return usesA > usesB }
                return a.pose.id < b.pose.id
            }
            .prefix(count)
            .map(\.pose)
    }
}
