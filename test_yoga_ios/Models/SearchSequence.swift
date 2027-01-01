//
//  SearchSequence.swift
//  test_yoga_ios
//

import Foundation

/// A sequence for what someone searched for ("easy core"), made of YogaGeek's templates, which are reviewed: whole
/// sections only, never a pose swapped. It starts from the template with the section that fits the search best, as
/// that template has it, and for a longer practice adds other templates' middle sections that fit between its first
/// and last, only where a template already moves between the poses either side of each join. The same as the
/// website's searchSequence.ts. A pose's page makes one the same way, from the templates that have the pose
enum SearchSequence {
    /// About how long the sequence can be, in minutes
    static let minuteOptions = [10, 15, 20, 30, 45, 60]

    /// The id a sequence for a search, or made with a pose, has in place of a template's
    static let id = "for-search"

    /// How far from the length asked for a sequence can come out, in seconds
    private static let slack = 90

    /// Unless a length is asked for, as long as the template fitting best, within these, in seconds
    private static let shortest = 5 * 60
    private static let longest = 20 * 60

    /// The templates' goals that suit what a search was taken to mean
    private static let goals: [String: [String]] = [
        "Core": ["Core Strength"], "Obliques": ["Core Strength"], "Balance": ["Balance & Focus"],
        "Relaxing": ["Wind Down"], "Warm-up": ["Warm-Up", "Morning Stretch"],
        "Shoulders": ["Shoulders & Chest"], "Chest": ["Shoulders & Chest"], "Upper body": ["Shoulders & Chest"],
        "Hip opener": ["Hips & Hamstrings"], "Hips": ["Hips & Hamstrings"], "Hip flexors": ["Hips & Hamstrings"],
        "Hamstrings": ["Hips & Hamstrings"], "Back": ["Back & Posture"], "Lower back": ["Back & Posture"],
        "Upper back": ["Back & Posture"], "Spine": ["Back & Posture"], "Posture": ["Back & Posture"],
        "Full body": ["Full Body Flow"],
    ]

    private struct Part {
        let template: SequenceTemplate
        /// Where the template comes in the library
        let templateIndex: Int
        /// Where the section comes in the template
        let index: Int
        /// How well the section fits the search: its poses' weight over the square root of how many it has, so one with
        /// more of the poses found fits better, and one with more poses besides them less
        let fit: Double
        /// Its fit, more in a template for what the search asks for, less in one harder than it asks for
        let score: Double
        /// Whether it's there for the search, rather than to lead into it or out of it
        var focus = false

        var section: SequenceTemplate.Section { template.sections[index] }

        func isSame(_ other: Part) -> Bool { templateIndex == other.templateIndex && index == other.index }
    }

    /// Another template's middle sections, one or more in a row as it has them
    private struct Block {
        let run: [Part]
        let poses: [PoseEntry]
        let seconds: Int
        let score: Double
    }

    /// The sections making a sequence, from the template with the section fitting best
    private typealias Made = (best: Part, parts: [Part], seconds: Int)

    /// The sequence for a search typed in Explore, of about `minutes` or as long as the template fitting it best (5 to 20
    /// minutes), or nil when no template has its poses
    static func make(for query: String, poses: [Pose], templates: [SequenceTemplate], minutes: Int? = nil) -> SequenceTemplate? {
        let results = PoseFinder.search(query, in: poses)
        let found = results.foundFirst ? results.found + results.byName : results.byName + results.found
        return make(for: query, meaning: results.meaning, found: found, templates: templates, minutes: minutes)
    }

    /// The sequence made with a pose, from the templates that have it, of about `minutes` or as long as the one fitting
    /// best (5 to 20 minutes), or nil when no template has the pose
    static func make(with pose: Pose, templates: [SequenceTemplate], minutes: Int? = nil) -> SequenceTemplate? {
        guard let made = compose(meaning: [], found: [pose], templates: templates, minutes: minutes) else { return nil }
        return sequence(of: made, named: flowNamed(pose.nameEnglish), made: "Made with \(pose.nameEnglish)")
    }

    /// The lengths a sequence for a search or a pose can come out at, shortest first, each with the length to ask for
    static func lengths(_ make: (Int?) -> SequenceTemplate?) -> [(asked: Int?, minutes: Int)] {
        var lengths: [(asked: Int?, minutes: Int)] = []
        for asked in [nil] + minuteOptions.map(Optional.some) {
            if let sequence = make(asked),
               !lengths.contains(where: { $0.minutes == sequence.minutes }) {
                lengths.append((asked, sequence.minutes))
            }
        }
        return lengths.sorted { $0.minutes < $1.minutes }
    }

    /// A sequence of about `minutes`, or as long as the template fitting best (5 to 20 minutes), for a search's poses
    /// (best first) and what it was taken to mean, or nil when no template section has any of the poses
    static func make(for query: String, meaning: [String], found: [Pose], templates: [SequenceTemplate], minutes: Int?) -> SequenceTemplate? {
        guard let made = compose(meaning: meaning, found: found, templates: templates, minutes: minutes) else { return nil }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return sequence(of: made, named: searchName(trimmed, meaning: meaning, found: found, parts: made.parts), made: "Made for “\(trimmed)”")
    }

    /// The template sections making the sequence for poses found (best first) and what they were found for
    private static func compose(meaning: [String], found: [Pose], templates: [SequenceTemplate], minutes: Int?) -> Made? {
        // The first pose found counts 1, the 11th a half, the 31st a quarter
        var weight: [String: Double] = [:]
        for (rank, pose) in found.enumerated() where weight[pose.id] == nil {
            weight[pose.id] = 1 / (1 + Double(rank) / 10)
        }
        let library = templates.sorted { ($0.order, $0.id) < ($1.order, $1.id) }
        let moves = transitions(library)
        let ease = levelFit(meaning)
        let wanted = meaning.flatMap { goals[$0] ?? [] }
        func suits(_ template: SequenceTemplate) -> Double {
            ease(template.level) * (wanted.contains(template.goal) ? 1.5 : 1)
        }
        func fit(_ entries: [PoseEntry]) -> Double {
            entries.isEmpty ? 0 : entries.reduce(0) { $0 + (weight[$1.poseId] ?? 0) } / Double(entries.count).squareRoot()
        }
        let all = library.enumerated().flatMap { templateIndex, template in
            template.sections.indices.map { index -> Part in
                let fit = fit(template.sections[index].poses)
                return Part(template: template, templateIndex: templateIndex, index: index, fit: fit, score: fit * suits(template))
            }
        }
        // Fitting best first; then the template that comes first, and the earlier section
        func compare(_ a: Part, _ b: Part) -> ComparisonResult {
            if a.score != b.score { return a.score > b.score ? .orderedAscending : .orderedDescending }
            if a.templateIndex != b.templateIndex { return a.templateIndex < b.templateIndex ? .orderedAscending : .orderedDescending }
            if a.index != b.index { return a.index < b.index ? .orderedAscending : .orderedDescending }
            return .orderedSame
        }
        let fitting = all.filter { $0.score > 0 }.sorted { compare($0, $1) == .orderedAscending }
        guard let top = fitting.first else { return nil }
        func length(_ template: SequenceTemplate) -> Int { template.sections.reduce(0) { $0 + $1.seconds } }
        let target = minutes.map { $0 * 60 } ?? min(max(length(top.template), shortest), longest)
        // Another template's middle sections, one or more in a row as it has them, to add for a longer practice
        let blocks = library.enumerated().flatMap { templateIndex, template -> [Block] in
            let middle = all.filter { $0.templateIndex == templateIndex && $0.index > 0 && $0.index < template.sections.count - 1 }
            return middle.indices.flatMap { start in
                (start..<middle.count).map { end -> Block in
                    let run = Array(middle[start...end])
                    let entries = run.flatMap(\.section.poses)
                    return Block(run: run, poses: entries, seconds: run.reduce(0) { $0 + $1.section.seconds }, score: fit(entries) * suits(template))
                }
            }
        }.sorted { a, b in
            if a.score != b.score { return a.score > b.score }
            let first = compare(a.run[0], b.run[0])
            if first != .orderedSame { return first == .orderedAscending }
            return a.run.count < b.run.count
        }

        /// A template as it is, around its section that fits best, made about as long as asked
        func build(_ best: Part) -> Made {
            // The sections fitting about as well as the best one are for the search too
            var parts = all.filter { $0.templateIndex == best.templateIndex }.map { part -> Part in
                var part = part
                part.focus = part.fit >= best.fit / 2
                return part
            }
            func seconds() -> Int { parts.reduce(0) { $0 + $1.section.seconds } }
            // Longer: blocks for the search between the first section and the last, joined where a template makes the same move
            while seconds() < target - slack {
                let poses = Set(parts.flatMap { $0.section.poseIds })
                let gaps = parts.count > 1 ? Array(1..<parts.count) : [1]
                var next: (block: Block, gap: Int)?
                search: for block in blocks where
                    // Fitting the search at least half as well as the section that fits best
                    block.score >= top.score / 2
                    && block.poses.count >= 3
                    && seconds() + block.seconds <= target + slack
                    && !block.run.contains(where: { part in parts.contains { $0.isSame(part) } })
                    // A pose again at most
                    && block.poses.filter({ poses.contains($0.poseId) }).count <= 1 {
                    for gap in gaps where flows(parts[gap - 1].section, block.run[0].section, moves)
                        && flows(block.run[block.run.count - 1].section, gap < parts.count ? parts[gap].section : nil, moves) {
                        next = (block, gap)
                        break search
                    }
                }
                guard let next else { break }
                parts.insert(contentsOf: next.block.run.map { part -> Part in
                    var part = part
                    part.focus = true
                    return part
                }, at: next.gap)
            }
            // Shorter: without sections that aren't for the search, where the ones either side flow into each other; the
            // first and last stay, to start and finish as the template does
            while seconds() > target + slack {
                let dropping = parts.indices.filter { index in
                    index > 0 && index < parts.count - 1 && !parts[index].focus
                        && flows(parts[index - 1].section, parts[index + 1].section, moves)
                }.min { (parts[$0].fit, $0) < (parts[$1].fit, $1) }
                guard let dropping else { break }
                parts.remove(at: dropping)
            }
            return (best, parts, seconds())
        }

        // How well a whole template fits: the average weight of its poses
        let whole = library.map { template in
            let entries = template.sections.flatMap(\.poses)
            return (entries.isEmpty ? 0 : entries.reduce(0) { $0 + (weight[$1.poseId] ?? 0) } / Double(entries.count)) * suits(template)
        }
        let wholeBest = whole.max() ?? 0
        // Templates whose best section fits nearly as well as the best of all, or, like a long flow with a part for the
        // search, whose best section fits fairly well and which fit the search as a whole too
        var seen = Set<Int>()
        let leads = fitting.filter { part in
            guard seen.insert(part.templateIndex).inserted else { return false }
            return part.score >= top.score * 0.6
                || (part.score >= top.score * 0.3 && whole[part.templateIndex] >= wholeBest * 0.2)
        }
        // Of those, the one fitting best for how close it comes to the length: one a quarter of the length or less counts a
        // quarter, so for a long practice a long flow that fits less wins over a short template that fits more
        func value(_ option: Made) -> Double {
            option.best.score * (1 - min(Double(abs(option.seconds - target)) / Double(target), 0.75))
        }
        let options = leads.map(build)
        // Unless a length was asked for, one 5 to 20 minutes long when a template makes one
        let within = minutes != nil ? options : options.filter { $0.seconds >= shortest - slack && $0.seconds <= longest + slack }
        let choices = within.isEmpty ? options : within
        var chosen = choices[0]
        for option in choices.dropFirst() where value(option) > value(chosen) {
            chosen = option
        }
        return chosen
    }

    /// The sequence of the sections made, as a template's page shows it
    private static func sequence(of made: Made, named name: String, made description: String) -> SequenceTemplate {
        let (best, parts, seconds) = made
        var used: [SequenceTemplate] = []
        for part in parts where !used.contains(where: { $0.id == part.template.id }) {
            used.append(part.template)
        }
        let levels = ["Beginner", "All levels", "Intermediate", "Advanced"]
        let level = used.allSatisfy { $0.level == best.template.level }
            ? best.template.level
            : used.map(\.level).max { (levels.firstIndex(of: $0) ?? -1) < (levels.firstIndex(of: $1) ?? -1) } ?? best.template.level
        return SequenceTemplate(
            id: id,
            name: name,
            description: "\(description) from YogaGeek's templates, a whole section at a time: \(sources(parts)).",
            goal: best.template.goal,
            // To the nearest 5, as templates have it: "about 15 minutes" for 17
            minutes: max(5, Int((Double(seconds) / 300).rounded()) * 5),
            level: level,
            sections: parts.map(\.section)
        )
    }

    /// What a sequence for a search is called: what the search was taken to mean, with a word typed partway finished as
    /// the poses found have it ("warr" → "Warrior Flow"); for a search matching only names, the first pose found it has
    private static func searchName(_ query: String, meaning: [String], found: [Pose], parts: [Part]) -> String {
        if meaning.isEmpty {
            let has = Set(parts.flatMap(\.section.poseIds))
            if let first = found.first(where: { has.contains($0.id) }) { return flowNamed(first.nameEnglish) }
            return "\(titleCased(query)) Flow"
        }
        let labels = meaning.map { label -> String in
            let word = label.replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "”", with: "")
            return (label.hasPrefix("“") ? spelled(word, found: found) : nil) ?? titleCased(word)
        }
        // Once each: "Runner's Lunge", not "Runner's Lunge Lunge"
        var named: [String] = []
        for word in labels.joined(separator: " ").split(separator: " ").map(String.init) where word.lowercased() != named.last?.lowercased() {
            named.append(word)
        }
        return "\(named.joined(separator: " ")) Flow"
    }

    /// A search's word as the poses found have it, from a name with a word it starts, or else from what they are, work or
    /// are good for: "warr" → "Warrior", "chil" → "Child's Pose", "hamstr" → "Hamstrings"
    private static func spelled(_ word: String, found: [Pose]) -> String? {
        let texts: [(Pose) -> String] = [
            { $0.nameEnglish },
            { ($0.categories + $0.muscleGroups).joined(separator: " ") },
            { $0.variations.joined(separator: " ") },
            { $0.benefit },
        ]
        for (kind, text) in texts.enumerated() {
            for pose in found {
                let parts = text(pose).split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" }.map(String.init)
                guard let index = parts.firstIndex(where: { PoseFinder.words(in: $0).joined().hasPrefix(word) }) else { continue }
                let spelling = parts[index].prefix(1).uppercased() + parts[index].dropFirst()
                // "Child's" with what it's of
                let possessive = spelling.hasSuffix("'s") || spelling.hasSuffix("’s")
                return kind == 0 && possessive && index + 1 < parts.count ? "\(spelling) \(parts[index + 1])" : spelling
            }
        }
        return nil
    }

    /// A pose's name, without its notes, as a flow: "Warrior II Flow", and "Cat-Cow Flow" as it is
    private static func flowNamed(_ name: String) -> String {
        let plain = name.replacing(#/\s*\([^)]*\)/#, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.range(of: #"\bflow$"#, options: [.regularExpression, .caseInsensitive]) != nil ? plain : "\(plain) Flow"
    }

    /// How a template's level suits the search: as well, unless it's harder than an easy search or one with no level
    private static func levelFit(_ meaning: [String]) -> (String) -> Double {
        if meaning.contains(where: { $0 == "Intermediate" || $0 == "Advanced" }) { return { _ in 1 } }
        let easy = meaning.contains { ["Gentle", "Beginner", "Warm-up", "Relaxing"].contains($0) }
        return { level in
            level == "Intermediate" ? (easy ? 0.4 : 0.85) : level == "Advanced" ? (easy ? 0.2 : 0.7) : 1
        }
    }

    /// Every move from one pose to the next in a template, either way round
    private static func transitions(_ templates: [SequenceTemplate]) -> Set<String> {
        var moves = Set<String>()
        for template in templates {
            let order = template.poseIds
            for (from, to) in zip(order, order.dropFirst()) where from != to {
                moves.insert("\(from)>\(to)")
                moves.insert("\(to)>\(from)")
            }
        }
        return moves
    }

    /// Whether a section's last pose leads into the next section's first, as some template does
    private static func flows(_ from: SequenceTemplate.Section?, _ to: SequenceTemplate.Section?, _ moves: Set<String>) -> Bool {
        guard let last = from?.poses.last, let first = to?.poses.first else { return true }
        return moves.contains("\(last.poseId)>\(first.poseId)")
    }

    /// "Warm Up and Core from Gentle Core, then Rest from Sleep Well"
    private static func sources(_ parts: [Part]) -> String {
        var runs: [(template: SequenceTemplate, names: [String])] = []
        for part in parts {
            if let last = runs.last, last.template.id == part.template.id {
                runs[runs.count - 1].names.append(part.section.name)
            } else {
                runs.append((part.template, [part.section.name]))
            }
        }
        func list(_ items: [String]) -> String {
            items.count > 1 ? "\(items.dropLast().joined(separator: ", ")) and \(items[items.count - 1])" : items[0]
        }
        return runs.enumerated().map { index, run in "\(index > 0 ? "then " : "")\(list(run.names)) from \(run.template.name)" }
            .joined(separator: ", ")
    }

    /// Each word starting with a capital, as the website's /\b[a-z]/ does: "upper body" → "Upper Body"
    private static func titleCased(_ text: String) -> String {
        func isWord(_ character: Character?) -> Bool {
            guard let character, character.isASCII else { return false }
            return character.isLetter || character.isNumber || character == "_"
        }
        var result = ""
        var previous: Character?
        for character in text {
            let lowercase = character.isASCII && character.isLowercase
            result.append(lowercase && !isWord(previous) ? Character(character.uppercased()) : character)
            previous = character
        }
        return result
    }
}
