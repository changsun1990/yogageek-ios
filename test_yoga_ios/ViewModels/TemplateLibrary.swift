//
//  TemplateLibrary.swift
//  test_yoga_ios
//

import Foundation
import SwiftUI
import FirebaseAuth

/// YogaGeek's templates, read once per launch, for the Templates tab and New Sequence's From Template.
/// Admins can change them for everyone from here.
@Observable
class TemplateLibrary {
    static let shared = TemplateLibrary()

    private(set) var templates: [SequenceTemplate] = []
    private(set) var hasLoaded = false
    private(set) var loadFailed = false
    /// Whether the account signed in can change templates: shows Edit and New Template
    private(set) var canEdit = false
    private var isLoading = false
    private var userId: String?

    private let templateService = TemplateService()

    /// Each goal once, in the order its first template comes
    var goals: [String] {
        var seen = Set<String>()
        return templates.map(\.goal).filter { seen.insert($0).inserted }
    }

    /// Reads the templates the first time, or again after a failed try
    func load() async {
        guard !isLoading, !hasLoaded || loadFailed else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            templates = try await templateService.fetchTemplates()
            loadFailed = false
        } catch {
            print("[TemplateLibrary] Loading templates failed: \(error)")
            loadFailed = templates.isEmpty
        }
        hasLoaded = true
    }

    /// Checks whether the account that just signed in (or opened the app) is an admin
    func checkAdmin(_ user: User?) async {
        userId = user?.uid
        guard let user else {
            canEdit = false
            return
        }
        let isAdmin = await AuthService.shared.isAdmin(user)
        // Still the same account once the answer comes
        if userId == user.uid {
            canEdit = isAdmin
        }
    }

    // MARK: - Admin changes

    /// A new template's id, from its name, that no other template has
    func newId(for name: String) -> String {
        let words = name.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let base = words.isEmpty ? "template" : words.joined(separator: "-")
        let taken = Set(templates.map(\.id))
        var id = base, number = 2
        while taken.contains(id) {
            id = "\(base)-\(number)"
            number += 1
        }
        return id
    }

    /// Where a new template goes: after all the others
    var nextOrder: Int { (templates.map(\.order).max() ?? -1) + 1 }

    /// Saves a new or changed template for everyone, and shows it here at once
    func save(_ template: SequenceTemplate) async throws {
        guard let userId else { throw TemplateLibraryError.notSignedIn }
        try await templateService.save(template, userId: userId)
        if let index = templates.firstIndex(where: { $0.id == template.id }) {
            templates[index] = template
        } else {
            templates.append(template)
        }
    }

    /// Takes the template out of the Templates tab for everyone
    func delete(_ template: SequenceTemplate) async throws {
        guard let userId else { throw TemplateLibraryError.notSignedIn }
        try await templateService.delete(template, userId: userId)
        templates.removeAll { $0.id == template.id }
    }
}

enum TemplateLibraryError: LocalizedError {
    case notSignedIn

    var errorDescription: String? { "Sign in again to change templates." }
}
