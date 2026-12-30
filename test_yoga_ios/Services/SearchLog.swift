//
//  SearchLog.swift
//  test_yoga_ios
//

import SwiftUI
import FirebaseAnalytics

extension View {
    /// Sends what's searched in the pose library to Analytics, once typing stops, as the website does
    func logsSearch(_ search: String, screen: String, results: @escaping () -> PoseFinder.Results) -> some View {
        modifier(SearchLog(search: search, screen: screen, results: results))
    }
}

/// What people search the pose library for, with how many poses it found and how it was understood, so the search
/// can learn the words people use. The same search isn't sent twice in a row
private struct SearchLog: ViewModifier {
    let search: String
    let screen: String
    /// Worked out only when the search is sent
    let results: () -> PoseFinder.Results

    private static var lastSent = ""

    func body(content: Content) -> some View {
        let term = String(search.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(100))
        content.task(id: term) {
            guard term.count >= 2, term != Self.lastSent else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            Self.lastSent = term
            let found = results()
            Analytics.logEvent(AnalyticsEventSearch, parameters: [
                AnalyticsParameterSearchTerm: term,
                "results": found.byName.count + found.found.count,
                "understood": String(found.meaning.joined(separator: ", ").prefix(100)),
                "screen": screen,
            ])
        }
    }
}
