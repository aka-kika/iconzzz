import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, the can-wait items.
@MainActor
@Suite(.serialized)
struct CanWaitTests {

    private func swatch(L: Double, C: Double = 0.15, h: Double, weight: Double = 0.6) -> ColorSwatch {
        ColorSwatch(L: L, C: C, h: h, weight: weight, hex: "#000000")
    }

    // 5689: an exact swatch search tells navy from sky blue.
    @Test func exactColourSearchChecksLightness() {
        let navy = swatch(L: 0.3, h: 250)
        let sky = swatch(L: 0.8, h: 252)
        #expect(ColorIndex.score([navy], for: .precise(navy)) > 0)
        #expect(ColorIndex.score([sky], for: .precise(navy)) == 0)
        #expect(ColorIndex.score([swatch(L: 0.35, h: 255)], for: .precise(navy)) > 0)
    }

    // 5689: icons whose colours are not read yet stay in a colour search.
    @Test func unreadIconsStayInAColourSearch() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        var metadata = IconMetadata.empty
        for name in ["Navy", "Unread"] {
            try library.addIcon(name)
            metadata.names[name] = name
        }
        try library.writeMetadata(metadata)
        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        store.selection = .all
        store.colorIndexTask?.cancel()

        let navy = swatch(L: 0.3, h: 250)
        store.colorProfiles = ["Navy": [navy]]
        store.colorQuery = .precise(navy)
        #expect(store.visibleItems.map(\.id) == ["Navy", "Unread"])

        store.colorProfiles = ["Navy": [navy], "Unread": [swatch(L: 0.6, h: 20)]]
        #expect(store.visibleItems.map(\.id) == ["Navy"])
    }

    // e8a6: the document is the last ".icon" folder in a path.
    @Test func watcherTakesTheLastIconFolder() {
        #expect(IconComposerWatcher.documentName(in: "/Volumes/Design.icon/library/icon-composer/Leaf.icon/icon.json") == "Leaf")
        #expect(IconComposerWatcher.documentName(in: "/lib/icon-composer/Leaf.icon/Assets/Subject.png") == "Leaf")
        #expect(IconComposerWatcher.documentName(in: "/lib/icon-composer/notes.txt") == nil)
    }

    // 1ded: previews are pruned by the stamp in their name, older only.
    @Test func previewStampIsReadFromTheName() {
        #expect(IconComposerService.previewStamp(of: URL(fileURLWithPath: "/c/Leaf/TintedLight-graphite-1729400000.png")) == 1729400000)
        #expect(IconComposerService.previewStamp(of: URL(fileURLWithPath: "/c/Leaf/Default-1729400001.png")) == 1729400001)
        #expect(IconComposerService.previewStamp(of: URL(fileURLWithPath: "/c/Leaf/.rendering-ABC.png")) == nil)
    }
}
