import Foundation
import Testing
@testable import GodIconNative

/// Fixes from the 0.9.0 review (DeepSeek and Muse, 2026-12-13). A throwaway
/// library; no Apple Intelligence needed.
@MainActor
@Suite(.serialized)
struct ReviewFixTests {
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

    // MARK: Urgent: a long run never takes the ⌘Z of a change made during it

    @Test func aRunDoesNotReplaceAnUndoMadeDuringIt() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon"])
        defer { library.remove() }
        store.clearUndo()
        let mark = store.undoGeneration // the run starts here
        store.addTag("bunny", to: ["Hop Notes"]) // she tags while it runs
        var runUndoRan = false
        let taken = store.registerUndo(ifUnchangedSince: mark) { runUndoRan = true; return true }
        #expect(!taken)
        await store.undo()
        #expect(!runUndoRan)
        #expect(store.tags(for: "Hop Notes").own.isEmpty) // her ⌘Z undid her tag
    }

    @Test func aRunTakesTheUndoWhenNothingElseDid() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes"])
        defer { library.remove() }
        store.clearUndo()
        let mark = store.undoGeneration
        var ran = false
        #expect(store.registerUndo(ifUnchangedSince: mark) { ran = true; return true })
        await store.undo()
        #expect(ran)
    }

    @Test func undoingARunKeepsHerOwnTagsAndRemovals() {
        var now = IconTags(own: ["client"], removed: ["round"])
        now.setAI(subject: ["rabbit"], style: ["calm"], shape: [])
        let back = now.restoringAI(from: nil)
        #expect(back.own == ["client"])
        #expect(back.removed == ["round"])
        #expect(back.aiTags.isEmpty)
        #expect(!back.looked)
    }

    @Test func aTrashedIconIsNoLongerLive() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon"])
        defer { library.remove() }
        #expect(store.isLive("Hop Notes"))
        let item = try #require(store.items.first { $0.id == "Hop Notes" })
        await store.moveIconsToTrash([item])
        #expect(!store.isLive("Hop Notes"))
        #expect(store.isLive("Blue Moon"))
    }

    // MARK: Urgent: a save never overwrites a newer file

    @Test func aSaveRefusesAFileChangedOutsideAndReadsItIn() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon"])
        defer { library.remove() }
        // A backup put back by hand while the app is open.
        var outside = try library.readMetadata()
        outside.descriptions["Blue Moon"] = "restored by hand"
        try library.writeMetadata(outside)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(30)],
                                              ofItemAtPath: store.metadataURL.path)
        #expect(store.changedOutside)
        store.addTag("bunny", to: ["Hop Notes"])
        try await Task.sleep(for: .milliseconds(200))
        let onDisk = try library.readMetadata()
        #expect(onDisk.descriptions["Blue Moon"] == "restored by hand")
        #expect(store.metadata.descriptions["Blue Moon"] == "restored by hand")
        #expect(!store.changedOutside)
        // Made again on top of the newer file, the change saves.
        store.addTag("bunny", to: ["Hop Notes"])
        #expect(try library.readMetadata().tags["Hop Notes"]?.own == ["bunny"])
        #expect(try library.readMetadata().descriptions["Blue Moon"] == "restored by hand")
    }

    // MARK: Quick win: Save with a new name rolls back when the list cannot be saved

    @Test func aFailedSaveAfterARenameMovesTheFilesBack() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes"])
        defer { library.remove() }
        let item = try #require(store.items.first)
        // The list file cannot be saved: it changed outside the app.
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(30)],
                                              ofItemAtPath: store.metadataURL.path)
        let saved = await store.saveCrop(for: item, name: "Bunny Notes", settings: .default)
        #expect(!saved)
        let gallery = try FileManager.default.contentsOfDirectory(atPath: store.collectionURL.path)
        #expect(gallery.contains("Hop Notes_1024.png"))
        #expect(!gallery.contains("Bunny Notes_1024.png"))
        #expect(try library.readMetadata().names["Bunny Notes"] == nil)
    }

    // MARK: Quick win: one bad tag entry is skipped, not fatal

    @Test func aBadTagEntryIsSkippedAndTheRestReads() throws {
        let json = #"""
        {"names": {"Hop Notes": "Hop Notes", "Blue Moon": "Blue Moon"},
         "tags": {"Hop Notes": {"own": ["bunny"]}, "Blue Moon": {"own": 42}}}
        """#
        let metadata = try JSONDecoder().decode(IconMetadata.self, from: Data(json.utf8))
        #expect(metadata.names.count == 2)
        #expect(metadata.tags["Hop Notes"]?.own == ["bunny"])
        #expect(metadata.tags["Blue Moon"] == nil)
    }

    // MARK: Quick wins: search edges

    @Test func aSignOrEmojiOnlySearchFindsNothing() {
        let search = IconSearch()
        let docs = [search.document(id: "Hop Notes", name: "Hop Notes", formerNames: [], description: nil,
                                    tags: IconTags(own: ["bunny"]), source: nil)]
        #expect(search.rank("🐰", documents: docs).isEmpty)
        #expect(search.rank("!!", documents: docs).isEmpty)
        #expect(search.rank("   ", documents: docs) == ["Hop Notes"])
    }

    @Test func aPastedPageIsCappedAt12Words() {
        let search = IconSearch()
        let page = Array(repeating: "rabbit carrot garden", count: 200).joined(separator: " ")
        #expect(search.terms(page).count <= IconSearch.maxTerms)
    }

    @Test func closeWordGroupsNeverChain() {
        var seen: [String: Int] = [:]
        for group in IconSearch.closeGroups { for word in group { seen[word, default: 0] += 1 } }
        #expect(seen.filter { $0.value > 1 }.isEmpty)
        let search = IconSearch()
        let vocabulary: Set<String> = ["sun", "cloud", "rain", "weather", "moon", "bed", "sleep", "night", "star"]
        let sun = search.closeWords(to: "sun", in: vocabulary)
        #expect(!sun.contains("cloud") && !sun.contains("rain"))
        #expect(sun.contains("weather"))
        #expect(search.closeWords(to: "weather", in: vocabulary).isSuperset(of: ["sun", "cloud", "rain"]))
        let night = search.closeWords(to: "night", in: vocabulary)
        #expect(!night.contains("sun") && !night.contains("bed"))
        #expect(night.contains("moon"))
        #expect(search.closeWords(to: "sleep", in: vocabulary).contains("night"))
    }

    // MARK: Quick win: Cmd-S with several selected does nothing

    @Test func savingWithSeveralSelectedKeepsUndoAndOrder() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon"])
        defer { library.remove() }
        store.addTag("bunny", to: ["Hop Notes"]) // something to undo
        store.selectedID = "Hop Notes"
        store.selectedIDs = ["Hop Notes", "Blue Moon"]
        let before = try FileManager.default.attributesOfItem(
            atPath: store.collectionURL.appendingPathComponent("Hop Notes_1024.png").path)[.modificationDate] as? Date
        #expect(await store.saveSelectedCrop() == false)
        #expect(store.canUndo)
        let after = try FileManager.default.attributesOfItem(
            atPath: store.collectionURL.appendingPathComponent("Hop Notes_1024.png").path)[.modificationDate] as? Date
        #expect(before == after)
    }

    // MARK: Quick wins: speed caches follow every change

    @Test func theCachedGridListFollowsEveryInput() async throws {
        let (library, store) = try await makeLibrary(["Hop Notes", "Blue Moon", "Coral Star"])
        defer { library.remove() }
        #expect(store.visibleItems.count == 3)
        store.searchText = "moon"
        #expect(store.visibleItems.map(\.id) == ["Blue Moon"])
        // The same query again after a tag change: the ranking is made anew.
        store.addTag("moon", to: ["Coral Star"])
        #expect(Set(store.visibleItems.map(\.id)) == ["Blue Moon", "Coral Star"])
        store.searchText = ""
        let collection = store.newCollection(named: "Night", with: ["Blue Moon"])
        store.selection = .collection(collection.id)
        #expect(store.visibleItems.map(\.id) == ["Blue Moon"])
        #expect(store.count(for: .collection(collection.id)) == 1)
        store.selection = .all
        #expect(store.visibleItems.count == 3)
    }

    // MARK: Quick win: Tag Library asks first with a time estimate

    @Test func theTaggingEstimateUsesTheMeasuredFiveSeconds() {
        #expect(IconLibraryStore.taggingEstimate(for: 700) == "About 58 min")
        #expect(IconLibraryStore.taggingEstimate(for: 24) == "About 2 min")
        #expect(IconLibraryStore.taggingEstimate(for: 1) == "About 1 min")
        #expect(IconLibraryStore.taggingEstimate(for: 3000) == "About 4 hours")
    }
}
