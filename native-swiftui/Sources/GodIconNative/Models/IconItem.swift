import Foundation

struct IconItem: Identifiable, Hashable {
    let id: String
    var displayName: String
    var imageURL: URL
    var imageRevision: String
    var outputFolderURL: URL
    var sourceFile: String?
    var isUsed: Bool
    var modifiedAt: Date
    /// The dark rendition, when this icon is driven by an Icon Composer
    /// document. `nil` for ordinary cropped icons, which look the same in both
    /// appearances.
    var darkImageURL: URL?
    /// The `.icon` document backing this icon, when it has one.
    var composerDocumentURL: URL?
    /// The uncropped picture this icon is cropped from, in `originals/`. `nil`
    /// for an icon not saved since non-destructive crop arrived; its gallery
    /// image becomes its original on the next save.
    var originalURL: URL?

    var hasComposerDocument: Bool { composerDocumentURL != nil }

    /// The image to show for the given appearance.
    func imageURL(forDarkAppearance isDark: Bool) -> URL {
        isDark ? (darkImageURL ?? imageURL) : imageURL
    }

    /// A smaller size from the icon set for the grid — 256 or 512 px instead
    /// of 1024, so tiles decode fast and take a quarter of the memory. Falls
    /// back to the full image when the set does not have it.
    func gridImageURL(pixels: CGFloat, isDark: Bool) -> URL {
        let size = pixels <= 256 ? 256 : 512
        let suffix = isDark && darkImageURL != nil ? "_dark" : ""
        let candidate = outputFolderURL.appendingPathComponent("\(id)_\(size)\(suffix).png")
        return GridImageExists.check(candidate) ? candidate : imageURL(forDarkAppearance: isDark)
    }
}

/// Whether an icon set file is there, asked once per path between reloads
/// instead of a disk check every time a tile draws.
enum GridImageExists {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: Bool] = [:]

    static func check(_ url: URL) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let answer = known[url.path] { return answer }
        let answer = FileManager.default.fileExists(atPath: url.path)
        known[url.path] = answer
        return answer
    }

    /// Called on every reload: files may have come or gone.
    static func forget() {
        lock.lock(); defer { lock.unlock() }
        known.removeAll()
    }
}
