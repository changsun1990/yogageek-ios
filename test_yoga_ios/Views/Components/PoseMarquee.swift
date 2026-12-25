//
//  PoseMarquee.swift
//  test_yoga_ios
//

import SwiftUI

/// Pose photos drifting slowly across the screen, as on the website's welcome page; tapping one opens it.
/// With Reduce Motion on, it's a row to scroll by hand instead.
struct PoseMarquee: View {
    let poses: [Pose]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()
    @State private var rowWidth: CGFloat = 0

    private let spacing: CGFloat = 14
    /// Points per second: about as unhurried as the website's
    private let speed: CGFloat = 26

    var body: some View {
        if reduceMotion {
            ScrollView(.horizontal, showsIndicators: false) {
                row
                    .padding(.horizontal)
                    .padding(.vertical, 10)
            }
        } else {
            TimelineView(.animation) { context in
                // Two copies side by side, so the strip loops without a seam
                let cycle = rowWidth + spacing
                let travelled = CGFloat(context.date.timeIntervalSince(startDate)) * speed
                let offset = cycle > 0 ? travelled.truncatingRemainder(dividingBy: cycle) : 0

                Color.clear
                    .frame(height: 232)
                    .overlay(alignment: .leading) {
                        HStack(spacing: spacing) {
                            row
                            row.accessibilityHidden(true)
                        }
                        .fixedSize()
                        .offset(x: -offset)
                    }
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.06),
                        .init(color: .black, location: 0.94),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
    }

    private var row: some View {
        HStack(spacing: spacing) {
            ForEach(poses) { pose in
                NavigationLink(value: pose) {
                    MarqueeCard(pose: pose)
                }
                .buttonStyle(.plain)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
    }
}

private struct MarqueeCard: View {
    let pose: Pose

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PosePhoto(imageURL: pose.imageURL)
                .frame(width: 200, height: 150)

            VStack(alignment: .leading, spacing: 2) {
                Text(pose.nameEnglish)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                if !pose.nameSanskrit.isEmpty {
                    Text(pose.nameSanskrit)
                        .font(.yogaAccent(13))
                        .italic()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(width: 200, alignment: .leading)
        }
        .background(Color.yogaCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .yogaCardShadow()
    }
}
