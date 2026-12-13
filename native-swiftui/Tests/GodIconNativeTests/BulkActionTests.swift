import AppKit
import Foundation
import Testing
@testable import GodIconNative

/// Many icons at once (Runway 04e9): selecting with the mouse and keys,
/// trashing a selection as one change, marking many used, and an empty
/// selection that stays empty. Every test runs on a throwaway library.
@MainActor
@Suite(.serialized)
struct BulkActionTests {
    private func makeLibrary(_ names: [String], collection: [String]? = nil) async throws -> (TestLibrary, IconLibraryStore) {
        let library = try TestLibrary()
        var metadata = IconMetadata.empty
        for name in names {
            try library.addIcon(name)
            metadata.names[name] = name
        }
        if let collection {
            metadata.collections = [IconCollection(name: "Picks", iconIDs: collection)]
        }
        try library.writeMetadata(metadata)
        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        store.selection = .all
        return (library, store)
    }

    private let names = ["Amber Leaf", "Blue Moon", "Coral Star", "Dusk Sun", "Ember Fox"]

    @Test func shiftClickKeepsItsAnchor() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let shown = store.visibleItems
        store.select(shown[1])
        store.select(shown[3], modifiers: .shift)
        #expect(store.selectedIDs == Set(shown[1...3].map(\.id)))
        // A second Shift-click measures from the same anchor, as in Finder.
        store.select(shown[0], modifiers: .shift)
        #expect(store.selectedIDs == Set(shown[0...1].map(\.id)))
        #expect(store.selectedID == shown[0].id)
    }

    @Test func shiftArrowsGrowTheSelection() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let shown = store.visibleItems
        store.select(shown[2])
        store.extendSelection(by: 1)
        store.extendSelection(by: 1)
        #expect(store.selectedIDs == Set(shown[2...4].map(\.id)))
        store.extendSelection(by: -1)
        #expect(store.selectedIDs == Set(shown[2...3].map(\.id)))
    }

    @Test func commandClickTakesTheLastOneAwayToNothing() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let shown = store.visibleItems
        store.select(shown[0])
        store.select(shown[2], modifiers: .command)
        #expect(store.selectedIDs.count == 2)
        store.select(shown[2], modifiers: .command)
        #expect(store.selectedIDs == [shown[0].id])
        #expect(store.selectedID == shown[0].id)
    }

    @Test func boxSelectionKeepsTheInspectedIconWhenInside() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let shown = store.visibleItems
        store.select(shown[3])
        store.setSelection(Set(shown[2...4].map(\.id)))
        #expect(store.selectedID == shown[3].id)
        store.setSelection(Set(shown[0...1].map(\.id)))
        #expect(store.selectedID == shown[0].id)
        #expect(store.selectedIDs == Set(shown[0...1].map(\.id)))
    }

    @Test func clickOnEmptySpaceStaysEmptyThroughAReload() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        store.select(store.visibleItems[1])
        store.clearSelection()
        #expect(store.selectedID == nil)
        #expect(store.selectedIDs.isEmpty)
        await store.reload()
        #expect(store.selectedID == nil)
        store.searchText = "moon"
        #expect(store.selectedID == nil)
        // Picking an icon again ends it.
        store.select(try #require(store.visibleItems.first))
        #expect(store.selectedID != nil)
    }

    @Test func trashingManyIsOneChangeWithOneUndo() async throws {
        let (library, store) = try await makeLibrary(names, collection: ["Blue Moon", "Amber Leaf", "Coral Star"])
        defer { library.remove() }
        let shown = store.visibleItems
        let doomed = try ["Blue Moon", "Coral Star"].map { id in try #require(shown.first { $0.id == id }) }
        let doomedIDs = Set(doomed.map(\.id))
        let firstPlace = try #require(shown.firstIndex { doomedIDs.contains($0.id) })
        let left = shown.filter { !doomedIDs.contains($0.id) }
        let expectedNext = left[min(firstPlace, left.count - 1)].id
        store.select(doomed[0])
        store.select(doomed[1], modifiers: .command)

        await store.moveIconsToTrash(store.selectedItems)

        #expect(store.statusText == "Moved 2 icons to Trash")
        for item in doomed {
            #expect(!library.exists("collection/\(item.id)_1024.png"))
            #expect(!library.exists("output/\(item.id)"))
            #expect(!library.exists("originals/\(item.id).png"))
            #expect(!store.items.contains { $0.id == item.id })
        }
        #expect(store.items.count == 3)
        // The icon that followed them takes the selection.
        #expect(store.selectedID == expectedNext)
        #expect(store.metadata.collections[0].iconIDs == ["Amber Leaf"])

        await store.undo()

        #expect(store.statusText == "Undone")
        #expect(store.items.count == 5)
        for item in doomed {
            #expect(library.exists("collection/\(item.id)_1024.png"))
            #expect(library.exists("originals/\(item.id).png"))
        }
        #expect(store.selectedIDs == Set(doomed.map(\.id)))
        // Back in the collection in the order they sat.
        #expect(store.metadata.collections[0].iconIDs == ["Blue Moon", "Amber Leaf", "Coral Star"])
    }

    @Test func aFailedTrashOfManyPutsEveryoneBack() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let shown = store.visibleItems
        let first = shown[0], last = shown[4]
        // The second icon's original is locked: the first icon is already
        // in the Trash when it fails.
        let locked = library.url("originals/\(last.id).png")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked.path) }

        await store.moveIconsToTrash([first, last])

        #expect(store.statusText.hasPrefix("Trash failed, nothing was removed"))
        #expect(library.exists("collection/\(first.id)_1024.png"))
        #expect(library.exists("originals/\(first.id).png"))
        #expect(library.exists("collection/\(last.id)_1024.png"))
        #expect(store.items.count == 5)
        #expect(!store.canUndo)
    }

    @Test func plainDeleteAlwaysAsksEvenWithTheQuestionOff() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: IconLibraryStore.confirmsTrashKey)
        defaults.set(false, forKey: IconLibraryStore.confirmsTrashKey)
        defer { defaults.set(before, forKey: IconLibraryStore.confirmsTrashKey) }

        let pair = Array(store.visibleItems.prefix(2))
        store.requestTrash(pair, alwaysAsk: true)
        #expect(store.trashCandidates.map(\.id) == pair.map(\.id))
        #expect(store.trashConfirmationTitle == "Move 2 Icons to the Trash?")
        #expect(store.items.count == 5)
    }

    @Test func markingManyUsedIsOneUndo() async throws {
        let (library, store) = try await makeLibrary(names)
        defer { library.remove() }
        let shown = store.visibleItems
        let picked = [shown[0], shown[1], shown[2]]
        store.setSelection(Set(picked.map(\.id)))

        await store.setUsed(picked, to: true)
        #expect(picked.allSatisfy { store.metadata.used[$0.id] == true })
        #expect(store.statusText == "Marked 3 icons used")
        #expect(store.selectedIDs == Set(picked.map(\.id)))
        #expect(store.allUsed(store.selectedItems))

        await store.undo()
        #expect(picked.allSatisfy { store.metadata.used[$0.id] != true })
    }
}
