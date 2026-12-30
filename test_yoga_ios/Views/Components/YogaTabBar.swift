//
//  YogaTabBar.swift
//  test_yoga_ios
//

import SwiftUI

extension AppTab {
    /// The tab's name in the tab bar, shortened to fit six across, as on the website
    var shortName: String {
        self == .mySequences ? "Sequences" : rawValue
    }

    /// The tab's symbol in the tab bar; the website's tab bar has matching icons
    var symbol: String {
        switch self {
        case .home: "house"
        case .explore: "figure.yoga"
        case .templates: "square.grid.2x2"
        case .mySequences: "rectangle.stack"
        case .community: "person.2"
        case .profile: "person.crop.circle"
        }
    }
}

/// The tabs along the bottom: a floating glass bar where the chosen tab sits in a sage
/// pill that glides from tab to tab, its symbol giving a little hop. The website's tab bar on phones matches it.
struct YogaTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pill
    /// Taps on each tab, to hop its symbol
    @State private var hops: [AppTab: Int] = [:]
    @State private var taps = 0

    /// The bar's height, which stays the same with larger text
    private static let height: CGFloat = 65

    /// How far the bar sits down in the home indicator's margin, as the system's does; on phones with a Home
    /// button, it stands up off the bottom edge instead
    static func drop(bottomInset: CGFloat) -> CGFloat {
        bottomInset > 20 ? 14 : -8
    }

    /// The room the bar takes at the bottom of each screen, above the safe area
    static func space(bottomInset: CGFloat) -> CGFloat {
        height - drop(bottomInset: bottomInset) + 4
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(5)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, 16)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: taps)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let isSelected = selection == tab
        return Button {
            hops[tab, default: 0] += 1
            taps += 1
            withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) {
                selection = tab
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.symbol)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(height: 24)
                    .symbolEffect(.bounce.up, value: hops[tab, default: 0])

                Text(tab.shortName)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 2)
            .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.6))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.yogaPrimary.gradient)
                        .shadow(color: Color.yogaPrimary.opacity(0.45), radius: 8, y: 3)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    /// Leaves `space` at the bottom of every screen for the YogaTabBar floating over them, and tells `onBottomInset`
    /// the home indicator's margin. The room goes in UIKit's safe area, which reaches screens pushed onto a tab's
    /// navigation stack too; a SwiftUI inset only reaches the first screen.
    func yogaTabBarSpace(_ space: CGFloat, onBottomInset: @escaping (CGFloat) -> Void) -> some View {
        background(TabBarSafeArea(space: space, onBottomInset: onBottomInset).allowsHitTesting(false))
    }
}

private struct TabBarSafeArea: UIViewControllerRepresentable {
    let space: CGFloat
    let onBottomInset: (CGFloat) -> Void

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onBottomInset = onBottomInset
        controller.space = space
    }

    final class Controller: UIViewController {
        var space: CGFloat = 0 {
            didSet { apply() }
        }
        var onBottomInset: (CGFloat) -> Void = { _ in }
        private var reportedInset: CGFloat?

        /// The screen everything is in, whose safe area its screens all share
        private var root: UIViewController {
            var controller: UIViewController = self
            while let parent = controller.parent { controller = parent }
            return controller
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            root.additionalSafeAreaInsets.bottom = 0
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            // The window's margin, without the room for the bar
            guard let inset = view.window?.safeAreaInsets.bottom, inset != reportedInset else { return }
            reportedInset = inset
            // After this layout pass, rather than changing SwiftUI's state in the middle of it
            Task { @MainActor [onBottomInset] in onBottomInset(inset) }
        }

        private func apply() {
            guard parent != nil, root.additionalSafeAreaInsets.bottom != space else { return }
            root.additionalSafeAreaInsets.bottom = space
        }
    }
}

#Preview {
    @Previewable @State var selection = AppTab.home
    VStack {
        Spacer()
        YogaTabBar(selection: $selection)
    }
    .background(Color.yogaSurface)
}
