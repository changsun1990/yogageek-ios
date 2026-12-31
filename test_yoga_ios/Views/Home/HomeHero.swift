//
//  HomeHero.swift
//  test_yoga_ios
//

import SwiftUI

/// Home's banner, flowing between designing your own sequences and YogaGeek's templates (once some are out), as on the
/// website. It moves on every few seconds while Home is showing, and with a swipe.
struct HomeHero: View {
    let userName: String
    let poses: [Pose]
    /// Whether Home is the tab showing; the banner waits while it isn't
    let isShowing: Bool
    let onCreate: () -> Void
    let onBrowseTemplates: () -> Void

    @State private var library = TemplateLibrary.shared
    @State private var slide = 0
    /// When a finger last moved sideways, so letting go on a button at the end of a swipe doesn't press it
    @State private var lastSwipe = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @Environment(\.colorScheme) private var colorScheme

    private static let slideSeconds = 4.0

    /// Striking poses most people know, in the order the banner prefers them for a goal; the same as the website's
    private static let showcasePoses = [
        "dancers-pose", "crow-pose", "half-moon-pose-(ardha-chandrasana)", "tree-pose", "triangle-pose", "warrior-ii",
        "extended-side-angle", "warrior-iii", "full-wheel-pose-(chakrasana)", "camel-pose", "reverse-warrior", "high-lunge",
        "eagle-pose", "side-plank-pose", "low-lunge", "chair-pose",
    ]

    private struct Turn: Equatable {
        let slide: Int
        let count: Int
        let waits: Bool
    }

    var body: some View {
        let published = library.templates.filter(\.published)
        let count = published.isEmpty ? 1 : 2
        let current = min(slide, count - 1)

        // Both slides share one place, so the banner stays as tall as the taller one
        ZStack {
            designSlide
                .modifier(HeroSlide(index: 0, current: current, reduceMotion: reduceMotion))
            if count > 1 {
                templatesSlide(published, isActive: current == 1)
                    .modifier(HeroSlide(index: 1, current: current, reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                designBackground
                templatesBackground
                    .opacity(current == 1 ? 1 : 0)
            }
            .animation(.easeInOut(duration: 0.7), value: current)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .yogaCardShadow()
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onChanged { if isSideways($0.translation) { lastSwipe = Date() } }
                .onEnded { drag in
                    guard isSideways(drag.translation), abs(drag.translation.width) > 50 else { return }
                    lastSwipe = Date()
                    go(to: current + (drag.translation.width < 0 ? 1 : -1), of: count)
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Next slide") { go(to: current + 1, of: count) }
        .padding(.horizontal)
        .task { await library.load() }
        .task(id: Turn(slide: current, count: count, waits: !isShowing || voiceOverOn)) {
            guard count > 1, isShowing, !voiceOverOn else { return }
            try? await Task.sleep(for: .seconds(Self.slideSeconds))
            guard !Task.isCancelled else { return }
            go(to: current + 1, of: count)
        }
    }

    private func isSideways(_ move: CGSize) -> Bool {
        abs(move.width) > abs(move.height) * 1.5
    }

    private func go(to next: Int, of count: Int) {
        slide = (next + count) % count
    }

    private func unlessSwiping(_ action: () -> Void) {
        if Date().timeIntervalSince(lastSwipe) > 0.3 { action() }
    }

    // MARK: - Your own sequences

    private var designSlide: some View {
        VStack(alignment: .leading, spacing: 16) {
            chip("Welcome back, \(userName)", color: .yogaPrimary, background: Color.yogaPrimary.opacity(0.12))

            title("Design your perfect", accent: "yoga flow", color: .yogaPrimary)

            subtitle("Build a yoga routine or class that's all yours: pick the poses, set the timing, and practice along with guided demo and your favorite music.")

            Button {
                unlessSwiping(onCreate)
            } label: {
                buttonLabel { Label("Create Sequence", systemImage: "plus") }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var designBackground: some View {
        Color.yogaHeroBanner
            .overlay(alignment: .bottomTrailing) {
                glow([Color.yogaPrimary.opacity(0.15), Color.yogaSecondary.opacity(0.08), .clear], size: 180)
                    .offset(x: 50, y: 50)
            }
    }

    // MARK: - Templates

    private func templatesSlide(_ published: [SequenceTemplate], isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                unlessSwiping(onBrowseTemplates)
            } label: {
                HeroFlow(cards: showcase(published), isActive: isActive, isMoving: isActive && isShowing && !reduceMotion)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)

            chip(
                "New",
                color: colorScheme == .dark ? Color(red: 1, green: 0.85, blue: 0.45) : Color(red: 0.54, green: 0.42, blue: 0.11),
                background: colorScheme == .dark ? Color(red: 1, green: 0.85, blue: 0.45).opacity(0.16) : Color(red: 1, green: 0.95, blue: 0.77)
            )

            title("Templates are", accent: "here", color: .yogaSecondary, inOneLine: true)

            subtitle("Ready-made sequences \(lengths(published)). Practice one as it is, or make it your own.")

            Button {
                unlessSwiping(onBrowseTemplates)
            } label: {
                buttonLabel {
                    HStack(spacing: 6) {
                        Text("Browse templates")
                        Image(systemName: "chevron.right").font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A sunrise wash with soft light in two corners
    private var templatesBackground: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(red: 0.24, green: 0.18, blue: 0.15), Color(red: 0.19, green: 0.17, blue: 0.15), Color(red: 0.14, green: 0.19, blue: 0.16)]
                : [Color(red: 0.973, green: 0.906, blue: 0.863), Color(red: 0.957, green: 0.929, blue: 0.886), Color(red: 0.894, green: 0.937, blue: 0.902)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(alignment: .topTrailing) {
            glow([Color(red: 0.89, green: 0.62, blue: 0.27).opacity(0.3), .clear], size: 260).offset(x: 20, y: -120)
        }
        .overlay(alignment: .bottomTrailing) {
            glow([Color.yogaPrimary.opacity(0.3), .clear], size: 240).offset(x: 70, y: 90)
        }
    }

    private func lengths(_ published: [SequenceTemplate]) -> String {
        let minutes = published.map(\.minutes)
        guard let shortest = minutes.min(), let longest = minutes.max(), shortest < longest else {
            return "of about \(minutes.first ?? 0) minutes"
        }
        return "from \(shortest) to \(longest) minutes"
    }

    /// A different pose for each of the first goals: the first showcase pose its templates use, or else their most used one
    private func showcase(_ published: [SequenceTemplate]) -> [HeroFlow.Card] {
        let posesById = Dictionary(poses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var goals: [String] = []
        for template in published where !goals.contains(template.goal) { goals.append(template.goal) }
        var picked = Set<String>()
        return goals.prefix(4).map { goal in
            let ids = published.filter { $0.goal == goal }.flatMap(\.poseIds)
                .filter { !picked.contains($0) && posesById[$0]?.imageURL.hasPrefix("http") == true }
            let uses = Dictionary(ids.map { ($0, 1) }, uniquingKeysWith: +)
            let id = Self.showcasePoses.first { uses[$0] != nil }
                ?? uses.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
            if let id { picked.insert(id) }
            return HeroFlow.Card(goal: goal, imageURL: id.flatMap { posesById[$0]?.imageURL } ?? "")
        }
    }

    // MARK: - Shared pieces

    private func chip(_ text: String, color: Color, background: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "sparkles")
                .font(.caption2)
            Text(text)
                .font(.caption)
                .fontWeight(.medium)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(background)
        .clipShape(Capsule())
    }

    private func title(_ text: String, accent: String, color: Color, inOneLine: Bool = false) -> some View {
        let layout = inOneLine
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        return layout {
            Text(text)
                .font(.yogaTitle(26))
                .foregroundStyle(.primary)
            Text(accent)
                .font(.yogaAccent(28))
                .italic()
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func subtitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func buttonLabel(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(.yogaHeadline())
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.yogaPrimary)
            .clipShape(Capsule())
    }

    private func glow(_ colors: [Color], size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: colors, center: .center, startRadius: size * 0.05, endRadius: size * 0.5))
            .frame(width: size, height: size)
    }
}

/// Fades and drifts a slide in from its side as the last one leaves by the other
private struct HeroSlide: ViewModifier {
    let index: Int
    let current: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let isActive = index == current
        content
            .opacity(isActive ? 1 : 0)
            .offset(x: isActive || reduceMotion ? 0 : index < current ? -48 : 48)
            .animation(reduceMotion ? .easeInOut(duration: 0.3) : .timingCurve(0.22, 1, 0.36, 1, duration: 0.7), value: current)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
    }
}

/// A pose from each goal, up and down along a sequence's dotted path
private struct HeroFlow: View {
    struct Card: Identifiable {
        let goal: String
        let imageURL: String
        var id: String { goal }
    }

    let cards: [Card]
    let isActive: Bool
    let isMoving: Bool

    private static let height: CGFloat = 150
    /// Each photo's place in the space left around it (from 0 to 1), tilt and size
    private static let places: [(x: CGFloat, y: CGFloat, tilt: Double, size: CGSize)] = [
        (0, 0.85, -8, CGSize(width: 69, height: 88)),
        (0.33, 0.08, 5, CGSize(width: 74, height: 94)),
        (0.66, 0.8, -4, CGSize(width: 78, height: 99)),
        (1, 0, 7, CGSize(width: 69, height: 88)),
    ]

    var body: some View {
        GeometryReader { space in
            HeroFlowDots(isMoving: isMoving)

            ForEach(Array(zip(cards, Self.places).enumerated()), id: \.element.0.id) { index, item in
                let (card, place) = item
                HeroFlowPhoto(card: card, tilt: place.tilt, index: index, isMoving: isMoving)
                    .frame(width: place.size.width, height: place.size.height)
                    // Each photo comes in after the last, and goes back once the slide has faded away
                    .scaleEffect(isActive ? 1 : 0.9)
                    .opacity(isActive ? 1 : 0)
                    .offset(y: isActive ? 0 : 36)
                    .animation(
                        isActive
                            ? .timingCurve(0.22, 1, 0.36, 1, duration: 1).delay(0.2 + Double(index) * 0.13)
                            : .linear(duration: 0.01).delay(0.7),
                        value: isActive
                    )
                    .offset(
                        x: (space.size.width - place.size.width) * place.x,
                        y: (space.size.height - place.size.height) * place.y
                    )
            }
        }
        .frame(height: Self.height)
        .contentShape(Rectangle())
    }
}

/// The path's dots, moving along it
private struct HeroFlowDots: View {
    let isMoving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6)
            HeroFlowPath()
                .stroke(
                    Color.yogaPrimary.opacity(0.75),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 13], dashPhase: -26.2 * seconds / 1.6)
                )
        }
    }
}

private struct HeroFlowPhoto: View {
    let card: HeroFlow.Card
    let tilt: Double
    let index: Int
    let isMoving: Bool

    var body: some View {
        let style = TemplateGoalStyle(goal: card.goal)
        // Bobs gently, each photo in its own time
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6)
            let rise = (1 - cos((seconds + Double(index) * 1.4) / 6 * 2 * .pi)) / 2
            photo(style)
                .rotationEffect(.degrees(tilt * (1 - 0.4 * rise)))
                .offset(y: -6 * rise)
        }
    }

    private func photo(_ style: TemplateGoalStyle) -> some View {
        PosePhoto(imageURL: card.imageURL)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white, lineWidth: 2))
            .overlay(alignment: .bottomLeading) {
                Image(systemName: style.symbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(style.color, in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .padding(5)
            }
            .shadow(color: .black.opacity(0.22), radius: 8, y: 6)
    }
}

/// The website's path, drawn in a 460 by 260 space and stretched to fit
private struct HeroFlowPath: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 460 * rect.width, y: rect.minY + y / 260 * rect.height)
        }
        var path = Path()
        path.move(to: point(-10, 240))
        path.addCurve(to: point(51, 174), control1: point(20, 210), control2: point(25, 178))
        path.addCurve(to: point(170, 80), control1: point(77, 170), control2: point(130, 78))
        path.addCurve(to: point(285, 164), control1: point(210, 82), control2: point(250, 168))
        path.addCurve(to: point(409, 66), control1: point(320, 160), control2: point(370, 62))
        path.addCurve(to: point(480, 20), control1: point(448, 70), control2: point(455, 40))
        return path
    }
}
