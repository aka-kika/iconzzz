import Foundation

/// The uncropped picture each icon is cropped from, kept in `originals/`.
///
/// Saving renders from the original with the icon's stored crop, so a crop is
/// never baked in: it can be reopened and changed, and making the corners less
/// round works. The gallery image in `collection/` is the result, not the
/// source.
///
/// - New imports get their original straight away: a hard link to the file in
///   `done/`, so it costs no extra disk.
/// - Icons from before non-destructive crop get one the first time they are
///   saved: a copy of their current gallery image, taken before the save
///   overwrites it. That keeps what is on screen exactly as it was. What an
///   earlier destructive save cut away is not in that copy — but the imported
///   file in `done/` usually still is, and Start Over from Imported Original
///   brings it back.
extension IconLibraryStore {

    /// Every original on disk, keyed by lowercased icon id — the disk ignores
    /// case, so "Foo.png" is the original of "foo". One listing per reload.
    func loadOriginals() -> [String: URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: originalsURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        var result: [String: URL] = [:]
        for url in files {
            result[url.deletingPathExtension().lastPathComponent.lowercased()] = url
        }
        return result
    }

    func originalURL(forID id: String) -> URL? {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: originalsURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return files.first { $0.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(id) == .orderedSame }
    }

    /// Makes `source` the icon's original, replacing any earlier one. A hard
    /// link where possible — `done/` and `originals/` share a disk, and the
    /// imported file never changes — and a copy otherwise.
    ///
    /// The earlier original is set aside, not deleted, until the new one is in
    /// place, and put back if that fails: an original is never lost.
    @discardableResult
    func installOriginal(forID id: String, from source: URL, link: Bool) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: originalsURL, withIntermediateDirectories: true)
        var setAside: (from: URL, to: URL)?
        if let existing = originalURL(forID: id) {
            let parked = originalsURL.appendingPathComponent(".replacing-\(UUID().uuidString).\(existing.pathExtension)")
            try fm.moveItem(at: existing, to: parked)
            setAside = (existing, parked)
        }
        let ext = source.pathExtension.isEmpty ? "png" : source.pathExtension.lowercased()
        let destination = originalsURL.appendingPathComponent("\(id).\(ext)")
        do {
            if !(link && (try? fm.linkItem(at: source, to: destination)) != nil) {
                try fm.copyItem(at: source, to: destination)
            }
        } catch {
            if let setAside { try? fm.moveItem(at: setAside.to, to: setAside.from) }
            throw error
        }
        if let setAside { try? fm.removeItem(at: setAside.to) }
        return destination
    }

    /// The original to crop from, creating one for an icon that has none yet
    /// from its current gallery image. Call before a save overwrites that image.
    func ensureOriginal(forID id: String) throws -> URL {
        if let existing = originalURL(forID: id) {
            return existing
        }
        let gallery = collectionURL.appendingPathComponent("\(id)_1024.png")
        guard FileManager.default.fileExists(atPath: gallery.path) else {
            throw IconCropRenderer.RenderError.unreadableImage
        }
        return try installOriginal(forID: id, from: gallery, link: false)
    }

    /// The imported file an icon came from, if it is still in `done/`.
    func importedOriginalURL(forID id: String) -> URL? {
        guard let file = metadata.sources[id] else { return nil }
        let url = doneURL.appendingPathComponent(file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// What the crop preview shows: a draft original picked with Start Over,
    /// else the icon's original, else — for an icon never saved since
    /// non-destructive crop — its gallery image, which is what its original
    /// will be.
    func cropSourceURL(for item: IconItem) -> URL {
        if item.id == selectedID, let draft = cropDraftSource {
            return draft
        }
        return item.originalURL ?? item.imageURL
    }

    /// Starts the selected icon's crop again from the file it was imported
    /// from, full frame. A draft until Save: selecting another icon drops it.
    func startOverFromImportedOriginal() {
        guard let item = selectedItem, !item.hasComposerDocument else { return }
        guard let imported = importedOriginalURL(forID: item.id) else {
            statusText = "The imported file for this icon is no longer in done/"
            return
        }
        cropDraftSource = imported
        cropSettings = .default
        statusText = "Starting from the imported original — adjust, then Save to keep it"
    }

    var canStartOverFromImportedOriginal: Bool {
        guard let item = selectedItem, !item.hasComposerDocument else { return false }
        return importedOriginalURL(forID: item.id) != nil
    }
}
