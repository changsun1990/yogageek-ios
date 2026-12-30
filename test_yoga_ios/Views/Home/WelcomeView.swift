//
//  WelcomeView.swift
//  test_yoga_ios
//

import SwiftUI

/// Home for someone without an account, like the website's welcome page: one line on what YogaGeek does,
/// poses drifting by to open, and a free account when they're ready
struct WelcomeView: View {
    var poseViewModel: PoseViewModel
    var sequenceViewModel: SequenceViewModel
    @Binding var selectedTab: AppTab
    @Environment(\.account) private var account

    /// Familiar poses lead the strip, as on the website
    private static let starterSearches = ["mountain", "downward facing dog", "warrior 2", "tree", "child", "triangle", "cobra", "chair", "bridge", "pigeon"]

    /// Until the library loads (or if it can't, and the sample poses stand in), the size it has
    private var poseCount: String {
        poseViewModel.poses.isEmpty || poseViewModel.errorMessage != nil ? "370+" : "\(poseViewModel.poses.count)"
    }

    /// The familiar poses, then others spread across the library, 18 in all
    private var marqueePoses: [Pose] {
        let withPhotos = poseViewModel.poses.filter { $0.imageURL.hasPrefix("http") }
        var picked: [Pose] = []
        for term in Self.starterSearches {
            if let pose = PoseSearch.results(for: term, in: withPhotos).first,
               !picked.contains(where: { $0.id == pose.id }) {
                picked.append(pose)
            }
        }
        let rest = withPhotos.filter { pose in !picked.contains { $0.id == pose.id } }
        let step = max(1, rest.count / 8)
        let spread = rest.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        return picked + spread.prefix(max(0, 18 - picked.count))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 14) {
                        HStack(spacing: 8) {
                            Image(.yogaGeekLogo)
                                .resizable()
                                .frame(width: 30, height: 30)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text("YogaGeek")
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                        }

                        VStack(spacing: 2) {
                            Text("Design your perfect")
                                .font(.yogaTitle(32))
                            Text("yoga flow")
                                .font(.yogaAccent(36))
                                .italic()
                                .foregroundStyle(Color.yogaPrimary)
                        }

                        Text("Learn \(poseCount) poses with Sanskrit pronunciation, build your own sequences, and practice with a calm guiding voice.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 24)

                    if !marqueePoses.isEmpty {
                        PoseMarquee(poses: marqueePoses)
                    }

                    VStack(spacing: 12) {
                        Button {
                            selectedTab = .explore
                        } label: {
                            Label("Start exploring poses", systemImage: "figure.yoga")
                        }
                        .buttonStyle(PillButtonStyle(prominent: true))

                        Button("Create a free account") { account.openSignIn(.signUp) }
                            .buttonStyle(PillButtonStyle(prominent: false))

                        HStack(spacing: 4) {
                            Text("Already have an account?")
                                .foregroundStyle(.secondary)
                            Button("Sign in") { account.openSignIn(.signIn) }
                                .fontWeight(.semibold)
                                .tint(Color.yogaPrimary)
                        }
                        .font(.subheadline)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.top, 24)
                .padding(.bottom, 32)
            }
            .yogaScreenBackground()
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Pose.self) { pose in
                PoseDetailView(pose: pose, poses: poseViewModel.poses, sequenceViewModel: sequenceViewModel, onShowMySequences: { selectedTab = .mySequences })
            }
        }
    }
}

#Preview {
    WelcomeView(poseViewModel: PoseViewModel(), sequenceViewModel: SequenceViewModel(), selectedTab: .constant(.home))
}
