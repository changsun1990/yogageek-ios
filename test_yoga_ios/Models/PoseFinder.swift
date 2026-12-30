//
//  PoseFinder.swift
//  test_yoga_ios
//

import Foundation

/// Finds poses for what someone is after rather than by a pose's name: "warm-up poses", "something easy", "core",
/// "upper body", "lunge". The words people use are matched to the pose library's own labels (its levels, categories
/// and the muscles each pose works) and to the poses YogaGeek's templates open and close with. Name search still
/// runs too; these are the poses shown besides it. The same as the website's poseFinder.ts
enum PoseFinder {

    /// A search's poses in two groups: by name, and for what it asks for
    struct Results {
        var byName: [Pose]
        var found: [Pose]
        /// What the search was taken to mean, to show above the poses found for it
        var meaning: [String]
        /// Every word was understood ("easy core"), so the poses found for it come first
        var foundFirst: Bool
    }

    /// A search's poses. When every word was understood, the search isn't for a pose's name, so names count only as
    /// typed ("core" isn't a misspelled "corpse"), and the poses for it come first
    static func search(_ query: String, in poses: [Pose]) -> Results {
        let understanding = understand(query)
        let understood = !understanding.concepts.isEmpty && understanding.rest.isEmpty
        var byName = PoseSearch.results(for: query, in: poses, allowingTypos: !understood)
        let found = find(understanding, in: poses)
        var forSearch = found?.poses ?? []
        let foundFirst = !forSearch.isEmpty && (understood || byName.isEmpty)
        if foundFirst {
            let shown = Set(forSearch.map(\.id))
            byName.removeAll { shown.contains($0.id) }
        } else {
            let shown = Set(byName.map(\.id))
            forSearch.removeAll { shown.contains($0.id) }
        }
        return Results(byName: byName, found: forSearch, meaning: found?.meaning ?? [], foundFirst: foundFirst)
    }

    /// Searches to show what can be typed besides a pose's name
    static let ideas = ["warm-up", "easy", "core", "legs", "upper body", "hip openers", "relaxing", "lunge"]

    // MARK: - What a search asks for

    /// One thing a search asks for
    private struct Concept {
        /// What the search was taken to mean, shown above the poses
        let label: String
        /// Ways people say it; the longest one found in a search is taken
        let phrases: [String]
        /// Only poses of this level
        var level: PoseDifficulty?
        /// Beginner poses in a steady position without strong effort; `warmUp` favors the ones templates open with
        var gentle = false
        var warmUp = false
        /// Restorative poses, and those templates close with
        var rest = false
        /// Poses in any of these categories, the first a pose lists counting most
        var categories: [String]?
        /// Poses working any of these among their first few muscles
        var muscles: [String]?
        /// Poses whose benefits mention any of these
        var benefits: [String]?
        /// Poses whose names have a word starting with any of these
        var names: [String]?
        /// Not poses whose first category is any of these
        var notFirst: [String]?
        /// Poses in any of these categories, or with a name word starting with any of these, fit as well as those working the muscles most
        var fully: (categories: [String], names: [String])?
    }

    // Muscle labels as the pose library has them
    private static let legs = [
        "Legs", "Thighs", "Quadriceps", "Hamstrings", "Calves", "Shins", "Glutes", "Gluteus Medius", "Hip Flexors",
        "Inner Thighs (Adductors)", "Outer Thighs", "Abductors", "IT Band", "Ankles", "Knees", "Feet", "Groin",
        "Piriformis", "Psoas", "Outer Hips",
    ]
    private static let upperBody = [
        "Shoulders", "Arms", "Chest", "Upper Back", "Triceps", "Biceps", "Forearms", "Wrists", "Wrist Flexors",
        "Latissimus Dorsi", "Rhomboids", "Rotator Cuff",
    ]
    private static let core = ["Core", "Abdominals", "Obliques", "Rectus Abdominis", "Transverse Abdominis", "Intercostals"]
    private static let back = [
        "Back", "Upper Back", "Lower Back", "Spine", "Spinal Erectors", "Latissimus Dorsi", "Rhomboids",
        "Quadratus Lumborum", "Spinal Rotators",
    ]

    private static let concepts: [Concept] = [
        // How hard
        Concept(label: "Warm-up", phrases: ["warm up", "warmup", "warming up", "warm", "wake up", "morning", "get moving", "loosen up"],
                gentle: true, warmUp: true),
        Concept(label: "Gentle", phrases: ["easy", "gentle", "simple", "basic", "light", "soft", "slow", "low impact", "not too hard",
                                           "not hard", "beginner friendly"], gentle: true),
        Concept(label: "Beginner", phrases: ["beginner", "beginners", "newbie", "novice", "first time", "new to yoga", "starter",
                                             "starting out"], level: .beginner),
        Concept(label: "Intermediate", phrases: ["intermediate", "medium", "moderate"], level: .intermediate),
        Concept(label: "Advanced", phrases: ["advanced", "hard", "harder", "difficult", "challenging", "challenge", "expert", "tough",
                                             "intense"], level: .advanced),
        Concept(label: "Relaxing", phrases: [
            "relax", "relaxing", "relaxation", "restorative", "restore", "calm", "calming", "rest", "resting", "restful",
            "cool down", "cooldown", "wind down", "unwind", "sleep", "bedtime", "before bed", "soothing", "recovery",
            "recover", "stress relief", "stress", "anxiety", "chill",
        ], rest: true),
        // What for
        // Most benefits mention strengthening something, so it's the poses that take effort
        Concept(label: "Strength", phrases: ["strength", "strengthen", "strengthening", "strong", "stronger", "power", "build strength",
                                             "toning", "tone"],
                categories: ["Standing", "Core", "Arm Balance", "Balance"], benefits: ["strength"],
                notFirst: ["Restorative", "Seated", "Forward Bend", "Prone"]),
        Concept(label: "Stretch", phrases: ["stretch", "stretching", "stretchy", "flexibility", "flexible", "loosen", "lengthen"],
                benefits: ["stretch", "lengthen", "flexib"]),
        Concept(label: "Posture", phrases: ["posture", "slouching", "desk"], muscles: ["Spine", "Upper Back", "Spinal Erectors"],
                benefits: ["posture"]),
        // Shape
        Concept(label: "Balance", phrases: ["balance", "balancing", "one leg", "one legged", "stability", "steady"], categories: ["Balance"]),
        Concept(label: "Arm balance", phrases: ["arm balance", "arm balancing", "hand balance", "hand balancing"], categories: ["Arm Balance"]),
        Concept(label: "Inversion", phrases: ["inversion", "invert", "inverted", "upside down"], categories: ["Inversion"]),
        Concept(label: "Twist", phrases: ["twist", "twisting", "twisted", "revolved", "rotation", "rotate", "detox"], categories: ["Twist"]),
        Concept(label: "Backbend", phrases: ["backbend", "back bend", "back bending", "heart opener", "heart opening"], categories: ["Backbend"]),
        Concept(label: "Forward fold", phrases: ["forward bend", "forward fold", "forward folding", "fold", "folding"],
                categories: ["Forward Bend"]),
        Concept(label: "Hip opener", phrases: ["hip opener", "hip opening", "open hip", "opening hip", "tight hip"],
                categories: ["Hip Opener"], muscles: ["Hips", "Hip Flexors", "Groin", "Piriformis", "Outer Hips"]),
        Concept(label: "Standing", phrases: ["standing", "on your feet", "stand"], categories: ["Standing"]),
        Concept(label: "Seated", phrases: ["seated", "sitting", "sit", "chair yoga"], categories: ["Seated"]),
        Concept(label: "On your belly", phrases: ["prone", "on your belly", "on my belly", "on the belly", "on your stomach",
                                                  "on my stomach", "face down"], categories: ["Prone"]),
        Concept(label: "On your back", phrases: ["supine", "on your back", "on my back", "on the back", "lying down", "lie down",
                                                 "laying down", "reclined", "reclining"],
                names: ["reclin", "supine", "supta", "lying", "corpse", "savasana", "bridge", "happy", "wind", "wall"]),
        Concept(label: "Bind", phrases: ["bind", "binding", "bound"], categories: ["Bind"]),
        // Body
        Concept(label: "Core", phrases: ["core", "abs", "ab", "abdominal", "abdominals", "stomach", "tummy", "belly", "midsection",
                                         "six pack"], categories: ["Core"], muscles: core),
        Concept(label: "Obliques", phrases: ["oblique", "side body", "waist", "love handle"], muscles: ["Obliques", "Intercostals"]),
        // Holding the body up on the arms works the whole upper body, though the library lists Core first
        Concept(label: "Upper body", phrases: ["upper body", "upper half"], muscles: upperBody,
                fully: (categories: ["Arm Balance"], names: ["plank", "chaturanga", "dolphin"])),
        Concept(label: "Legs", phrases: ["leg", "lower body", "lower half", "leg day"], muscles: legs),
        Concept(label: "Arms", phrases: ["arm", "bicep", "tricep", "forearm"], muscles: ["Arms", "Triceps", "Biceps", "Forearms"],
                fully: (categories: ["Arm Balance"], names: ["plank", "chaturanga", "dolphin"])),
        Concept(label: "Shoulders", phrases: ["shoulder", "rotator cuff", "delt", "delts"], muscles: ["Shoulders", "Rotator Cuff"]),
        Concept(label: "Wrists", phrases: ["wrist"], muscles: ["Wrists", "Wrist Flexors", "Forearms"]),
        Concept(label: "Chest", phrases: ["chest", "chest opener", "pec", "pecs"], categories: ["Chest"], muscles: ["Chest"]),
        Concept(label: "Back", phrases: ["back"], muscles: back),
        Concept(label: "Lower back", phrases: ["lower back", "low back", "lumbar"],
                muscles: ["Lower Back", "Spinal Erectors", "Quadratus Lumborum"]),
        Concept(label: "Upper back", phrases: ["upper back", "lat", "lats", "rhomboid"],
                muscles: ["Upper Back", "Rhomboids", "Latissimus Dorsi"]),
        Concept(label: "Spine", phrases: ["spine", "spinal"], muscles: ["Spine", "Spinal Erectors", "Spinal Rotators"]),
        Concept(label: "Neck", phrases: ["neck", "throat"], muscles: ["Neck", "Neck Stabilizers", "Throat"]),
        Concept(label: "Hips", phrases: ["hip"], categories: ["Hip Opener"],
                muscles: ["Hips", "Hip Flexors", "Outer Hips", "Piriformis", "Psoas", "Groin"]),
        Concept(label: "Hip flexors", phrases: ["hip flexor", "psoas"], muscles: ["Hip Flexors", "Psoas"]),
        Concept(label: "Glutes", phrases: ["glute", "gluteus", "butt", "buttock", "booty", "bum"],
                muscles: ["Glutes", "Gluteus Medius", "Piriformis"]),
        Concept(label: "Hamstrings", phrases: ["hamstring", "back of leg", "back of thigh"], muscles: ["Hamstrings"]),
        Concept(label: "Quads", phrases: ["quad", "quadricep", "quadriceps", "front of thigh"], muscles: ["Quadriceps", "Thighs"]),
        Concept(label: "Thighs", phrases: ["thigh"],
                muscles: ["Thighs", "Quadriceps", "Hamstrings", "Inner Thighs (Adductors)", "Outer Thighs"]),
        Concept(label: "Inner thighs", phrases: ["inner thigh", "adductor", "groin"], muscles: ["Inner Thighs (Adductors)", "Groin"]),
        Concept(label: "Calves and shins", phrases: ["calf", "calves", "shin", "lower leg"], muscles: ["Calves", "Shins", "Ankles"]),
        Concept(label: "Feet and ankles", phrases: ["foot", "feet", "ankle", "toe"], muscles: ["Feet", "Ankles", "Shins"]),
        Concept(label: "Knees", phrases: ["knee"], muscles: ["Knees", "Quadriceps"]),
        Concept(label: "Full body", phrases: ["full body", "whole body", "total body", "everything"],
                muscles: ["Full Body"] + core + legs + upperBody),
    ]

    /// Words that say nothing about which poses, made singular as searches are
    private static let filler = Set([
        "pose", "asana", "yoga", "for", "the", "a", "an", "and", "or", "to", "of", "in",
        "on", "with", "my", "me", "i", "im", "some", "any", "good", "best", "great", "nice", "show", "find", "give", "want",
        "need", "looking", "help", "helps", "that", "which", "exercise", "exercises", "movement", "movements", "move", "moves",
        "workout", "workouts", "routine", "routines", "sequence", "things", "stuff", "do", "can", "could", "please", "like",
        "really", "very", "work", "works", "working", "target", "targeting", "targets", "area", "areas", "part", "muscle",
        "muscles", "body", "train", "training", "focus", "focused", "focusing", "is", "are", "be", "it", "your", "you", "into",
        "at", "from", "up", "down", "out", "get", "make", "more", "less", "something", "anything", "kind", "type", "types",
        "position", "positions", "practice", "practise", "class", "flow", "flows",
    ].map(singular))

    /// Categories where a pose takes real effort or holds on one point, when they come first
    private static let strenuousFirst = ["Arm Balance", "Inversion", "Balance"]
    /// Categories that come with resting or steady positions, when they come first
    private static let steadyFirst = ["Restorative", "Seated", "Standing", "Forward Bend", "Prone", "Hip Opener"]

    /// Lowercase words without accents or punctuation, each one singular: "Runner's Lunges" → ["runners", "lunge"]
    nonisolated static func words(in text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { singular(String($0)) }
    }

    nonisolated private static func singular(_ word: String) -> String {
        guard word.count > 3, !word.hasSuffix("ss"), !word.hasSuffix("us"), !word.hasSuffix("is") else { return word }
        if word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ches") || word.hasSuffix("shes") || word.hasSuffix("xes") { return String(word.dropLast(2)) }
        return word.hasSuffix("s") ? String(word.dropLast()) : word
    }

    /// The root of a word, so "digestion" finds "digestive" and "lunging" finds "lunge"
    private static func root(_ word: String) -> String {
        let stripped = word.replacing(#/(ations?|ions?|ive|ing|ed|ly|ness|ity)$/#, with: "")
        return stripped.count >= 4 ? stripped : word
    }

    /// Each concept under each of its phrases, as words, longest first
    private static let phrases: [(words: [String], concept: Int)] = concepts.enumerated()
        .flatMap { index, concept in concept.phrases.map { (words: words(in: $0), concept: index) } }
        .sorted { $0.words.count > $1.words.count }

    /// What a search asks for: the concepts in it, the words left that aren't filler, and every word that isn't
    private struct Understanding {
        var concepts: [Concept] = []
        var rest: [String] = []
        var typed: [String] = []
    }

    private static func understand(_ query: String) -> Understanding {
        let queryWords = words(in: query)
        var understanding = Understanding()
        var found: [Int] = []
        var i = 0
        while i < queryWords.count {
            if let phrase = phrases.first(where: { phrase in
                i + phrase.words.count <= queryWords.count && Array(queryWords[i..<i + phrase.words.count]) == phrase.words
            }) {
                if !found.contains(phrase.concept) { found.append(phrase.concept) }
                i += phrase.words.count
                continue
            }
            let word = queryWords[i]
            if !filler.contains(word), word.count > 2, !word.allSatisfy(\.isNumber) { understanding.rest.append(word) }
            i += 1
        }
        understanding.concepts = found.map { concepts[$0] }
        understanding.typed = queryWords.filter { !filler.contains($0) && $0.count > 2 }
        return understanding
    }

    // MARK: - Which poses

    /// A pose's words to look in, worked out once
    private struct Text {
        let names: [String]
        let variations: [String]
        let benefit: [String]
        let labels: [String]
        let muscles: [String]
    }

    private static var textCache: [String: Text] = [:]

    private static func text(of pose: Pose) -> Text {
        if let text = textCache[pose.id] { return text }
        let muscles = pose.muscleGroups
        let text = Text(
            names: words(in: pose.nameEnglish + " " + pose.nameSanskrit),
            variations: words(in: pose.variations.joined(separator: " ")),
            benefit: words(in: pose.benefit),
            labels: words(in: (pose.categories + muscles).joined(separator: " ")),
            muscles: muscles
        )
        textCache[pose.id] = text
        return text
    }

    private static func mentions(_ text: [String], _ word: String) -> Bool {
        let start = root(word)
        return text.contains { $0.hasPrefix(start) }
    }

    /// How a pose is steady: a beginner pose, not one that takes real effort unless templates start or end with it
    private static func isGentle(_ pose: Pose) -> Bool {
        guard pose.difficulty == .beginner else { return false }
        let strenuous = strenuousFirst.contains(pose.categories.first ?? "") || pose.categories.contains("Bind")
        return !strenuous || (warmUpCounts[pose.id] ?? 0) + (restCounts[pose.id] ?? 0) > 0
    }

    /// How well a pose fits a concept; nil when it doesn't
    private static func fit(_ concept: Concept, _ pose: Pose) -> Double? {
        let first = pose.categories.first ?? ""
        if let level = concept.level { return pose.difficulty == level ? 0 : nil }

        if concept.gentle {
            guard isGentle(pose) else { return nil }
            let warmUps = Double(min(warmUpCounts[pose.id] ?? 0, 8))
            if concept.warmUp {
                // Warming up is moving; lying still comes at the end
                if first == "Restorative" && warmUps == 0 { return nil }
                return 1 + warmUps * 0.3
            }
            return 1 + (steadyFirst.contains(first) ? 0.3 : 0) + Double(min((warmUpCounts[pose.id] ?? 0) + (restCounts[pose.id] ?? 0), 6)) * 0.15
        }

        if concept.rest {
            let rests = Double(min(restCounts[pose.id] ?? 0, 8))
            let restorative = pose.categories.firstIndex(of: "Restorative")
            if pose.difficulty == .advanced || (restorative == nil && rests == 0) { return nil }
            return 1 + (restorative == 0 ? 1 : restorative != nil ? 0.5 : 0) + rests * 0.25
        }

        if concept.notFirst?.contains(first) == true { return nil }
        var score = 0.0
        var found = false
        if let categories = concept.categories,
           let index = categories.compactMap({ pose.categories.firstIndex(of: $0) }).min() {
            found = true
            score += index == 0 ? 1 : 0.6
        }
        if let muscles = concept.muscles {
            // A pose's first muscles are the ones it works most
            for (index, muscle) in text(of: pose).muscles.prefix(3).enumerated() where muscles.contains(muscle) {
                found = true
                score += 1 / Double(1 + index)
            }
        }
        if let fully = concept.fully,
           fully.categories.contains(where: pose.categories.contains) || fully.names.contains(where: { mentions(text(of: pose).names, $0) }) {
            found = true
            score = max(score, 1 + 1.0 / 2 + 1.0 / 3)
        }
        if let names = concept.names, names.contains(where: { mentions(text(of: pose).names, $0) }) {
            found = true
            score += 1
        }
        if let benefits = concept.benefits, benefits.contains(where: { mentions(text(of: pose).benefit, $0) }) {
            found = true
            score += 0.5
        }
        return found ? score : nil
    }

    /// Poses for what a search asks for, best first; nil when it asks for nothing beyond names, or finds nothing.
    /// Every concept must fit a pose, falling back to any of them when no pose fits all; the levels always do. Words
    /// left over count for poses that mention them, and on their own find poses whose variations, benefits or labels
    /// mention them all
    private static func find(_ understanding: Understanding, in poses: [Pose]) -> (meaning: [String], poses: [Pose])? {
        let (concepts, rest, typed) = (understanding.concepts, understanding.rest, understanding.typed)
        guard !concepts.isEmpty || !rest.isEmpty else { return nil }

        func extra(_ pose: Pose) -> Double {
            let text = text(of: pose)
            return rest.reduce(0) { sum, word in
                sum + (mentions(text.names, word) ? 0.8
                    : mentions(text.variations, word) ? 0.6
                    : mentions(text.benefit, word) || mentions(text.labels, word) ? 0.4 : 0)
            }
        }

        var scored: [(pose: Pose, score: Double)]
        if concepts.isEmpty {
            scored = poses.compactMap { pose in
                let text = text(of: pose)
                let all = rest.allSatisfy {
                    mentions(text.names, $0) || mentions(text.variations, $0) || mentions(text.benefit, $0) || mentions(text.labels, $0)
                }
                return all ? (pose, extra(pose)) : nil
            }
        } else {
            let required = concepts.filter { $0.level != nil || $0.gentle || $0.rest }
            let others = concepts.filter { $0.level == nil && !$0.gentle && !$0.rest }
            func score(_ pose: Pose, needingAll: Bool) -> Double? {
                var total = 0.0
                for concept in required {
                    guard let fit = fit(concept, pose) else { return nil }
                    total += fit
                }
                var matched = 0
                for concept in others {
                    guard let fit = fit(concept, pose) else {
                        if needingAll { return nil }
                        continue
                    }
                    matched += 1
                    total += fit
                }
                if !others.isEmpty && matched == 0 { return nil }
                // The poses templates use most are the ones people expect: up to half as good again
                total *= 1 + Double(min(useCounts[pose.id] ?? 0, 5)) * 0.1
                // Fitting more of what was asked comes first, then having its words in the name ("easy pose")
                let named = typed.filter { text(of: pose).names.contains($0) }.count
                return total + Double(matched) * 10 + Double(named) * 0.5 + extra(pose)
            }
            func rank(needingAll: Bool) -> [(pose: Pose, score: Double)] {
                poses.compactMap { pose in
                    score(pose, needingAll: needingAll).map { (pose, $0) }
                }
            }
            scored = rank(needingAll: true)
            if scored.isEmpty && others.count > 1 { scored = rank(needingAll: false) }
        }

        guard !scored.isEmpty else { return nil }
        let levels = PoseDifficulty.allCases
        return (
            meaning: concepts.map(\.label) + rest.map { "“\($0)”" },
            // Among equally good fits, easier poses first; then by id, whatever order the poses came in, as on the website
            poses: scored.sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                let levelA = levels.firstIndex(of: a.pose.difficulty) ?? 0, levelB = levels.firstIndex(of: b.pose.difficulty) ?? 0
                if levelA != levelB { return levelA < levelB }
                return a.pose.id < b.pose.id
            }.map(\.pose)
        )
    }

    // MARK: - From YogaGeek's templates

    /// How many of YogaGeek's templates use each pose, anywhere in them
    private static let useCounts: [String: Int] = [
        "cat-cow-flow": 28, "downward-facing-dog": 23, "child-pose": 21, "supine-spinal-twist": 19, "corpse-pose": 18,
        "low-lunge": 16, "chair-pose": 14, "mountain-pose": 14, "standing-forward-fold": 13, "tree-pose": 10,
        "arms-overhead": 8, "half-split-pose": 8, "plank-pose": 8, "warrior-iii": 8, "bird-dog-pose": 7, "boat-pose": 7,
        "bridge-pose": 7, "butterfly-pose": 7, "easy-pose": 7, "easy-pose-with-side-bend": 7, "happy-baby-pose": 7,
        "seated-forward-fold": 7, "wind-relieving-pose": 7, "garland-pose": 6, "half-cobra-on-forearms": 6,
        "legs-up-the-wall": 6, "reclining-big-toe-pose": 6, "standing-hand-to-knee-pose": 6, "tabletop-pose": 6,
        "triangle-pose": 6, "warrior-ii": 6, "dangling-pose": 5, "dolphin-plank-pose": 5, "figure-four-stretch-supine": 5,
        "goddess-pose": 5, "melting-heart-pose": 5, "thread-needle-flow": 5, "thread-the-needle-pose": 5, "eagle-pose": 4,
        "easy-pose-with-a-twist": 4, "half-pigeon-pose": 4, "high-lunge": 4, "runners-lunge": 4, "side-plank-pose": 4,
        "standing-spinal-twist-pose": 4, "warrior-i": 4, "bird-dog-knee-to-elbow-flow": 3, "cobra-pose": 3,
        "dancers-pose": 3, "half-forward-fold-with-hands-on-shins": 3, "half-locust-pose": 3,
        "half-moon-pose-(ardha-chandrasana)": 3, "knee-to-nose-plank": 3, "locust-pose": 3, "reverse-warrior": 3,
        "revolved-chair-pose": 3, "seated-cat-cow": 3, "sleeping-swan-pose": 3, "standing-side-stretch": 3,
        "baby-cobra-pose": 2, "bow-pose": 2, "dynamic-side-lunges": 2, "eagle-arms-only": 2, "extended-side-angle": 2,
        "four-limbed-staff-pose": 2, "half-pyramid-pose": 2, "hands-at-heart-center": 2, "head-to-knee-forward-bend": 2,
        "lizard-pose": 2, "lizard-pose-with-quad-stretch-(grabbing-back-foot)": 2, "low-lunge-half-split-flow": 2,
        "low-lunge-with-backbend": 2, "reclined-bound-angle-pose": 2, "reclining-twist-pose": 2,
        "standing-baby-backbend-cactus": 2, "standing-bow-prep": 2, "supported-fish-pose-(with-block)": 2,
        "three-legged-dog": 2, "wide-legged-forward-fold": 2, "ankle-stretch-pose": 1, "baby-cobra-hands-lifted": 1,
        "baby-crow-pose": 1, "bent-knee-downward-dog": 1, "bent-knee-forward-fold": 1, "bent-knee-upward-plank-variation": 1,
        "bound-headstand": 1, "broken-wing-pose": 1, "camel-pose": 1, "caterpillar-pose": 1,
        "child's-pose-with-bolster-support": 1, "cow-face-pose": 1, "crow-pose": 1, "dolphin-pose": 1, "eagle-legs-only": 1,
        "fire-log-pose": 1, "five-pointed-star-pose": 1, "forearm-side-plank": 1, "frog-pose": 1,
        "full-wheel-pose-(chakrasana)": 1, "half-boat-bent-knee": 1, "half-boat-pose": 1, "half-headstand": 1,
        "half-headstand-tuck": 1, "half-plank-on-knees": 1, "half-side-plank-on-knee": 1, "half-upward-bow-pose": 1,
        "heels-lifted": 1, "lizard-pose-with-back-knee-down": 1, "one-leg-mountain": 1, "one-legged-plank": 1,
        "one-legged-seated-forward-fold": 1, "palm-tree-pose": 1, "reclined-bound-angle-crunches": 1,
        "reclining-big-toe-pose-ii-leg-to-the-side": 1, "revolved-boat-pose-with-bent-knees": 1, "seated-mountain-pose": 1,
        "sphinx-with-bolster": 1, "standing-split-pose": 1, "supported-bound-angle-pose": 1, "supported-bridge-pose": 1,
        "supported-caterpillar-(with-bolster-under-torso)": 1, "supported-legs-up-the-wall-pose": 1,
        "supported-side-lunge-(hands-on-blocks)": 1, "swaying-palm-tree-pose": 1, "toe-squat-pose": 1,
        "tree-pose-with-hands-in-prayer-at-chest": 1, "twisted-lizard-pose": 1, "upward-facing-dog": 1,
        "upward-plank-pose": 1, "wide-angle-seated-forward-bend": 1,
        "wide-legged-forward-fold-c-(prasarita-padottanasana-c)": 1
    ]

    /// How many of YogaGeek's templates open with each pose, in their first or warm-up section
    private static let warmUpCounts: [String: Int] = [
        "cat-cow-flow": 26, "downward-facing-dog": 19, "child-pose": 9, "mountain-pose": 7,
        "easy-pose-with-side-bend": 7, "easy-pose": 7, "low-lunge": 7, "tabletop-pose": 6, "bird-dog-pose": 6,
        "plank-pose": 5, "easy-pose-with-a-twist": 4, "standing-forward-fold": 4, "chair-pose": 4,
        "thread-the-needle-pose": 4, "wind-relieving-pose": 3, "supine-spinal-twist": 3, "arms-overhead": 3,
        "thread-needle-flow": 3, "seated-cat-cow": 3, "bird-dog-knee-to-elbow-flow": 3,
        "standing-hand-to-knee-pose": 3, "standing-spinal-twist-pose": 2, "triangle-pose": 2,
        "seated-forward-fold": 2, "knee-to-nose-plank": 2, "three-legged-dog": 2, "cobra-pose": 2,
        "half-cobra-on-forearms": 2, "dangling-pose": 2, "half-pyramid-pose": 2, "eagle-arms-only": 2,
        "standing-side-stretch": 1, "bent-knee-downward-dog": 1, "warrior-i": 1, "warrior-ii": 1, "corpse-pose": 1,
        "dynamic-side-lunges": 1, "swaying-palm-tree-pose": 1, "low-lunge-half-split-flow": 1, "goddess-pose": 1,
        "toe-squat-pose": 1, "ankle-stretch-pose": 1, "half-forward-fold-with-hands-on-shins": 1,
        "four-limbed-staff-pose": 1, "upward-facing-dog": 1, "lizard-pose-with-quad-stretch-(grabbing-back-foot)": 1,
        "melting-heart-pose": 1, "dolphin-pose": 1, "dolphin-plank-pose": 1, "reclined-bound-angle-crunches": 1,
        "half-plank-on-knees": 1, "half-boat-bent-knee": 1, "half-side-plank-on-knee": 1, "garland-pose": 1,
        "lizard-pose-with-back-knee-down": 1, "wide-angle-seated-forward-bend": 1, "butterfly-pose": 1,
        "head-to-knee-forward-bend": 1, "runners-lunge": 1, "seated-mountain-pose": 1,
        "wide-legged-forward-fold-c-(prasarita-padottanasana-c)": 1, "standing-baby-backbend-cactus": 1,
        "standing-bow-prep": 1, "eagle-legs-only": 1, "tree-pose-with-hands-in-prayer-at-chest": 1,
        "one-leg-mountain": 1, "heels-lifted": 1, "high-lunge": 1, "happy-baby-pose": 1, "caterpillar-pose": 1,
        "supported-caterpillar-(with-bolster-under-torso)": 1, "sphinx-with-bolster": 1,
        "child's-pose-with-bolster-support": 1, "half-split-pose": 1, "supported-side-lunge-(hands-on-blocks)": 1,
        "wide-legged-forward-fold": 1,
    ]

    /// How many of YogaGeek's templates rest in each pose: in a closing section, or anywhere in a wind-down one
    private static let restCounts: [String: Int] = [
        "child-pose": 15, "supine-spinal-twist": 14, "corpse-pose": 14, "legs-up-the-wall": 6,
        "wind-relieving-pose": 5, "happy-baby-pose": 5, "standing-forward-fold": 4, "butterfly-pose": 4,
        "figure-four-stretch-supine": 4, "reclining-big-toe-pose": 4, "thread-the-needle-pose": 4,
        "seated-forward-fold": 4, "mountain-pose": 3, "bridge-pose": 3, "melting-heart-pose": 3,
        "easy-pose-with-side-bend": 3, "half-split-pose": 3, "low-lunge": 3, "downward-facing-dog": 3,
        "wide-legged-forward-fold": 2, "reclined-bound-angle-pose": 2, "supported-fish-pose-(with-block)": 2,
        "reclining-twist-pose": 2, "easy-pose": 2, "cat-cow-flow": 2, "sleeping-swan-pose": 2, "tree-pose": 1,
        "chair-pose": 1, "boat-pose": 1, "cobra-pose": 1, "reclining-big-toe-pose-ii-leg-to-the-side": 1,
        "hands-at-heart-center": 1, "easy-pose-with-a-twist": 1, "caterpillar-pose": 1,
        "supported-caterpillar-(with-bolster-under-torso)": 1, "sphinx-with-bolster": 1,
        "child's-pose-with-bolster-support": 1, "supported-bridge-pose": 1, "supported-bound-angle-pose": 1,
        "supported-legs-up-the-wall-pose": 1, "eagle-arms-only": 1, "broken-wing-pose": 1, "dangling-pose": 1,
        "half-pyramid-pose": 1, "runners-lunge": 1, "lizard-pose-with-quad-stretch-(grabbing-back-foot)": 1,
        "supported-side-lunge-(hands-on-blocks)": 1, "triangle-pose": 1, "half-pigeon-pose": 1,
        "head-to-knee-forward-bend": 1, "half-cobra-on-forearms": 1,
    ]
}
