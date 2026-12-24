//
//  WelcomeView.swift
//  test_yoga_ios
//

import SwiftUI

/// Home for someone without an account, like the website's welcome page: what YogaGeek does, poses to open
/// right away, and a free account when they're ready
struct WelcomeView: View {
    var poseViewModel: PoseViewModel
    var sequenceViewModel: SequenceViewModel
    @Binding var selectedTab: AppTab
    @Environment(\.account) private var account

    /// Until the library loads (or if it can't, and the sample poses stand in), the size it has
    private var poseCount: String {
        poseViewModel.poses.isEmpty || poseViewModel.errorMessage != nil ? "370+" : "\(poseViewModel.poses.count)"
    }

    /// Beginner poses with photos, for a first look at the library
    private var starterPoses: [Pose] {
        let withPhotos = poseViewModel.poses.filter { $0.imageURL.hasPrefix("http") }
        let beginners = withPhotos.filter { $0.difficulty == .beginner }
        return Array((beginners.isEmpty ? withPhotos : beginners).prefix(12))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    hero

                    if !starterPoses.isEmpty {
                        starterPosesSection
                    }

                    highlights

                    VStack(spacing: 14) {
                        WelcomeFeature(
                            icon: "books.vertical",
                            title: "A pose library you'll actually use",
                            text: "Every pose with English and Sanskrit names, recorded pronunciation, teaching cues, alignment, muscle groups and variations. Search the way you think: “warrior 2” and “shirshasana” both work."
                        )
                        WelcomeFeature(
                            icon: "rectangle.stack",
                            title: "Build sequences section by section",
                            text: "Warm up, peak, cool down. Organize poses into sections, set how long to hold each one, and add breath notes and your own cues. Save templates for the classes you teach again and again."
                        )
                        WelcomeFeature(
                            icon: "waveform",
                            title: "Practice with a calm, guided voice",
                            text: "Practice mode shows one pose at a time with its photo, breath and cues, keeps time for you, and reads names and cues aloud, with music from Spotify or Apple Music underneath."
                        )
                        WelcomeFeature(
                            icon: "person.3",
                            title: "Share flows with people who get it",
                            text: "Join discussions with yogis everywhere, practice the sequences others share, and publish your own for others to like, save and comment on."
                        )
                    }
                    .padding(.horizontal)

                    steps

                    closing
                }
                .padding(.vertical, 8)
            }
            .yogaScreenBackground()
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Pose.self) { pose in
                PoseDetailView(pose: pose, poses: poseViewModel.poses, sequenceViewModel: sequenceViewModel)
            }
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(.yogaGeekLogo)
                    .resizable()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("Welcome to YogaGeek")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.yogaPrimary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Design your perfect")
                    .font(.yogaTitle(28))
                Text("yoga flow")
                    .font(.yogaAccent(30))
                    .italic()
                    .fontDesign(.serif)
                    .foregroundStyle(Color.yogaPrimary)
            }

            Text("Learn \(poseCount) poses with Sanskrit pronunciation and teaching cues, build sequences section by section, and practice them with guided timers and a calm voice, for your own mat or the classes you teach.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                Button {
                    selectedTab = .explore
                } label: {
                    Label("Start exploring poses", systemImage: "square.grid.2x2")
                }
                .buttonStyle(PillButtonStyle(prominent: true))

                Button("Create a free account") { account.openSignIn(.signUp) }
                    .buttonStyle(PillButtonStyle(prominent: false))
            }

            HStack(spacing: 4) {
                Text("Already have an account?")
                    .foregroundStyle(.secondary)
                Button("Sign in") { account.openSignIn(.signIn) }
                    .fontWeight(.semibold)
                    .tint(Color.yogaPrimary)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.yogaHeroBanner)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .yogaCardShadow()
        .padding(.horizontal)
    }

    // MARK: - Starter Poses

    private var starterPosesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Start with the poses")
                    .font(.yogaTitle(20))
                Spacer()
                Button("Explore all") {
                    selectedTab = .explore
                }
                .font(.subheadline)
                .foregroundStyle(Color.yogaPrimary)
            }
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(starterPoses) { pose in
                        NavigationLink(value: pose) {
                            HomePoseCard(pose: pose)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Highlights

    private var highlights: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            WelcomeHighlight(value: poseCount, label: "poses with cues")
            WelcomeHighlight(value: "English + Sanskrit", label: "names, with pronunciation")
            WelcomeHighlight(value: "Timers + voice", label: "for guided practice")
            WelcomeHighlight(value: "Spotify + Apple Music", label: "while you practice")
        }
        .padding(.horizontal)
    }

    // MARK: - Steps

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Three steps to your own flow")
                .font(.yogaTitle(20))

            WelcomeStep(number: 1, title: "Explore", text: "Browse the pose library: learn names, pronunciation, cues and alignment.")
            WelcomeStep(number: 2, title: "Build", text: "Start from scratch, a template, or a community sequence, and make it yours.")
            WelcomeStep(number: 3, title: "Practice & share", text: "Press play for a guided session, then share the flow with the community.")
        }
        .padding(.horizontal)
    }

    // MARK: - Closing

    private var closing: some View {
        VStack(spacing: 14) {
            Text("Ready to design your flow?")
                .font(.yogaTitle(22))
                .multilineTextAlignment(.center)

            Text("Start with the poses: no account needed. When you're ready, a free account opens them all.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Create a free account") { account.openSignIn(.signUp) }
                .buttonStyle(PillButtonStyle(prominent: true))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal)
        .padding(.bottom, 12)
    }
}

// MARK: - Supporting Views

private struct WelcomeHighlight: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.yogaHeadline(15))
                .foregroundStyle(Color.yogaPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .padding(14)
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

private struct WelcomeFeature: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.yogaPrimary)
                .frame(width: 44, height: 44)
                .background(Color.yogaPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.yogaHeadline())
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .yogaCardShadow()
    }
}

private struct WelcomeStep: View {
    let number: Int
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.yogaHeadline())
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Color.yogaPrimary, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    WelcomeView(poseViewModel: PoseViewModel(), sequenceViewModel: SequenceViewModel(), selectedTab: .constant(.home))
}
