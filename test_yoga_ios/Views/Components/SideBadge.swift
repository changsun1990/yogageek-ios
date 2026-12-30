//
//  SideBadge.swift
//  test_yoga_ios
//

import SwiftUI

/// The side or sides a one-sided pose works, in order, in the website's side colors: right terracotta, left teal. In
/// a section that switches sides each round, "→" is both sides every round and "⇄" one side a round, switching
struct SideBadge: View {
    let sides: [BodySide]
    var switchSides = false

    /// One side a round, switching, rather than both sides every round
    private var oneEachRound: Bool { switchSides && sides.count == 1 }

    var body: some View {
        let shown = oneEachRound ? [sides[0], sides[0].other] : sides
        HStack(spacing: 3) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, side in
                if index > 0 {
                    // Both in a row, or the other side the next round
                    Image(systemName: oneEachRound ? "arrow.left.arrow.right" : "arrow.right")
                        .font(.system(size: 7, weight: .heavy))
                        .foregroundStyle(.secondary)
                }
                Circle()
                    .fill(side.color)
                    .frame(width: 6, height: 6)
                Text(side.name)
            }
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.primary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color(.systemGray6), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// What the arrows mean, said in words
    private var accessibilityText: String {
        if oneEachRound {
            return "\(sides[0].name) side, then \(sides[0].other.name.lowercased()) side the next round"
        }
        let order = sides.map { "\($0.name) side" }.joined(separator: ", then ")
        return switchSides ? order + ", every round, starting on the other side the next round" : order
    }
}

extension BodySide {
    /// As the 3D teacher on the website wears them
    var color: Color {
        self == .right ? Color(red: 0.91, green: 0.46, blue: 0.31) : Color(red: 0.11, green: 0.47, blue: 0.44)
    }
}

#Preview {
    VStack(spacing: 12) {
        SideBadge(sides: [.right, .left])
        SideBadge(sides: [.left])
        SideBadge(sides: [.right], switchSides: true)
        SideBadge(sides: [.right, .left], switchSides: true)
    }
}
