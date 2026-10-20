import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, 1de2: a Move to Trash that fails halfway puts back what it
/// already moved, and the icon stays in the library as it was.
@MainActor
@Suite(.serialized)
struct TrashRollbackTests {

    @Test func failedTrashPutsEverythingBack() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        let name = "iconzzz test trash \(UUID().uuidString.prefix(8))"
        try library.addIcon(name, extras: true)
        var metadata = IconMetadata.empty
        metadata.names[name] = name
        metadata.used[name] = true
        metadata.descriptions[name] = "a red square"
        try library.writeMetadata(metadata)

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        store.selection = .all
        let item = try #require(store.items.first { $0.id == name })

        // The original is trashed last; a locked one fails after the gallery
        // image, the set, the export and the document are already in the Trash.
        let original = library.url("originals/\(name).png")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: original.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: original.path) }

        await store.moveIconToTrash(item)

        #expect(store.statusText.hasPrefix("Trash failed, nothing was removed"))
        #expect(library.exists("collection/\(name)_1024.png"))
        #expect(library.exists("output/\(name)/\(name)_512.png"))
        #expect(library.exists("export/\(name)/AppIcon.icns"))
        #expect(library.exists("icon-composer/\(name).icon/icon.json"))
        #expect(library.exists("originals/\(name).png"))
        #expect(store.items.contains { $0.id == name })
        #expect(store.metadata.used[name] == true)
        let onDisk = try library.readMetadata()
        #expect(onDisk.descriptions[name] == "a red square")
        #expect(!store.canUndo)
    }

    @Test func failedMetadataSaveAfterTrashPutsFilesBack() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        let name = "iconzzz test trash \(UUID().uuidString.prefix(8))"
        try library.addIcon(name)
        var metadata = IconMetadata.empty
        metadata.names[name] = name
        try library.writeMetadata(metadata)

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        store.selection = .all
        let item = try #require(store.items.first { $0.id == name })

        // A library folder that cannot be written: every file can go to the
        // Trash, but icons.meta.json cannot be saved.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: library.root.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: library.root.path) }

        await store.moveIconToTrash(item)

        #expect(store.statusText.hasPrefix("Trash failed"))
        #expect(library.exists("collection/\(name)_1024.png"))
        #expect(library.exists("output/\(name)/\(name)_1024.png"))
        #expect(library.exists("originals/\(name).png"))
        #expect(store.metadata.names[name] == name)
    }
}
