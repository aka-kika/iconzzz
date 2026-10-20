import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, 8cf4 and 6f4c: a library whose metadata file or whole
/// folder has gone missing is never saved over or set up again.
@MainActor
@Suite(.serialized)
struct MissingLibraryTests {

    @Test func missingMetadataWithIconsBlocksEverySave() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Blue Leaf")
        // No icons.meta.json, but the gallery has an icon.

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()

        #expect(store.items.isEmpty)
        #expect(store.statusText.contains("icons.meta.json could not be found"))
        #expect(throws: IconLibraryStore.MetadataError.self) { try store.saveMetadata(.empty) }
        #expect(!library.exists("icons.meta.json"))

        await store.importImages(from: [library.url("originals/Blue Leaf.png")])
        #expect(!library.exists("icons.meta.json"))
        #expect(store.statusText.contains("could not be found"))
    }

    @Test func metadataThatComesBackIsReadAgain() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Blue Leaf")

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        #expect(store.items.isEmpty)

        var metadata = IconMetadata.empty
        metadata.names["Blue Leaf"] = "Blue Leaf"
        metadata.used["Blue Leaf"] = true
        try library.writeMetadata(metadata)
        await store.reload()

        #expect(store.items.map(\.id) == ["Blue Leaf"])
        #expect(store.items.first?.isUsed == true)
        try store.saveMetadata(store.metadata)
    }

    @Test func newEmptyLibraryStillStartsWithoutAFile() async throws {
        let library = try TestLibrary()
        defer { library.remove() }

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()

        #expect(store.statusText.isEmpty)
        try store.saveMetadata(store.metadata)
        #expect(library.exists("icons.meta.json"))
    }

    @Test func missingSavedFolderIsNotSetUp() async throws {
        let gone = FileManager.default.temporaryDirectory
            .appendingPathComponent("iconzzz-tests-gone-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: gone) }

        let store = IconLibraryStore(rootURL: gone, mustExist: true)
        #expect(store.libraryFolderMissing)
        #expect(store.isShowingMissingLibrary)
        #expect(!FileManager.default.fileExists(atPath: gone.path))

        await store.reload()
        #expect(store.statusText.contains("Library folder not found"))
        #expect(throws: IconLibraryStore.MetadataError.self) { try store.saveMetadata(.empty) }

        let picture = FileManager.default.temporaryDirectory.appendingPathComponent("iconzzz-tests-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: picture) }
        try TestLibrary.writePNG(color: .systemBlue, size: 8, to: picture)
        await store.importImages(from: [picture])
        #expect(!FileManager.default.fileExists(atPath: gone.path))
    }

    @Test func folderThatComesBackOpens() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Blue Leaf")
        var metadata = IconMetadata.empty
        metadata.names["Blue Leaf"] = "Blue Leaf"
        try library.writeMetadata(metadata)

        // Unplugged: the folder is not there when the app starts.
        let unplugged = library.root.deletingLastPathComponent()
            .appendingPathComponent("unplugged-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.moveItem(at: library.root, to: unplugged)
        let store = IconLibraryStore(rootURL: library.root, mustExist: true)
        await store.reload()
        #expect(store.items.isEmpty)

        // Plugged back in.
        try FileManager.default.moveItem(at: unplugged, to: library.root)
        await store.retryMissingLibrary()
        #expect(!store.libraryFolderMissing)
        #expect(!store.isShowingMissingLibrary)
        #expect(store.items.map(\.id) == ["Blue Leaf"])
    }
}
