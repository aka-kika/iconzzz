import AppKit
import Foundation

/// Bridges the library to Icon Composer.
///
/// An icon can be handed to Icon Composer as a `.icon` document; when it is
/// saved there, `ictool` renders the light and dark appearances back out and the
/// library picks them up. The `.icon` package is plain: an `icon.json` next to an
/// `Assets` folder of layer images.
struct IconComposerService {

    enum Appearance: String, CaseIterable {
        /// `ictool` calls the light rendition "Default".
        case light = "Default"
        case dark = "Dark"

        var fileSuffix: String {
            switch self {
            case .light: ""
            case .dark: "_dark"
            }
        }
    }

    /// Every rendition ictool knows, for export.
    static let allRenditions = ["Default", "Dark", "TintedLight", "TintedDark", "ClearLight", "ClearDark"]

    static let sizes = [1024, 512, 256, 128, 64, 32, 16]

    // MARK: - Locating the tools

    /// Icon Composer ships its own `ictool`. The copy in `/usr/bin` is an older
    /// build that does not understand `--export-image`, so it is not a fallback.
    static let toolURL: URL? = {
        let candidates = [
            "/Applications/Icon Composer.app/Contents/Executables/ictool",
            "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool",
            "/Applications/Xcode-beta.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
        ]
        return candidates
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }()

    static let appURL: URL? = {
        let candidates = [
            "/Applications/Icon Composer.app",
            "/Applications/Xcode.app/Contents/Applications/Icon Composer.app",
            "/Applications/Xcode-beta.app/Contents/Applications/Icon Composer.app"
        ]
        return candidates
            .first { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }()

    static var isAvailable: Bool { toolURL != nil && appURL != nil }

    static var unavailableReason: String? {
        isAvailable ? nil : "Icon Composer is not installed. Get it from the Apple developer downloads."
    }

    // MARK: - Documents

    func documentURL(for name: String, in documentsURL: URL) -> URL {
        documentsURL.appendingPathComponent("\(name).icon", isDirectory: true)
    }

    func hasDocument(for name: String, in documentsURL: URL) -> Bool {
        FileManager.default.fileExists(atPath: documentURL(for: name, in: documentsURL).path)
    }

    /// How a new document was built.
    enum Layout {
        /// Subject lifted onto its own layer; the original plate shows in light
        /// mode and hides in dark, where Icon Composer's fill takes over.
        case split
        /// The artwork as one layer — no clear subject to lift.
        case single
    }

    /// Wraps a flat PNG into a `.icon` document. Icon Composer adds the squircle
    /// mask and the glass treatment itself, so the artwork goes in unmasked.
    ///
    /// With `split`, the subject is lifted onto its own layer when Vision finds
    /// one worth using. The light rendition still shows the original artwork
    /// untouched — the plate layer is the full original. The plate hides in
    /// `dark` and in `tinted` (icon.json's name for Icon Composer's Mono, which
    /// drives both Tinted and Clear), so those get Icon Composer's own plate and
    /// the subject stands on it instead of being tinted as one slab with it.
    @discardableResult
    func makeDocument(for name: String, artwork: URL, in documentsURL: URL, split: Bool = false) throws -> (URL, Layout) {
        let document = documentURL(for: name, in: documentsURL)
        guard !FileManager.default.fileExists(atPath: document.path) else { return (document, .single) }

        // A half-made package would make the library treat the icon as an
        // Icon Composer icon it cannot render, and lock its crop. Nothing is
        // left behind unless every part was written.
        do {
            let assets = document.appendingPathComponent("Assets", isDirectory: true)
            try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

            if split, let layers = IconLayerSplitter().split(artwork) {
                try layers.subjectPNG.write(to: assets.appendingPathComponent("Subject.png"))
                try FileManager.default.copyItem(at: artwork, to: assets.appendingPathComponent("Plate.png"))
                try Self.splitManifest(plateColor: layers.plateColor)
                    .write(to: document.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
                return (document, .split)
            }

            try FileManager.default.copyItem(at: artwork, to: assets.appendingPathComponent("Artwork.png"))
            try Self.manifest.write(
                to: document.appendingPathComponent("icon.json"),
                atomically: true,
                encoding: .utf8
            )
            return (document, .single)
        } catch {
            try? FileManager.default.removeItem(at: document)
            throw error
        }
    }

    /// Dates everything in a freshly made document just before the icon's
    /// light render, so `documentIsNewerThanRenders` stays false until Icon
    /// Composer really saves it.
    func markAsRendered(name: String, documentsURL: URL, outputURL: URL) {
        let render = outputURL
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent("\(name)_1024.png")
        guard let renderDate = Self.modificationDate(of: render) else { return }
        let date = renderDate.addingTimeInterval(-1)
        let document = documentURL(for: name, in: documentsURL)
        let fm = FileManager.default
        var urls: [URL] = []
        let enumerator = fm.enumerator(at: document, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL { urls.append(url) }
        // Deepest first, the package itself last: setting a date inside a
        // folder does not touch the folder's own date.
        for url in urls.reversed() + [document] {
            try? fm.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        }
    }

    private static func splitManifest(plateColor: String) -> String {
        """
        {
          "fill" : {
            "automatic-gradient" : "\(plateColor)"
          },
          "groups" : [
            {
              "layers" : [
                {
                  "image-name" : "Subject.png",
                  "name" : "Subject"
                },
                {
                  "hidden-specializations" : [
                    {
                      "appearance" : "dark",
                      "value" : true
                    },
                    {
                      "appearance" : "tinted",
                      "value" : true
                    }
                  ],
                  "image-name" : "Plate.png",
                  "name" : "Plate"
                }
              ],
              "name" : "Icon"
            }
          ],
          "supported-platforms" : {
            "circles" : [
              "watchOS"
            ],
            "squares" : "shared"
          }
        }
        """
    }

    private static let manifest = """
    {
      "groups" : [
        {
          "layers" : [
            {
              "image-name" : "Artwork.png",
              "name" : "Artwork"
            }
          ],
          "name" : "Icon"
        }
      ],
      "supported-platforms" : {
        "circles" : [
          "watchOS"
        ],
        "squares" : "shared"
      }
    }
    """

    /// True when anything inside the `.icon` package was modified after the
    /// light 1024 render — a real save. False after a pure move or rename.
    func documentIsNewerThanRenders(name: String, documentsURL: URL, outputURL: URL) -> Bool {
        let render = outputURL
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent("\(name)_1024.png")
        guard let renderDate = Self.modificationDate(of: render) else { return true }

        return Self.newestModification(inside: documentURL(for: name, in: documentsURL)) > renderDate
    }

    private static func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    func open(_ document: URL) {
        guard let appURL = Self.appURL else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([document], withApplicationAt: appURL, configuration: configuration)
    }

    // MARK: - Rendering

    /// Renders both appearances of `document` into the usual library layout:
    /// the light set under its plain names, the dark set with a `_dark` suffix
    /// beside it, and the light 1024 into `collection/` as the gallery image.
    func renderSet(
        from document: URL,
        name: String,
        outputURL: URL,
        collectionURL: URL
    ) throws {
        guard Self.isAvailable else { throw ComposerError.toolMissing }

        let targetFolder = outputURL.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: targetFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: collectionURL, withIntermediateDirectories: true)

        let scratch = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("iconzzz-composer-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        for appearance in Appearance.allCases {
            // One 1024 render per appearance, then plain downscales. ictool is
            // rendering the same artwork at every size anyway, and this keeps a
            // save to two tool runs instead of fourteen.
            let master = scratch.appendingPathComponent("\(appearance.rawValue).png")
            try render(document, appearance: appearance, size: 1024, to: master)

            guard let source = NSImage(contentsOf: master) else { throw ComposerError.renderFailed("empty render") }

            for size in Self.sizes {
                let fileURL = targetFolder.appendingPathComponent("\(name)_\(size)\(appearance.fileSuffix).png")
                if size == 1024 {
                    try FileManager.default.replaceFile(at: fileURL, withContentsOf: master)
                } else {
                    try writePNG(downscale(source, to: size), to: fileURL)
                }
            }

            if appearance == .light {
                try FileManager.default.placeGalleryImage(
                    collectionURL.appendingPathComponent("\(name)_1024.png"),
                    from: targetFolder.appendingPathComponent("\(name)_1024.png")
                )
            }
        }
    }

    private func render(_ document: URL, appearance: Appearance, size: Int, to destination: URL) throws {
        try render(document, rendition: appearance.rawValue, size: size, to: destination)
    }

    private func render(_ document: URL, rendition: String, size: Int, to destination: URL) throws {
        guard let toolURL = Self.toolURL else { throw ComposerError.toolMissing }
        // Tinted renditions take the Mono tint; Clear and the rest have none.
        let tint = rendition.hasPrefix("Tinted") ? MonoTint.resolve() : nil

        let process = Process()
        process.executableURL = toolURL
        process.arguments = [
            document.path,
            "--export-image",
            "--output-file", destination.path,
            "--platform", "macOS",
            "--rendition", rendition,
            "--width", "\(size)",
            "--height", "\(size)",
            "--scale", "1"
        ] + (tint?.arguments ?? [])
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: destination.path) else {
            // ictool answers in an actool-style plist; the description is the
            // only part worth showing.
            let text = String(data: data, encoding: .utf8) ?? ""
            let message = Self.firstDescription(in: text) ?? text.trimmingCharacters(in: .whitespacesAndNewlines)
            throw ComposerError.renderFailed(message.isEmpty ? "ictool failed" : message)
        }
        if tint?.isGraphite == true {
            try MonoTint.desaturate(pngAt: destination)
        }
    }

    /// One rendition, rendered on demand and cached until the document
    /// changes. 512 px — enough for the inspector and the grid, and quick.
    func preview(of document: URL, rendition: String) throws -> URL {
        let stamp = Int(Self.newestModification(inside: document).timeIntervalSince1970)
        let cache = Self.previewCacheURL
            .appendingPathComponent(document.deletingPathExtension().lastPathComponent, isDirectory: true)
        // A Tinted preview also depends on the tint, so it is part of the name.
        let tintTag = rendition.hasPrefix("Tinted") ? "-\(MonoTint.resolve().tag)" : ""
        let file = cache.appendingPathComponent("\(rendition)\(tintTag)-\(stamp).png")
        if FileManager.default.fileExists(atPath: file.path) { return file }

        // The grid and the inspector can ask for the same preview at once.
        // Each renders into its own scratch file and moves it into place in
        // one step, so nobody reads, deletes or overwrites a half-made file.
        let fm = FileManager.default
        try fm.createDirectory(at: cache, withIntermediateDirectories: true)
        let scratch = cache.appendingPathComponent(".rendering-\(UUID().uuidString).png")
        defer { try? fm.removeItem(at: scratch) }
        try render(document, rendition: rendition, size: 512, to: scratch)
        do {
            try fm.moveItem(at: scratch, to: file)
        } catch where fm.fileExists(atPath: file.path) {
            return file // The other render finished first; same document, same pixels.
        }

        // Drop stale previews of this rendition now that the fresh one is in.
        if let old = try? fm.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil) {
            for url in old where url.lastPathComponent.hasPrefix("\(rendition)-") && url.lastPathComponent != file.lastPathComponent {
                try? fm.removeItem(at: url)
            }
        }
        return file
    }

    /// Writes all six renditions at 1024 into `folder`, one PNG each.
    func exportRenditions(of document: URL, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for rendition in Self.allRenditions {
            try render(document, rendition: rendition, size: 1024, to: folder.appendingPathComponent("\(rendition).png"))
        }
    }

    private static let previewCacheURL: URL = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("com.akakika.iconzzz", isDirectory: true)
        .appendingPathComponent("renditions", isDirectory: true)

    private static func newestModification(inside package: URL) -> Date {
        var newest = modificationDate(of: package) ?? .distantPast
        let enumerator = FileManager.default.enumerator(at: package, includingPropertiesForKeys: [.contentModificationDateKey])
        while let url = enumerator?.nextObject() as? URL {
            if let date = modificationDate(of: url), date > newest { newest = date }
        }
        return newest
    }

    private static func firstDescription(in plistText: String) -> String? {
        guard let data = plistText.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        for value in plist.values {
            if let entries = value as? [[String: Any]],
               let description = entries.compactMap({ $0["description"] as? String }).first {
                return description
            }
        }
        return nil
    }

    private func downscale(_ image: NSImage, to size: Int) -> NSImage {
        let canvas = CGSize(width: size, height: size)
        let representation = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: size,
            pixelsHigh: size,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )

        guard let representation, let context = NSGraphicsContext(bitmapImageRep: representation) else {
            return image
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.interpolationQuality = .high
        if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            context.cgContext.draw(cgImage, in: CGRect(origin: .zero, size: canvas))
        }
        NSGraphicsContext.restoreGraphicsState()

        let output = NSImage(size: canvas)
        output.addRepresentation(representation)
        return output
    }

    private func writePNG(_ image: NSImage, to url: URL) throws {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw ComposerError.renderFailed("could not encode PNG")
        }
        try png.write(to: url, options: .atomic)
    }

    enum ComposerError: LocalizedError {
        case toolMissing
        case renderFailed(String)

        var errorDescription: String? {
            switch self {
            case .toolMissing:
                IconComposerService.unavailableReason
            case .renderFailed(let message):
                "Icon Composer render failed: \(message)"
            }
        }
    }
}

private extension FileManager {
    /// Overwrites `url` with the bytes of `source`.
    func replaceFile(at url: URL, withContentsOf source: URL) throws {
        if fileExists(atPath: url.path) {
            try removeItem(at: url)
        }
        try copyItem(at: source, to: url)
    }
}
