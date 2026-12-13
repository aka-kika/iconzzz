import Foundation

/// Remove Background (Kika, 13 Dec: "nothing complicated, fast and simple"),
/// with Photka's cutter, on the device.
///
/// The cut is a draft, as Start Over from Imported Original is: the preview
/// shows it at once, Save makes it the icon's original, Undo (or selecting
/// another icon) drops it. The imported file in `done/` is never touched, so
/// Start Over from Imported Original always brings the old picture back.
extension IconLibraryStore {
    /// Where cut pictures wait for Save: the app's own cache, never the
    /// library. Save copies one into `originals/`.
    static var cutoutFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.akakika.iconzzz/cutouts", isDirectory: true)
    }

    var canRemoveBackground: Bool {
        guard let item = selectedItem, selectedIDs.count <= 1 else { return false }
        return !item.hasComposerDocument && !isRemovingBackground
    }

    func removeBackgroundFromSelected() async {
        guard canRemoveBackground, let item = selectedItem else { return }
        let source = cropSourceURL(for: item)
        let earlierSource = cropDraftSource
        let earlierCrop = cropSettings
        isRemovingBackground = true
        statusText = "Removing the background…"
        defer { isRemovingBackground = false }
        do {
            let cut = try await Task.detached(priority: .userInitiated) {
                try await Cutter.cutout(source)
            }.value
            // Another icon was picked meanwhile: its draft is not this one's.
            guard selectedID == item.id else { return }
            let url = try Self.keepCutout(cut.png, for: item.id)
            cropDraftSource = url
            // A cut cropped to a window or card shape is a new frame: the old
            // zoom and offsets would not fit it.
            if cut.frame != CGRect(x: 0, y: 0, width: 1, height: 1) {
                cropSettings = .default
            }
            let id = item.id
            registerUndo { [weak self] in
                guard let self, self.selectedID == id else { return false }
                self.cropDraftSource = earlierSource
                self.cropSettings = earlierCrop
                self.statusText = "Background back"
                return true
            }
            statusText = "Background removed. Save to keep it."
        } catch is CancellationError {
            statusText = ""
        } catch {
            statusText = "Nothing to cut out: no clear subject in this picture."
        }
    }

    /// Writes the cut into the cache folder, clearing cuts older than a day.
    private static func keepCutout(_ png: Data, for id: String) throws -> URL {
        let folder = cutoutFolder
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let dayAgo = Date().addingTimeInterval(-86_400)
        for old in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            let date = (try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let date, date < dayAgo { try? files.removeItem(at: old) }
        }
        let url = folder.appendingPathComponent("\(id)-\(UUID().uuidString.prefix(8)).png")
        try png.write(to: url, options: .atomic)
        return url
    }
}
