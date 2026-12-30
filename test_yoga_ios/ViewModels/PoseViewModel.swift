//
//  PoseViewModel.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import Foundation
import SwiftUI

@Observable
class PoseViewModel {
    var poses: [Pose] = []
    var searchText: String = ""
    var selectedCategory: PoseCategory?
    var selectedDifficulty: PoseDifficulty?
    var isLoading: Bool = false
    var errorMessage: String?

    private let poseService = PoseService()

    /// The poses in the chosen category and level, by name and for what the search asks for ("easy core")
    var searchResults: PoseFinder.Results {
        var result = poses

        if let category = selectedCategory {
            result = result.filter { $0.categories.contains(category.rawValue) }
        }

        if let difficulty = selectedDifficulty {
            result = result.filter { $0.difficulty == difficulty }
        }

        return PoseFinder.search(searchText, in: result)
    }

    init() {
        loadPoses()
    }

    func loadPoses() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                let firestorePoses = try await poseService.fetchPoses()
                await MainActor.run {
                    if firestorePoses.isEmpty {
                        // Fallback to mock data if Firestore is empty
                        self.poses = MockPoseData.poses
                    } else {
                        self.poses = firestorePoses
                    }
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    // Fallback to mock data on error
                    self.poses = MockPoseData.poses
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    func refresh() {
        loadPoses()
    }

    func clearFilters() {
        searchText = ""
        selectedCategory = nil
        selectedDifficulty = nil
    }
}
