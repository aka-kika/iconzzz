import Foundation
import Testing
@testable import GodIconNative

/// Tags in the library (0.9.0): added by hand to one icon or many, taken off,
/// carried through Trash and Undo, and found by search. A throwaway library;
/// no Apple Intelligence needed.
@MainActor
@Suite(.serialized)
struct TagStoreTests {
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

    @Test func handTagsMakeSearchUsefulWithoutAppleIntelligence() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon", "Coral Star"])
        defer { library.remove() }
        store.addTag("bunny, Client", to: ["Hop Notes", "Coral Star"])
        #expect(try library.readMetadata().tags["Hop Notes"]?.own == ["bunny", "client"])
        store.searchText = "icon with a rabbit"
        #expect(store.visibleItems.map(\.id).sorted() == ["Coral Star", "Hop Notes"])
        store.searchText = "client"
        #expect(store.visibleItems.count == 2)
    }

    @Test func removingATagSticksAndUndoBringsItBack() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes"])
        defer { library.remove() }
        store.addTag("bunny", to: ["Hop Notes"])
        store.removeTag("bunny", from: ["Hop Notes"])
        #expect(store.tags(for: "Hop Notes").own.isEmpty)
        #expect(store.tags(for: "Hop Notes").removed == ["bunny"])
        await store.undo()
        #expect(store.tags(for: "Hop Notes").own == ["bunny"])
        #expect(try library.readMetadata().tags["Hop Notes"]?.own == ["bunny"])
    }

    @Test func tagsComeBackWithATrashedIcon() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon"])
        defer { library.remove() }
        store.addTag("bunny", to: ["Hop Notes"])
        await store.moveIconsToTrash(store.items.filter { $0.id == "Hop Notes" })
        #expect(store.metadata.tags["Hop Notes"] == nil)
        await store.undo()
        #expect(store.tags(for: "Hop Notes").own == ["bunny"])
    }

    @Test func untaggedMeansNoRunHasLooked() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon"])
        defer { library.remove() }
        store.addTag("bunny", to: ["Hop Notes"]) // hers: still untagged by a run
        #expect(store.untaggedCount == 2)
        var looked = IconTags()
        looked.setAI(subject: [], style: [], shape: [])
        store.metadata.tags["Blue Moon"] = looked
        #expect(store.untaggedCount == 1)
    }

    @Test func anExactNameComesFirstInTheGrid() async throws {
        let (library, store) = try await makeLibrary(["Moon Garden", "Garden", "Blue Moon"])
        defer { library.remove() }
        store.searchText = "garden"
        #expect(store.visibleItems.map(\.id) == ["Garden", "Moon Garden"]) // exact name first
    }
}
