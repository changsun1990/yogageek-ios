//
//  PoseImageView.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/13/26.
//

import SwiftUI
import UIKit

struct PoseImageView: View {
    let imageURL: String
    var size: CGFloat? = 80
    var maxSize: CGFloat? = nil
    var cornerRadius: CGFloat = 12

    @State private var uiImage: UIImage?
    @State private var didFail = false

    private var isWebURL: Bool {
        imageURL.hasPrefix("http://") || imageURL.hasPrefix("https://")
    }

    private var effectiveSize: CGFloat { size ?? 80 }

    var body: some View {
        Group {
            if isWebURL {
                if let uiImage {
                    applyImageModifiers(to: Image(uiImage: uiImage))
                } else if didFail {
                    symbolImage("figure.yoga", color: .secondary)
                } else {
                    ProgressView()
                        .frame(width: effectiveSize, height: effectiveSize)
                }
            } else {
                symbolImage(imageURL, color: .tint)
            }
        }
        .background(Color(uiColor: .systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .task(id: imageURL) {
            await loadImageIfNeeded()
        }
    }

    private func loadImageIfNeeded() async {
        guard isWebURL, let url = URL(string: imageURL) else { return }
        uiImage = nil
        didFail = false

        let image = await ImageCache.shared.load(url)
        guard !Task.isCancelled else { return }
        if let image {
            uiImage = image
        } else {
            didFail = true
        }
    }

    @ViewBuilder
    private func applyImageModifiers(to image: Image) -> some View {
        let resized = image.resizable().aspectRatio(contentMode: .fit)
        if let size = size {
            resized.frame(width: size, height: size)
        } else if let maxSize = maxSize {
            resized.frame(maxWidth: maxSize, maxHeight: maxSize)
        } else {
            resized
        }
    }

    private func symbolImage(_ name: String, color: some ShapeStyle) -> some View {
        Image(systemName: name)
            .font(.system(size: effectiveSize * 0.5))
            .foregroundStyle(color)
            .frame(width: effectiveSize, height: effectiveSize)
    }
}

/// A pose photo filling whatever frame it's given, cropped to fit, for cards where the photo leads
struct PosePhoto: View {
    let imageURL: String
    @State private var uiImage: UIImage?

    var body: some View {
        Rectangle()
            .fill(Color(uiColor: .systemGray6))
            .overlay {
                if let uiImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: imageURL) {
                guard imageURL.hasPrefix("http"), let url = URL(string: imageURL) else { return }
                let image = await ImageCache.shared.load(url)
                withAnimation(.easeOut(duration: 0.25)) {
                    uiImage = image
                }
            }
    }
}

/// A pose's photo in a sequence's or template's list of poses, the same size while editing as when looking at it,
/// and about as wide as on Explore's cards
struct SequencePosePhoto: View {
    static let size = CGSize(width: 140, height: 79)

    let pose: Pose?
    var mirrored = false

    var body: some View {
        Group {
            if let pose, !pose.imageURL.isEmpty {
                PosePhoto(imageURL: pose.imageURL)
                    .scaleEffect(x: mirrored ? -1 : 1)
            } else {
                Image(systemName: "figure.yoga")
                    .font(.title2)
                    .foregroundStyle(Color.yogaPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.yogaPrimary.opacity(0.1))
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

#Preview {
    VStack(spacing: 20) {
        PoseImageView(imageURL: "figure.yoga", size: 100)
        PoseImageView(imageURL: "https://example.com/image.jpg", size: 100)
    }
}
