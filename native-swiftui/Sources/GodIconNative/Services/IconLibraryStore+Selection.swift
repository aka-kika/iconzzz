import AppKit

/// Many icons at once: the box drawn over the grid, a click on empty space,
/// and the actions the inspector and menus offer for a whole selection.
extension IconLibraryStore {
    /// A click on empty grid space: nothing selected, as in Finder. It stays
    /// empty through reloads and filter changes until she picks an icon.
    func clearSelection() {
        guard selectedID != nil || !selectedIDs.isEmpty else { return }
        selectedID = nil
        selectedIDs = []
        selectionAnchorID = nil
        keepsEmptySelection = true
        syncCropDraft(resetCrop: true)
    }

    /// The selection a box over the grid makes. The inspector keeps its icon
    /// when that icon is still inside; otherwise the first one in grid order
    /// takes it.
    func setSelection(_ ids: Set<String>) {
        let ordered = visibleItems.map(\.id).filter(ids.contains)
        guard let first = ordered.first else {
            clearSelection()
            return
        }
        keepsEmptySelection = false
        let primary = selectedID.flatMap { ids.contains($0) ? $0 : nil } ?? first
        let changed = primary != selectedID
        selectedIDs = Set(ordered)
        selectedID = primary
        if selectionAnchorID == nil || !ids.contains(selectionAnchorID ?? "") {
            selectionAnchorID = first
        }
        if changed { syncCropDraft(resetCrop: true) }
    }

    /// True when every one of these icons is marked used.
    func allUsed(_ items: [IconItem]) -> Bool {
        !items.isEmpty && items.allSatisfy(\.isUsed)
    }

    /// Marks icons used (or active again) as one change, with one undo.
    func setUsed(_ items: [IconItem], to used: Bool) async {
        let ids = items.map(\.id)
        guard !ids.isEmpty else { return }
        let previous = Dictionary(uniqueKeysWithValues: items.map { ($0.id, metadata.used[$0.id]) })
        for id in ids { metadata.used[id] = used }
        let primary = selectedID ?? ids[0]
        guard await persistAndReload(selecting: primary) else {
            for (id, value) in previous { metadata.used[id] = value }
            return
        }
        // persistAndReload keeps just one icon; the rest still on screen stay.
        let stillShown = Set(visibleItems.map(\.id))
        selectedIDs.formUnion(ids.filter(stillShown.contains))
        if ids.count > 1 {
            statusText = used ? "Marked \(ids.count) icons used" : "Marked \(ids.count) icons active"
        }
        registerUndo { [weak self] in
            guard let self else { return false }
            for (id, value) in previous { self.metadata.used[id] = value }
            return await self.persistAndReload(selecting: primary)
        }
    }

    /// Show in Finder for one icon or many: Finder selects each one's folder.
    func reveal(_ items: [IconItem]) {
        guard items.count > 1 else {
            if let item = items.first { reveal(item) }
            return
        }
        let urls = items.map(\.outputFolderURL).filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
