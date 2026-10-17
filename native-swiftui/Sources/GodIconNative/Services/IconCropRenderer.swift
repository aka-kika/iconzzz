import AppKit
import Foundation
import SwiftUI

struct IconCropRenderer {
    let sizes = [1024, 512, 256, 128, 64, 32, 16]

    func renderIconSet(sourceURL: URL, name: String, settings: CropSettings, outputURL: URL, collectionURL: URL) throws {
        guard let sourceImage = NSImage(contentsOf: sourceURL) else {
            throw RenderError.unreadableImage
        }

        let fm = FileManager.default
        let targetFolder = outputURL.appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: outputURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: collectionURL, withIntermediateDirectories: true)

        // Every size is rendered into a hidden folder beside the set first, and
        // swapped in only when all of them worked: a failed render leaves the
        // icon's current set exactly as it was.
        let staging = outputURL.appendingPathComponent(".rendering-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        for size in sizes {
            let image = try render(sourceImage: sourceImage, size: size, settings: settings)
            try writePNG(image, to: staging.appendingPathComponent("\(name)_\(size).png"))
        }

        // The old set steps aside until the new one is in place.
        let old = outputURL.appendingPathComponent(".replaced-\(UUID().uuidString)", isDirectory: true)
        let hadOld = fm.fileExists(atPath: targetFolder.path)
        if hadOld { try fm.moveItem(at: targetFolder, to: old) }
        do {
            try fm.moveItem(at: staging, to: targetFolder)
        } catch {
            if hadOld { try? fm.moveItem(at: old, to: targetFolder) }
            throw error
        }
        if hadOld { try? fm.removeItem(at: old) }

        try fm.placeGalleryImage(
            collectionURL.appendingPathComponent("\(name)_1024.png"),
            from: targetFolder.appendingPathComponent("\(name)_1024.png")
        )
    }

    /// The 1024 artwork with the crop's zoom and pan but square corners, for
    /// Icon Composer, which applies its own mask. Written to a temporary file
    /// the caller removes.
    func renderUnmasked(sourceURL: URL, settings: CropSettings) throws -> URL {
        guard let sourceImage = NSImage(contentsOf: sourceURL) else {
            throw RenderError.unreadableImage
        }
        var square = settings
        square.roundness = 0
        let file = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("iconzzz-artwork-\(UUID().uuidString).png")
        try writePNG(try render(sourceImage: sourceImage, size: 1024, settings: square), to: file)
        return file
    }

    func render(sourceImage: NSImage, size: Int, settings: CropSettings) throws -> NSImage {
        guard let cgImage = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw RenderError.unreadableImage
        }

        let canvasSize = CGSize(width: size, height: size)
        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
        let fillScale = max(canvasSize.width / imageSize.width, canvasSize.height / imageSize.height)
        let drawWidth = imageSize.width * fillScale * settings.zoom
        let drawHeight = imageSize.height * fillScale * settings.zoom
        let offsetScale = Double(size) / 1024
        // NSGraphicsContext is bottom-left origin (Y up); the SwiftUI preview is
        // top-left (Y down). Negate offsetY so a downward drag in the preview
        // saves as a downward shift instead of the opposite direction.
        let origin = CGPoint(
            x: (canvasSize.width - drawWidth) / 2 + settings.offsetX * offsetScale,
            y: (canvasSize.height - drawHeight) / 2 - settings.offsetY * offsetScale
        )
        let radius = CGFloat(settings.roundness) * CGFloat(size)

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
            throw RenderError.renderFailed
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.clear(CGRect(origin: .zero, size: canvasSize))
        // Continuous corners (the Apple squircle), not the circular corner
        // NSBezierPath draws — this is the shape CropStageView previews and the
        // shape the system icons actually use.
        let canvasRect = CGRect(origin: .zero, size: canvasSize)
        let clipPath = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: canvasRect).cgPath
        context.cgContext.addPath(clipPath)
        context.cgContext.clip()
        context.cgContext.interpolationQuality = .high
        context.cgContext.draw(cgImage, in: CGRect(x: origin.x, y: origin.y, width: drawWidth, height: drawHeight))
        NSGraphicsContext.restoreGraphicsState()

        let output = NSImage(size: canvasSize)
        output.addRepresentation(representation)
        return output
    }

    private func writePNG(_ image: NSImage, to url: URL) throws {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw RenderError.renderFailed
        }

        try png.write(to: url, options: .atomic)
    }

    enum RenderError: LocalizedError {
        case unreadableImage
        case renderFailed

        var errorDescription: String? {
            switch self {
            case .unreadableImage:
                "Could not read the selected image."
            case .renderFailed:
                "Could not render the icon crop."
            }
        }
    }
}

extension FileManager {
    /// Puts the gallery image in `collection/` as a second name for the 1024
    /// render in the icon's set: a hard link, so the library keeps one copy
    /// of each big picture on disk (and in Time Machine) instead of two. A
    /// copy where a link is not possible. Swapped in with one rename, so the
    /// grid never sees the gallery image missing.
    func placeGalleryImage(_ gallery: URL, from render: URL) throws {
        let temporary = gallery.deletingLastPathComponent()
            .appendingPathComponent(".gallery-\(UUID().uuidString).png")
        do {
            try linkItem(at: render, to: temporary)
        } catch {
            try copyItem(at: render, to: temporary)
        }
        guard Foundation.rename(temporary.path, gallery.path) == 0 else {
            let error = NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            try? removeItem(at: temporary)
            throw error
        }
    }
}
