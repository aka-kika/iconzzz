import Foundation

/// Packages an already-rendered icon set (the `output/<name>/<name>_<size>.png`
/// files) into drop-in formats: an Xcode `AppIcon.appiconset`, a macOS
/// `AppIcon.iconset`, and a compiled `AppIcon.icns`.
struct IconExporter {
    /// (icon_* file name, source pixel size) for the standard macOS app icon.
    private let entries: [(name: String, size: Int)] = [
        ("icon_16x16",      16),
        ("icon_16x16@2x",   32),
        ("icon_32x32",      32),
        ("icon_32x32@2x",   64),
        ("icon_128x128",    128),
        ("icon_128x128@2x", 256),
        ("icon_256x256",    256),
        ("icon_256x256@2x", 512),
        ("icon_512x512",    512),
        ("icon_512x512@2x", 1024)
    ]

    /// Exports `iconName` from `sourceFolderURL` into `destinationDir`.
    /// Returns the created export folder.
    ///
    /// When the icon is backed by an Icon Composer document, that `.icon` is
    /// copied in too — it is what Xcode 26 and later want as the app icon
    /// source — along with a dark `.icns` built from the dark renditions.
    @discardableResult
    func export(
        iconName: String,
        sourceFolderURL: URL,
        to destinationDir: URL,
        composerDocument: URL? = nil
    ) throws -> URL {
        let fm = FileManager.default
        // One current export per icon. It is built in a hidden folder beside
        // the old one and swapped in only when every step worked, so a failed
        // export never leaves a half-made folder that looks finished.
        let finalRoot = destinationDir.appendingPathComponent(iconName, isDirectory: true)
        let exportRoot = destinationDir.appendingPathComponent(".exporting-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: exportRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: exportRoot) }
        let appiconset = exportRoot.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
        let iconset = exportRoot.appendingPathComponent("AppIcon.iconset", isDirectory: true)
        try fm.createDirectory(at: appiconset, withIntermediateDirectories: true)
        try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

        for entry in entries {
            let source = sourceFolderURL.appendingPathComponent("\(iconName)_\(entry.size).png")
            guard fm.fileExists(atPath: source.path) else {
                throw ExportError.missingSize(entry.size)
            }
            let fileName = "\(entry.name).png"
            try copy(source, to: appiconset.appendingPathComponent(fileName))
            try copy(source, to: iconset.appendingPathComponent(fileName))
        }

        try contentsJSON
            .write(to: appiconset.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

        let icns = exportRoot.appendingPathComponent("AppIcon.icns")
        try runIconutil(iconset: iconset, output: icns)

        if let composerDocument, fm.fileExists(atPath: composerDocument.path) {
            try copy(composerDocument, to: exportRoot.appendingPathComponent(composerDocument.lastPathComponent))
            try exportDarkVariant(iconName: iconName, sourceFolderURL: sourceFolderURL, into: exportRoot)
            // Tinted and clear have no .icns form; they ship as 1024 PNGs so
            // they can be checked or used in a store listing.
            try IconComposerService().exportRenditions(
                of: composerDocument,
                to: exportRoot.appendingPathComponent("Renditions", isDirectory: true)
            )
            // The Tinted rendition depends on the Mono tint of the moment;
            // remembered so a tint change makes the export out of date.
            try MonoTint.resolve().tag.write(to: exportRoot.appendingPathComponent(Self.tintFile), atomically: true, encoding: .utf8)
        }

        // The old export steps aside until the new one is in place.
        let old = destinationDir.appendingPathComponent(".replaced-\(UUID().uuidString)", isDirectory: true)
        let hadOld = fm.fileExists(atPath: finalRoot.path)
        if hadOld { try fm.moveItem(at: finalRoot, to: old) }
        do {
            try fm.moveItem(at: exportRoot, to: finalRoot)
        } catch {
            if hadOld { try? fm.moveItem(at: old, to: finalRoot) }
            throw error
        }
        if hadOld { try? fm.removeItem(at: old) }
        return finalRoot
    }

    private static let tintFile = ".iconzzz-tint"

    /// The Mono tint an export's Tinted rendition was made with, if any.
    static func tintTag(in exportRoot: URL) -> String? {
        try? String(contentsOf: exportRoot.appendingPathComponent(tintFile), encoding: .utf8)
    }

    /// Builds `AppIcon-Dark.iconset` / `.icns` from the dark renditions. An
    /// Icon Composer icon always has them; a missing size (a render that
    /// failed) fails the export instead of shipping it without a dark icon.
    private func exportDarkVariant(iconName: String, sourceFolderURL: URL, into exportRoot: URL) throws {
        let fm = FileManager.default
        if let missing = entries.first(where: {
            !fm.fileExists(atPath: sourceFolderURL.appendingPathComponent("\(iconName)_\($0.size)_dark.png").path)
        }) {
            throw ExportError.missingDarkSize(missing.size)
        }

        let iconset = exportRoot.appendingPathComponent("AppIcon-Dark.iconset", isDirectory: true)
        try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
        for entry in entries {
            let source = sourceFolderURL.appendingPathComponent("\(iconName)_\(entry.size)_dark.png")
            try copy(source, to: iconset.appendingPathComponent("\(entry.name).png"))
        }
        try runIconutil(iconset: iconset, output: exportRoot.appendingPathComponent("AppIcon-Dark.icns"))
    }

    private func copy(_ source: URL, to destination: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.copyItem(at: source, to: destination)
    }

    private func runIconutil(iconset: URL, output: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
        let errorPipe = Pipe()
        process.standardError = errorPipe
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw ExportError.icnsFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private var contentsJSON: String {
        let images = entries.map { entry -> String in
            let size = entry.name
                .replacingOccurrences(of: "icon_", with: "")
                .replacingOccurrences(of: "@2x", with: "")
            let scale = entry.name.hasSuffix("@2x") ? "2x" : "1x"
            return """
                {
                  "size" : "\(size)",
                  "idiom" : "mac",
                  "filename" : "\(entry.name).png",
                  "scale" : "\(scale)"
                }
            """
        }
        return """
        {
          "images" : [
        \(images.joined(separator: ",\n"))
          ],
          "info" : {
            "version" : 1,
            "author" : "iconzzz"
          }
        }
        """
    }

    enum ExportError: LocalizedError {
        case missingSize(Int)
        case missingDarkSize(Int)
        case icnsFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingSize(let size):
                "Missing the \(size)px render. Save the crop again, then export."
            case .missingDarkSize(let size):
                "Missing the \(size)px dark render. Save the icon in Icon Composer again, then export."
            case .icnsFailed(let message):
                message.isEmpty ? "Could not compile AppIcon.icns." : "iconutil: \(message)"
            }
        }
    }
}
