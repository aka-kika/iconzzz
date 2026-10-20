import AppKit
import Foundation
@testable import GodIconNative

/// A throwaway library in a temporary folder. Tests never open the real one:
/// every store is given its folder.
struct TestLibrary {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("iconzzz-tests-\(UUID().uuidString)", isDirectory: true)
        LibraryLocation.prepare(root)
    }

    var metadataURL: URL { root.appendingPathComponent("icons.meta.json") }

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: url(path).path)
    }

    /// An icon the way a crop save leaves it: the gallery image, the set of
    /// sizes, an original. `extras` adds an export folder and an Icon
    /// Composer document.
    func addIcon(_ name: String, color: NSColor = .systemRed, extras: Bool = false) throws {
        let fm = FileManager.default
        let output = url("output/\(name)")
        try fm.createDirectory(at: output, withIntermediateDirectories: true)
        for size in IconCropRenderer().sizes {
            try Self.writePNG(color: color, size: size, to: output.appendingPathComponent("\(name)_\(size).png"))
        }
        try fm.copyItem(at: output.appendingPathComponent("\(name)_1024.png"), to: url("collection/\(name)_1024.png"))
        try Self.writePNG(color: color, size: 8, to: url("originals/\(name).png"))
        if extras {
            try fm.createDirectory(at: url("export/\(name)"), withIntermediateDirectories: true)
            try Data("icns".utf8).write(to: url("export/\(name)/AppIcon.icns"))
            try fm.createDirectory(at: url("icon-composer/\(name).icon/Assets"), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: url("icon-composer/\(name).icon/icon.json"))
        }
    }

    func writeMetadata(_ metadata: IconMetadata) throws {
        try JSONEncoder().encode(metadata).write(to: metadataURL)
    }

    func readMetadata() throws -> IconMetadata {
        try JSONDecoder().decode(IconMetadata.self, from: Data(contentsOf: metadataURL))
    }

    /// Deletes the throwaway folder, clearing any lock a test left on a file.
    func remove() {
        let fm = FileManager.default
        if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let file as URL in enumerator {
                try? fm.setAttributes([.immutable: false, .posixPermissions: 0o755], ofItemAtPath: file.path)
            }
        }
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
        try? fm.removeItem(at: root)
    }

    static func writePNG(color: NSColor, size: Int, to url: URL) throws {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }
}
