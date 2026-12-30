//
//  ExploreView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/12/26.
//

import SwiftUI

struct ExploreView: View {
    @Bindable var poseViewModel: PoseViewModel
    var sequenceViewModel: SequenceViewModel
    var onShowMySequences: () -> Void = {}

    @State private var library = TemplateLibrary.shared

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        let results = poseViewModel.searchResults
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Filter chips at top of scroll content
                    filterChipsRow

                    // A sequence for the search, from the templates that have some of its poses
                    if let query = makeableQuery {
                        makeSequenceLink(query)
                    }

                    if poseViewModel.isLoading && poseViewModel.poses.isEmpty {
                        loadingView
                    } else {
                        // By name, and for what the search asks for ("easy core"): whichever fits the search better first
                        if !results.foundFirst {
                            grid(results.byName)
                        }
                        if !results.found.isEmpty {
                            resultsHeader(results.foundFirst ? "Poses for your search" : "More for your search",
                                          meaning: results.meaning, count: results.found.count)
                            grid(results.found)
                        }
                        if results.foundFirst && !results.byName.isEmpty {
                            resultsHeader("By name", meaning: [], count: results.byName.count)
                            grid(results.byName)
                        }
                    }
                }
            }
            .yogaScreenBackground()
            .refreshable {
                poseViewModel.refresh()
            }
            .navigationTitle("Explore")
            // Under the title rather than along the bottom, where the tab bar floats over it
            .searchable(text: $poseViewModel.searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, or what you're after")
            // What can be typed besides a pose's name
            .searchSuggestions {
                if poseViewModel.searchText.isEmpty {
                    ForEach(PoseFinder.ideas, id: \.self) { idea in
                        Label(idea, systemImage: "magnifyingglass")
                            .searchCompletion(idea)
                    }
                }
            }
            .logsSearch(poseViewModel.searchText, screen: "explore") { results }
            .navigationDestination(for: Pose.self) { pose in
                PoseDetailView(pose: pose, poses: poseViewModel.poses, sequenceViewModel: sequenceViewModel, onShowMySequences: onShowMySequences)
            }
            .navigationDestination(for: SearchSequenceRoute.self) { route in
                SearchSequenceView(
                    query: route.query,
                    poses: poseViewModel.poses,
                    sequenceViewModel: sequenceViewModel,
                    onShowMySequences: onShowMySequences
                )
            }
            .task {
                await library.load()
            }
            .overlay {
                if results.byName.isEmpty && results.found.isEmpty && !poseViewModel.isLoading {
                    if !poseViewModel.searchText.isEmpty {
                        ContentUnavailableView.search(text: poseViewModel.searchText)
                    } else if poseViewModel.errorMessage != nil {
                        ContentUnavailableView(
                            "Error Loading Poses",
                            systemImage: "exclamationmark.triangle",
                            description: Text(poseViewModel.errorMessage ?? "Unknown error")
                        )
                    }
                }
            }
        }
    }

    private var filterChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Category Filter
                Menu {
                    Button("All") {
                        poseViewModel.selectedCategory = nil
                    }

                    Divider()

                    ForEach(Array(PoseCategory.allCases), id: \.self) { category in
                        Button(category.displayName) {
                            poseViewModel.selectedCategory = category
                        }
                    }
                } label: {
                    FilterChip(
                        title: poseViewModel.selectedCategory?.displayName ?? "Category",
                        isActive: poseViewModel.selectedCategory != nil
                    )
                }

                // Difficulty Filter
                Menu {
                    Button("All") {
                        poseViewModel.selectedDifficulty = nil
                    }

                    Divider()

                    ForEach(Array(PoseDifficulty.allCases), id: \.self) { difficulty in
                        Button(difficulty.displayName) {
                            poseViewModel.selectedDifficulty = difficulty
                        }
                    }
                } label: {
                    FilterChip(
                        title: poseViewModel.selectedDifficulty?.displayName ?? "Difficulty",
                        isActive: poseViewModel.selectedDifficulty != nil
                    )
                }

                // Clear filters button
                if poseViewModel.selectedCategory != nil || poseViewModel.selectedDifficulty != nil {
                    Button {
                        poseViewModel.clearFilters()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .frame(minHeight: 44)
        .background(Color.yogaCardBackground)
    }

    /// The search, when a sequence can be made for it
    private var makeableQuery: String? {
        let query = poseViewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !library.templates.isEmpty,
              SearchSequence.make(for: query, poses: poseViewModel.poses, templates: library.templates) != nil else { return nil }
        return query
    }

    private func makeSequenceLink(_ query: String) -> some View {
        NavigationLink(value: SearchSequenceRoute(query: query)) {
            MakeSequenceCard(title: "Make a sequence for “\(query)”", subtitle: "From YogaGeek's templates, a whole section at a time")
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .padding(.top, 12)
    }

    private func grid(_ poses: [Pose]) -> some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(poses) { pose in
                NavigationLink(value: pose) {
                    PoseCardView(pose: pose)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
    }

    /// Above a group of results: what the search was taken to mean, and how many poses
    private func resultsHeader(_ title: String, meaning: [String], count: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(meaning, id: \.self) { label in
                        Text(label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.yogaPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.yogaPrimary.opacity(0.12), in: Capsule())
                    }
                    Text(count == 1 ? "1 pose" : "\(count) poses")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.top, 14)
        .padding(.bottom, -6)
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Loading poses...")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 300)
    }
}

struct FilterChip: View {
    let title: String
    let isActive: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isActive ? Color.yogaPrimary : Color.gray.opacity(0.15))
        .foregroundColor(isActive ? .white : .primary)
        .clipShape(Capsule())
    }
}

#Preview {
    ExploreView(poseViewModel: PoseViewModel(), sequenceViewModel: SequenceViewModel())
}
