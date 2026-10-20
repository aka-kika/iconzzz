import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, the quick wins and can-wait items in the store.
@MainActor
@Suite(.serialized)
struct StoreQuickWinTests {

    private func makeLibrary(_ names: [String]) async throws -> (TestLibrary, IconLibraryStore) {
        let library = try TestLibrary()
        var metadata = IconMetadata.empty
        for name in names {
            try library.addIcon(name)
            metadata.names[name] = name
        }
        try library.writeMetadata(metadata)
        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        store.selection = .all
        return (library, store)
    }

    // 305f: Undo says "Undone" only when it worked.
    @Test func failedUndoDoesNotSayUndone() async throws {
        let (library, store) = try await makeLibrary(["Leaf"])
        defer { library.remove() }
        let item = try #require(store.items.first)
        await store.toggleUsed(item)
        #expect(store.canUndo)

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: library.root.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: library.root.path) }
        await store.undo()

        #expect(store.statusText != "Undone")
        #expect(try library.readMetadata().used["Leaf"] == true)
    }

    // 305f: an import that brought nothing in keeps the older undo.
    @Test func failedImportKeepsUndo() async throws {
        let (library, store) = try await makeLibrary(["Leaf"])
        defer { library.remove() }
        await store.toggleUsed(try #require(store.items.first))
        #expect(store.canUndo)

        let broken = library.url("broken.png")
        try Data("not a picture".utf8).write(to: broken)
        await store.importImages(from: [broken])

        #expect(store.canUndo)
        await store.undo()
        #expect(store.statusText == "Undone")
        #expect(try library.readMetadata().used["Leaf"] == false)
    }

    // 2bea: a search that hides the selected icon takes it out of the selection.
    @Test func searchMovesSelectionOffHiddenIcons() async throws {
        let (library, store) = try await makeLibrary(["Red Leaf", "Blue Moon"])
        defer { library.remove() }
        let leaf = try #require(store.items.first { $0.id == "Red Leaf" })
        store.select(leaf)

        store.searchText = "moon"
        #expect(store.selectedID == "Blue Moon")
        #expect(store.selectedIDs == ["Blue Moon"])

        store.searchText = "nothing matches"
        #expect(store.selectedID == nil)
        #expect(store.selectedItem == nil)
    }

    // 42eb: no safety copy, no trash.
    @Test func trashStopsWithoutASafetyCopy() async throws {
        let (library, store) = try await makeLibrary(["Leaf"])
        defer { library.remove() }
        let item = try #require(store.items.first)
        let backups = library.url("backups/metadata")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: backups.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: backups.path) }

        await store.moveIconToTrash(item)

        #expect(store.statusText.hasPrefix("Trash stopped"))
        #expect(library.exists("collection/Leaf_1024.png"))
        #expect(library.exists("output/Leaf/Leaf_16.png"))
    }

    // 9834: a naming run that renamed nothing leaves no undo behind.
    @Test func emptyRenameRunClearsUndo() async throws {
        let (library, store) = try await makeLibrary(["Leaf"])
        defer { library.remove() }
        await store.toggleUsed(try #require(store.items.first))
        #expect(store.canUndo)
        store.registerRenameUndo([])
        #expect(!store.canUndo)
    }

    // ed4c: a damaged icons.meta.json offers the newest backup, and keeps the damaged file.
    @Test func damagedMetadataOffersTheNewestBackup() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf")
        var metadata = IconMetadata.empty
        metadata.names["Leaf"] = "Leaf"
        metadata.used["Leaf"] = true
        try library.writeMetadata(metadata)
        let backups = MetadataBackups(rootURL: library.root, metadataURL: library.metadataURL)
        try backups.checkpoint("before test")
        try Data("{ not json".utf8).write(to: library.metadataURL)

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        let offer = try #require(store.restoreOffer)
        #expect(!offer.fileMissing)
        #expect(store.items.isEmpty)

        await store.restoreMetadata(from: offer)
        store.selection = .all
        #expect(store.items.map(\.id) == ["Leaf"])
        #expect(store.metadata.used["Leaf"] == true)
        let kept = try FileManager.default.contentsOfDirectory(atPath: library.url("backups/metadata").path)
        #expect(kept.contains { $0.hasPrefix("damaged.icons.meta.") })
        // The damaged copy is not taken for a backup.
        #expect(backups.newestReadable()?.url.lastPathComponent.hasPrefix("icons.meta.") == true)
    }

    // ed4c: a missing file offers it too; nothing is offered without a backup.
    @Test func missingMetadataOffersBackupOnlyWhenThereIsOne() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf")
        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        #expect(store.restoreOffer == nil)

        var metadata = IconMetadata.empty
        metadata.names["Leaf"] = "Leaf"
        try library.writeMetadata(metadata)
        try MetadataBackups(rootURL: library.root, metadataURL: library.metadataURL).checkpoint("before test")
        try FileManager.default.removeItem(at: library.metadataURL)
        let second = IconLibraryStore(rootURL: library.root)
        await second.reload()
        #expect(second.restoreOffer?.fileMissing == true)
    }

    // 5596: a .DS_Store inside an .icon package is not a save.
    @Test func hiddenFilesInADocumentAreNotASave() throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf")
        let service = IconComposerService()
        let documents = library.url("icon-composer")
        try service.makeDocument(for: "Leaf", artwork: library.url("originals/Leaf.png"), in: documents)
        service.markAsRendered(name: "Leaf", documentsURL: documents, outputURL: library.url("output"))
        #expect(!service.documentIsNewerThanRenders(name: "Leaf", documentsURL: documents, outputURL: library.url("output")))

        try Data().write(to: documents.appendingPathComponent("Leaf.icon/.DS_Store"))
        #expect(!service.documentIsNewerThanRenders(name: "Leaf", documentsURL: documents, outputURL: library.url("output")))

        try Data("{}".utf8).write(to: documents.appendingPathComponent("Leaf.icon/icon.json"))
        #expect(service.documentIsNewerThanRenders(name: "Leaf", documentsURL: documents, outputURL: library.url("output")))
    }
}
