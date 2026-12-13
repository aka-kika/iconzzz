import AppKit
import Foundation
import Testing
@testable import GodIconNative

/// Remove Background (round 3): the cut is a draft, Undo drops it, and the
/// library's own files are not touched until Save. A made-up library.
@MainActor
@Suite(.serialized)
struct RemoveBackgroundTests {
    /// A white square with a solid blue disc in the middle: a flat background
    /// the cutter clears by colour, Vision or not.
    private static func writeDisc(to url: URL, size: Int = 256) throws {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        NSColor.systemBlue.setFill()
        NSBezierPath(ovalIn: NSRect(x: size / 4, y: size / 4, width: size / 2, height: size / 2)).fill()
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }

    @Test func cutIsADraftThatUndoDrops() async throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Blue Disc")
        try Self.writeDisc(to: library.url("originals/Blue Disc.png"))
        var metadata = IconMetadata.empty
        metadata.names["Blue Disc"] = "Blue Disc"
        try library.writeMetadata(metadata)
        let originalBytes = try Data(contentsOf: library.url("originals/Blue Disc.png"))

        let store = IconLibraryStore(rootURL: library.root)
        await store.reload()
        store.selection = .all
        let item = try #require(store.items.first { $0.id == "Blue Disc" })
        store.select(item)
        #expect(store.canRemoveBackground)

        await store.removeBackgroundFromSelected()
        let draft = try #require(store.cropDraftSource)
        #expect(draft.path.hasPrefix(IconLibraryStore.cutoutFolder.path))
        // The corner is see-through now, the middle is not.
        let rep = try #require(NSBitmapImageRep(data: try Data(contentsOf: draft)))
        #expect((rep.colorAt(x: 2, y: 2)?.alphaComponent ?? 1) < 0.05)
        #expect((rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.alphaComponent ?? 0) > 0.95)
        // Nothing in the library changed before Save.
        #expect(try Data(contentsOf: library.url("originals/Blue Disc.png")) == originalBytes)

        await store.undo()
        #expect(store.cropDraftSource == nil)
        try? FileManager.default.removeItem(at: draft)
    }
}
