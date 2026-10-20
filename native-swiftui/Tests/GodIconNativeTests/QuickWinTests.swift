import AppKit
import Foundation
import Testing
@testable import GodIconNative

/// Review 20 Oct, the quick wins.
@MainActor
@Suite(.serialized)
struct QuickWinTests {

    // 0655: ⌘? by character, so ⌘- on a German keyboard (key code 44) stays ⌘-.
    @Test func shortcutCardOpensByCharacterOnly() {
        #expect(KeyboardRouter.opensShortcuts(modifiers: [.command, .shift], characters: "?"))
        #expect(KeyboardRouter.opensShortcuts(modifiers: [.command], characters: "/"))
        #expect(!KeyboardRouter.opensShortcuts(modifiers: [.command], characters: "-"))
        #expect(!KeyboardRouter.opensShortcuts(modifiers: [.command, .option], characters: "/"))
    }

    // 55a2: an Icon Composer icon with a dark size missing does not export.
    @Test func exportFailsWithoutTheWholeDarkSet() throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf", extras: true)
        for size in IconComposerService.sizes where size != 16 {
            try TestLibrary.writePNG(color: .black, size: size, to: library.url("output/Leaf/Leaf_\(size)_dark.png"))
        }
        try FileManager.default.removeItem(at: library.url("export/Leaf"))

        #expect(throws: IconExporter.ExportError.self) {
            try IconExporter().export(
                iconName: "Leaf",
                sourceFolderURL: library.url("output/Leaf"),
                to: library.url("export"),
                composerDocument: library.url("icon-composer/Leaf.icon")
            )
        }
        #expect(!library.exists("export/Leaf"))
    }

    @Test func plainExportStillWorks() throws {
        let library = try TestLibrary()
        defer { library.remove() }
        try library.addIcon("Leaf")
        try IconExporter().export(iconName: "Leaf", sourceFolderURL: library.url("output/Leaf"), to: library.url("export"))
        #expect(library.exists("export/Leaf/AppIcon.icns"))
    }

    // c7e4: only names with a generator's mark count as machine-made.
    @Test func chosenNamesAreNotMachineMade() {
        for name in ["UI", "Go", "AI", "Minimal", "Option 2", "Vera Option 1", "Dark Glass", "appAudit Minimal Option 5"] {
            #expect(!RenameSuggestionService.isMachineGenerated(name), "\(name)")
        }
        for name in [
            "Img 1044", "Img 0787", "ChatGPT Image May 12, 2026, 02 22 48 PM b686df",
            "019 mj app vector var3 4d71db", "macos icon glass v3 1024x1024 v08",
            "icon app v3 1024x1024 5c2936", "more minimal 677444", "u1234567 icon",
        ] {
            #expect(RenameSuggestionService.isMachineGenerated(name), "\(name)")
        }
    }
}
