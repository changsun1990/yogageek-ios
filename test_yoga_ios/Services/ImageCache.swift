//
//  ImageCache.swift
//  test_yoga_ios
//

import UIKit

actor ImageCache {
    static let shared = ImageCache()

    private let cache = NSCache<NSString, UIImage>()

    func image(for url: URL) -> UIImage? {
        cache.object(forKey: url.absoluteString as NSString)
    }

    func insert(_ image: UIImage, for url: URL) {
        cache.setObject(image, forKey: url.absoluteString as NSString)
    }

    /// The cached image, or else downloads and caches it. Grid views start many of these at once, and the default
    /// AsyncImage has no cache and never retries, so a transient failure under that load would get stuck on the
    /// fallback icon forever; this retries a couple of times before giving up with nil.
    func load(_ url: URL) async -> UIImage? {
        if let cached = image(for: url) {
            return cached
        }
        let maxAttempts = 3
        for attempt in 0..<maxAttempts {
            if Task.isCancelled { return nil }
            if let (data, _) = try? await URLSession.shared.data(from: url), let image = UIImage(data: data) {
                insert(image, for: url)
                return image
            }
            if attempt < maxAttempts - 1 {
                try? await Task.sleep(for: .milliseconds(400 * (attempt + 1)))
            }
        }
        return nil
    }
}
