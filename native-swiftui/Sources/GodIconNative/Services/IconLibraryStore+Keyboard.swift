import AppKit

/// What the keyboard and the Edit menu do to the library itself — moving the
/// selection, copying and pasting icons and colours.
extension IconLibraryStore {
    /// Arrow keys: one step left or right, a row up or down. Nothing selected
    /// yet starts at the first icon.
    func moveSelection(by offset: Int) {
        let items = visibleItems
        guard !items.isEmpty else { return }
        guard let current = items.firstIndex(where: { $0.id == selectedID }) else {
            select(items[0])
            return
        }
        let target = current + offset
        guard items.indices.contains(target) else { return }
        select(items[target])
    }

    /// Shift-arrows: grow or shrink the range from the anchor, as in Finder.
    func extendSelection(by offset: Int) {
        let items = visibleItems
        guard !items.isEmpty else { return }
        guard let current = items.firstIndex(where: { $0.id == selectedID }) else {
            select(items[0])
            return
        }
        let target = current + offset
        guard items.indices.contains(target) else { return }
        select(items[target], modifiers: .shift)
    }

    func selectAllVisible() {
        let items = visibleItems
        guard !items.isEmpty else { return }
        keepsEmptySelection = false
        selectedIDs = Set(items.map(\.id))
        if selectedID == nil || !selectedIDs.contains(selectedID ?? "") {
            selectedID = items.first?.id
        }
        selectionAnchorID = selectionAnchorID ?? selectedID
        syncCropDraft(resetCrop: false)
    }

    /// ⌘C: the selected icons as PNG and as files, so they paste as a picture
    /// into Figma or Keynote and as a file into Finder.
    func copySelectedIcons() {
        let isDark = LookSwitcher.isDarkNow
        let items = selectedItems.isEmpty ? [selectedItem].compactMap { $0 } : selectedItems
        let pasteboardItems: [NSPasteboardItem] = items.compactMap { item in
            let url = item.imageURL(forDarkAppearance: isDark)
            guard let data = try? Data(contentsOf: url) else { return nil }
            let entry = NSPasteboardItem()
            entry.setData(data, forType: .png)
            entry.setString(url.absoluteString, forType: .fileURL)
            return entry
        }
        guard !pasteboardItems.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(pasteboardItems)
        statusText = pasteboardItems.count == 1 ? "Copied \(items[0].displayName)" : "Copied \(pasteboardItems.count) icons"
    }

    /// ⌘V: image files or a picture on the clipboard are imported, like a drop.
    func pasteImages() async {
        let pasteboard = NSPasteboard.general
        let imageTypes = ["png", "jpg", "jpeg", "webp", "heic", "tiff", "tif"]
        let files = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
            .filter { imageTypes.contains($0.pathExtension.lowercased()) }
        if !files.isEmpty {
            await importImages(from: files)
            return
        }
        guard let image = NSImage(pasteboard: pasteboard),
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            statusText = "Nothing to paste — copy an image or image files first"
            return
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("iconzzz-paste-\(UUID().uuidString)", isDirectory: true)
        let url = folder.appendingPathComponent("Pasted Image.png")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: url)
            await importImages(from: [url])
        } catch {
            statusText = "Could not paste: \(error.localizedDescription)"
        }
    }

    /// The icon's colours as hex codes, one per line, biggest first.
    func copyColors(of item: IconItem) {
        let swatches = ColorIndex.distinct(colorProfiles[item.id] ?? [])
        guard !swatches.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(swatches.map(\.hex).joined(separator: "\n"), forType: .string)
        statusText = "Copied \(swatches.count) colours"
    }
}
