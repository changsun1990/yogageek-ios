//
//  GuestFeatureView.swift
//  test_yoga_ios
//

import SwiftUI

/// Stands in for a tab that needs an account, saying what it's for, as the website does for guests
struct GuestFeatureView: View {
    enum Feature {
        case sequences
        case community
        case profile
    }

    let feature: Feature
    @Environment(\.account) private var account
    @State private var showingAbout = false

    private struct Content {
        let navigationTitle: String
        let icon: String
        let badge: String
        let title: String
        let message: String
        let points: [String]
        let plan: String
    }

    private var content: Content {
        switch feature {
        case .sequences:
            Content(
                navigationTitle: "My Sequences",
                icon: "list.bullet.rectangle",
                badge: "Included in Premium",
                title: "Build your own sequences",
                message: "Plan your classes and home practice in YogaGeek, then practice them with guided timers.",
                points: [
                    "Build section by section, from warm-up to cool-down",
                    "Set how long to hold each pose, and add breath notes and your own cues",
                    "Organize sequences into groups, or start from a template",
                    "Practice with timers, a calm voice reading cues, and music",
                ],
                plan: "Sequences are part of Premium. Create a free account, then try Premium free for a month."
            )
        case .community:
            Content(
                navigationTitle: "Community",
                icon: "person.3",
                badge: "Discussions free · Sequences in Premium",
                title: "The YogaGeek community",
                message: "Ask questions, share what's working, and practice flows other yogis have built.",
                points: [
                    "Join discussions with yogis everywhere",
                    "Open, practice, like and save the sequences others share",
                    "Share your own sequences",
                ],
                plan: "Discussions are free with an account. Community sequences are part of Premium, and your first month is free."
            )
        case .profile:
            Content(
                navigationTitle: "Profile",
                icon: "person.crop.circle",
                badge: "Free account",
                title: "Your YogaGeek account",
                message: "One account for this app and yogatechie.com, so your sequences and practice go wherever you do.",
                points: [
                    "Save the sequences you build and practice them anywhere",
                    "Join discussions and share your own flows",
                    "Keep track of your practice minutes",
                    "Try Premium free for a month",
                ],
                plan: "Exploring every pose is free, with or without an account."
            )
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: content.icon)
                        .font(.system(size: 30))
                        .foregroundStyle(Color.yogaPrimary)
                        .frame(width: 72, height: 72)
                        .background(Color.yogaPrimary.opacity(0.12), in: Circle())

                    Label(content.badge, systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.yogaPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.yogaPrimary.opacity(0.12), in: Capsule())

                    VStack(spacing: 8) {
                        Text(content.title)
                            .font(.yogaTitle(26))
                        Text(content.message)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(content.points, id: \.self) { point in
                            Label {
                                Text(point)
                                    .font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.yogaPrimary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.yogaCardBackground, in: RoundedRectangle(cornerRadius: 16))

                    VStack(spacing: 12) {
                        Button("Create a free account") { account.openSignIn(.signUp) }
                            .buttonStyle(PillButtonStyle(prominent: true))
                        Button("Sign in") { account.openSignIn(.signIn) }
                            .buttonStyle(PillButtonStyle(prominent: false))
                    }

                    Text(content.plan)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if feature == .profile {
                        Button("About YogaGeek") { showingAbout = true }
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(Color.yogaSurface)
            .navigationTitle(content.navigationTitle)
            .sheet(isPresented: $showingAbout) {
                AboutView()
            }
        }
    }
}

/// The website's pill buttons: green for the main action, outlined for the other
struct PillButtonStyle: ButtonStyle {
    var prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.yogaHeadline())
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 20)
            .foregroundStyle(prominent ? Color.white : Color.yogaPrimary)
            .background(prominent ? Color.yogaPrimary : Color.yogaCardBackground, in: Capsule())
            .overlay {
                if !prominent {
                    Capsule().strokeBorder(Color.yogaPrimary.opacity(0.35), lineWidth: 1.5)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

#Preview {
    GuestFeatureView(feature: .community)
}
