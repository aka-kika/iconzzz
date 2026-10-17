import Foundation

struct IconItem: Identifiable, Hashable {
    let id: String
    var displayName: String
    var fileName: String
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
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : imageURL(forDarkAppearance: isDark)
    }
}
