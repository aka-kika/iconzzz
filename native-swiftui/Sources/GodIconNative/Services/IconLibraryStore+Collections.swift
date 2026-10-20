import Foundation

/// Sidebar collections. Every change saves `icons.meta.json` (so the backups
/// and checkpoints cover collections too) and can be undone with Edit › Undo.
extension IconLibraryStore {
    var collections: [IconCollection] { metadata.collections }

    var currentCollection: IconCollection? {
        guard let id = selection.collectionID else { return nil }
        return metadata.collections.first { $0.id == id }
    }

    /// How many icons each library view shows, for the sidebar badges. From
    /// the items already in memory; nothing is read from disk.
    func count(for filter: LibraryFilter) -> Int {
        switch filter {
        case .all: items.count
        case .active: items.reduce(0) { $0 + ($1.isUsed ? 0 : 1) }
        case .used: items.reduce(0) { $0 + ($1.isUsed ? 1 : 0) }
        case .collection(let id): collectionItems(id).count
        }
    }

    /// A collection's icons in its own order, skipping ids with no icon.
    func collectionItems(_ id: String) -> [IconItem] {
        guard let collection = metadata.collections.first(where: { $0.id == id }) else { return [] }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return collection.iconIDs.compactMap { byID[$0] }
    }

    /// Selected icons in grid order, so a drop keeps the order you see.
    /// Icons a search or the colour filter hides are left out: an action on
    /// the selection only touches what is on screen.
    var orderedSelectedIDs: [String] {
        visibleItems.map(\.id).filter { selectedIDs.contains($0) }
    }

    @discardableResult
    func newCollection(named name: String? = nil, with iconIDs: [String] = []) -> IconCollection {
        let collection = IconCollection(name: name ?? uniqueCollectionName("New Collection"), iconIDs: uniqued(iconIDs))
        changeCollections("Created \u{201C}\(collection.name)\u{201D}") { $0.append(collection) }
        return collection
    }

    func renameCollection(_ id: String, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = metadata.collections.firstIndex(where: { $0.id == id }),
              metadata.collections[index].name != clean else { return }
        changeCollections("Renamed to \u{201C}\(clean)\u{201D}") { $0[index].name = clean }
    }

    func deleteCollection(_ id: String) {
        guard let collection = metadata.collections.first(where: { $0.id == id }) else { return }
        if selection == .collection(id) { selection = .active }
        changeCollections("Deleted \u{201C}\(collection.name)\u{201D} — its icons are untouched") {
            $0.removeAll { $0.id == id }
        }
    }

    func moveCollections(from source: IndexSet, to destination: Int) {
        changeCollections(nil) { $0.move(fromOffsets: source, toOffset: destination) }
    }

    func addIcons(_ iconIDs: [String], to collectionID: String) {
        guard let index = metadata.collections.firstIndex(where: { $0.id == collectionID }) else { return }
        let existing = Set(metadata.collections[index].iconIDs)
        let known = Set(items.map(\.id))
        let new = uniqued(iconIDs).filter { !existing.contains($0) && known.contains($0) }
        let name = metadata.collections[index].name
        guard !new.isEmpty else {
            statusText = "Already in \u{201C}\(name)\u{201D}"
            return
        }
        changeCollections(new.count == 1 ? "Added to \u{201C}\(name)\u{201D}" : "Added \(new.count) icons to \u{201C}\(name)\u{201D}") {
            $0[index].iconIDs.append(contentsOf: new)
        }
    }

    /// Takes icons out of a collection. They stay in the library.
    func removeIcons(_ iconIDs: [String], from collectionID: String) {
        guard let index = metadata.collections.firstIndex(where: { $0.id == collectionID }) else { return }
        let gone = Set(iconIDs)
        let name = metadata.collections[index].name
        guard metadata.collections[index].iconIDs.contains(where: gone.contains) else { return }
        changeCollections(gone.count == 1 ? "Removed from \u{201C}\(name)\u{201D}" : "Removed \(gone.count) icons from \u{201C}\(name)\u{201D}") {
            $0[index].iconIDs.removeAll(where: gone.contains)
        }
        selectedIDs.subtract(gone)
        if let selectedID, gone.contains(selectedID) {
            if let first = visibleItems.first {
                select(first)
            } else {
                self.selectedID = nil
                selectedIDs = []
            }
        }
    }

    /// Removes the selected icons from the collection on screen.
    func removeSelectionFromCurrentCollection() {
        guard let collection = currentCollection else { return }
        removeIcons(orderedSelectedIDs, from: collection.id)
    }

    /// One change to the collections: applied, saved, and undoable as a
    /// whole by putting the previous list back.
    private func changeCollections(_ message: String?, _ change: (inout [IconCollection]) -> Void) {
        let previous = metadata.collections
        change(&metadata.collections)
        do {
            try saveMetadata(metadata)
        } catch {
            metadata.collections = previous
            statusText = "Could not save collections: \(error.localizedDescription)"
            return
        }
        if let message { statusText = message }
        registerUndo { [weak self] in
            guard let self else { return false }
            let current = self.metadata.collections
            self.metadata.collections = previous
            do {
                try self.saveMetadata(self.metadata)
            } catch {
                // The window keeps showing what is on disk.
                self.metadata.collections = current
                self.statusText = "Can't undo: \(error.localizedDescription)"
                return false
            }
            if let id = self.selection.collectionID, !previous.contains(where: { $0.id == id }) {
                self.selection = .active
            }
            return true
        }
    }

    // MARK: - Keeping ids in step with renames and trash

    /// A rename moves an icon to a new id; every collection follows it.
    func rekeyCollections(from oldID: String, to newID: String) {
        for index in metadata.collections.indices {
            metadata.collections[index].iconIDs = uniqued(
                metadata.collections[index].iconIDs.map { $0 == oldID ? newID : $0 }
            )
        }
    }

    /// Where an icon sat, so a trash can be undone exactly.
    func collectionMemberships(of iconID: String) -> [(collectionID: String, index: Int)] {
        metadata.collections.compactMap { collection in
            collection.iconIDs.firstIndex(of: iconID).map { (collection.id, $0) }
        }
    }

    func removeFromAllCollections(_ iconID: String) {
        for index in metadata.collections.indices {
            metadata.collections[index].iconIDs.removeAll { $0 == iconID }
        }
    }

    func restoreMemberships(of iconID: String, _ memberships: [(collectionID: String, index: Int)]) {
        for membership in memberships {
            guard let index = metadata.collections.firstIndex(where: { $0.id == membership.collectionID }),
                  !metadata.collections[index].iconIDs.contains(iconID) else { continue }
            let at = min(membership.index, metadata.collections[index].iconIDs.count)
            metadata.collections[index].iconIDs.insert(iconID, at: at)
        }
    }

    func uniqueCollectionName(_ base: String) -> String {
        let names = Set(metadata.collections.map(\.name))
        guard names.contains(base) else { return base }
        var number = 2
        while names.contains("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }

    private func uniqued(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }
}
