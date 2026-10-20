import AppKit
import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, fdf4: an Icon Composer save renders into a staging folder
/// and swaps in only when both appearances worked.
@Suite(.serialized)
struct ComposerRenderTests {

    struct DarkPassFailed: Error {}

    private func files(in folder: URL) throws -> [String: Data] {
        var result: [String: Data] = [:]
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            result[file.lastPathComponent] = try? Data(contentsOf: file)
        }
        return result
    }

    private func hiddenLeftovers(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".rendering-") || $0.hasPrefix(".replaced-") }
    }

    @Test func failedDarkPassLeavesTheSetAsItWas() throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf", color: .systemRed)
        // An Icon Composer icon has a dark set beside the light one.
        for size in IconComposerService.sizes {
            try TestLibrary.writePNG(color: .black, size: 8, to: library.url("output/Leaf/Leaf_\(size)_dark.png"))
        }
        let before = try files(in: library.url("output/Leaf"))
        let galleryBefore = try Data(contentsOf: library.url("collection/Leaf_1024.png"))

        #expect(throws: DarkPassFailed.self) {
            try IconComposerService().renderSet(
                name: "Leaf",
                outputURL: library.url("output"),
                collectionURL: library.url("collection")
            ) { appearance, master in
                if appearance == .dark { throw DarkPassFailed() }
                try TestLibrary.writePNG(color: .systemBlue, size: 32, to: master)
            }
        }

        #expect(try files(in: library.url("output/Leaf")) == before)
        #expect(try Data(contentsOf: library.url("collection/Leaf_1024.png")) == galleryBefore)
        #expect(try hiddenLeftovers(in: library.url("output")).isEmpty)
    }

    @Test func goodRenderReplacesBothSetsAndKeepsOtherFiles() throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf", color: .systemRed)
        try Data("hand made".utf8).write(to: library.url("output/Leaf/Leaf.icns"))
        let oldLight = try Data(contentsOf: library.url("output/Leaf/Leaf_1024.png"))

        try IconComposerService().renderSet(
            name: "Leaf",
            outputURL: library.url("output"),
            collectionURL: library.url("collection")
        ) { appearance, master in
            try TestLibrary.writePNG(color: appearance == .dark ? .black : .systemBlue, size: 32, to: master)
        }

        let after = try files(in: library.url("output/Leaf"))
        for size in IconComposerService.sizes {
            #expect(after["Leaf_\(size).png"] != nil)
            #expect(after["Leaf_\(size)_dark.png"] != nil)
        }
        #expect(after["Leaf_1024.png"] != oldLight)
        #expect(after["Leaf.icns"] == Data("hand made".utf8))
        #expect(try Data(contentsOf: library.url("collection/Leaf_1024.png")) == after["Leaf_1024.png"])
        #expect(try hiddenLeftovers(in: library.url("output")).isEmpty)
    }

    @Test(.enabled(if: IconComposerService.isAvailable))
    func realIctoolRenderLandsBothAppearances() throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf", color: .systemGreen)
        let artwork = library.url("originals/Leaf.png")
        let service = IconComposerService()
        let (document, _) = try service.makeDocument(for: "Leaf", artwork: artwork, in: library.url("icon-composer"))

        try service.renderSet(
            from: document,
            name: "Leaf",
            outputURL: library.url("output"),
            collectionURL: library.url("collection")
        )

        #expect(library.exists("output/Leaf/Leaf_1024.png"))
        #expect(library.exists("output/Leaf/Leaf_16_dark.png"))
        let image = try #require(NSImage(contentsOf: library.url("output/Leaf/Leaf_1024_dark.png")))
        #expect(image.representations.first?.pixelsWide == 1024)
        #expect(try hiddenLeftovers(in: library.url("output")).isEmpty)
    }
}
