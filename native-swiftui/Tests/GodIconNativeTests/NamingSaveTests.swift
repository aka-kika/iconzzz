import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, f2fe: a naming run never leaves files under a new name
/// while icons.meta.json still has the old one.
@MainActor
@Suite(.serialized)
struct NamingSaveTests {

    private func makeLibrary(_ name: String) async throws -> (TestLibrary, IconLibraryStore) {
        let library = try TestLibrary()
        try library.addIcon(name)
        var metadata = IconMetadata.empty
        metadata.names[name] = name
        metadata.used[name] = true
        metadata.crops[name] = CropSettings(zoom: 1.2, offsetX: 0, offsetY: 0, roundness: 0.2)
        try library.writeMetadata(metadata)
        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        return (library, store)
    }

    @Test func renameIsSavedAtOnce() async throws {
        let (library, store) = try await makeLibrary("IMG_1234")
        defer { library.remove() }

        let newID = try store.renameAndSave("IMG_1234", to: "Red Square")

        #expect(newID == "Red Square")
        #expect(library.exists("collection/Red Square_1024.png"))
        let onDisk = try library.readMetadata()
        #expect(onDisk.names["Red Square"] == "Red Square")
        #expect(onDisk.used["Red Square"] == true)
        #expect(onDisk.crops["Red Square"]?.zoom == 1.2)
        #expect(onDisk.names["IMG_1234"] == nil)
    }

    @Test func failedSavePutsTheFilesBack() async throws {
        let (library, store) = try await makeLibrary("IMG_1234")
        defer { library.remove() }

        // The folder cannot be written: the files can move inside their own
        // folders, but icons.meta.json cannot be saved.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: library.root.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: library.root.path) }

        #expect(throws: IconLibraryStore.NamingSaveFailure.self) {
            try store.renameAndSave("IMG_1234", to: "Red Square")
        }

        #expect(library.exists("collection/IMG_1234_1024.png"))
        #expect(library.exists("output/IMG_1234/IMG_1234_512.png"))
        #expect(library.exists("originals/IMG_1234.png"))
        #expect(!library.exists("collection/Red Square_1024.png"))
        #expect(store.metadata.names["IMG_1234"] == "IMG_1234")
        #expect(store.metadata.crops["IMG_1234"]?.zoom == 1.2)
        #expect(store.metadata.aliases["IMG_1234"] == nil)
        let onDisk = try library.readMetadata()
        #expect(onDisk.names["IMG_1234"] == "IMG_1234")
    }
}
