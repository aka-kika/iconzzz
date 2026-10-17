import AppKit
import SwiftUI

/// An image file on disk, decoded once and kept in memory. The grid redraws
/// every tile whenever the selection changes; without the cache each redraw
/// read and decoded every visible PNG again — about 75 ms a click.
struct LocalFileImage: View {
    let url: URL
    let revision: String

    var body: some View {
        Group {
            if let image = ImageCache.image(at: url, revision: revision) {
                Image(nsImage: image)
                    .resizable()
            } else {
                Image(systemName: "photo")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
            }
        }
        .id(revision)
    }
}

/// Decoded images by file and revision. A new revision is a new entry, so a
/// saved icon shows its new pixels; old entries age out.
enum ImageCache {
    // NSCache is thread-safe; the compiler cannot see that.
    nonisolated(unsafe) private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 400 * 1024 * 1024
        return cache
    }()

    static func image(at url: URL, revision: String) -> NSImage? {
        let key = "\(url.path)|\(revision)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let data = try? Data(contentsOf: url), let image = NSImage(data: data) else { return nil }
        let pixels = image.representations.first.map { $0.pixelsWide * $0.pixelsHigh } ?? 0
        cache.setObject(image, forKey: key, cost: max(pixels * 4, data.count))
        return image
    }
}
