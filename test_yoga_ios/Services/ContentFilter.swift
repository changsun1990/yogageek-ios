//
//  ContentFilter.swift
//  test_yoga_ios
//

import Foundation

/// Catches profanity and slurs before they're posted to the community. App Review asks apps where people post
/// to filter objectionable content; reports and blocking handle whatever gets past it.
nonisolated enum ContentFilter {
    /// Blocked wherever a word starts with them, so other endings ("-ing", "-s") are caught too
    private static let blockedStems = [
        "fuck", "fuk", "motherf", "shit", "bullshit", "bitch", "cunt", "asshol", "bastard", "whore", "slut",
        "twat", "wank", "bollock", "dildo", "jizz", "porn", "rapist", "nigger", "nigga", "faggot", "wetback",
    ]

    /// Blocked only as whole words, since each also starts ordinary words ("cockpit", "assume", "Dickinson")
    private static let blockedWords: Set<String> = [
        "ass", "arse", "dick", "dicks", "dickhead", "cock", "cocks", "pussy", "tits", "cum", "milf", "horny",
        "rape", "raped", "fag", "fags", "retard", "retarded", "retards", "spic", "chink", "kike", "tranny", "kys",
    ]

    private static let blockedPhrases = ["kill yourself", "killyourself"]

    /// Look-alike characters people type to slip past filters, as in "sh1t"
    private static let lookAlikes: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "@": "a", "$": "s"]

    /// Whether every piece of text can be posted
    static func allows(_ texts: String...) -> Bool {
        texts.allSatisfy(allows)
    }

    private static func allows(_ text: String) -> Bool {
        let folded = String(
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .lowercased()
                .map { lookAlikes[$0] ?? $0 }
        )
        let words = folded.split { !$0.isLetter }.map(String.init)
        let spaced = words.joined(separator: " ")
        if blockedPhrases.contains(where: { spaced.contains($0) }) {
            return false
        }
        return !words.contains { word in
            blockedWords.contains(word) || blockedStems.contains(where: word.hasPrefix)
        }
    }
}
