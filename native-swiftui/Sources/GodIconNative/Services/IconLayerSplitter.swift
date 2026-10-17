import AppKit
import CoreImage
import Vision

/// Splits a flat icon into a subject and a plate, so Icon Composer has layers
/// to work with. Without the split, a `.icon` made from a flat PNG renders
/// almost the same in dark mode as in light: there is nothing for the system to
/// recolour.
///
/// Vision's subject lifting does the work. It is not reliable on icon art —
/// tested on eleven real icons, five had no subject and three lifted the whole
/// plate — so a split is only used when the subject covers a believable share
/// of the icon. Everything else falls back to a single layer.
struct IconLayerSplitter {
    struct Split {
        /// The lifted subject, full canvas, transparent everywhere else.
        let subjectPNG: Data
        /// The average colour of the plate (the artwork minus the subject), for
        /// Icon Composer's fill. Formatted the way `icon.json` writes colours.
        let plateColor: String
        /// Share of the icon's opaque area the subject covers.
        let coverage: Double
    }

    /// A subject smaller than this is probably a stray detail; larger than this
    /// is the plate itself.
    static let usableCoverage = 0.05...0.85

    func split(_ artwork: URL) -> Split? {
        let handler = VNImageRequestHandler(url: artwork)
        let request = VNGenerateForegroundInstanceMaskRequest()
        guard (try? handler.perform([request])) != nil,
              let result = request.results?.first,
              let maskBuffer = try? result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler),
              let liftedBuffer = try? result.generateMaskedImage(
                ofInstances: result.allInstances,
                from: handler,
                croppedToInstancesExtent: false
              ),
              let original = CIImage(contentsOf: artwork) else {
            return nil
        }

        let context = CIContext()
        let mask = CIImage(cvPixelBuffer: maskBuffer)
        let extent = original.extent

        let subjectShare = average(of: mask, extent: extent, context: context).red
        let opaqueShare = average(of: original, extent: extent, context: context).alpha
        let coverage = subjectShare / max(opaqueShare, 0.001)
        guard Self.usableCoverage.contains(coverage) else { return nil }

        // The plate colour: the artwork everywhere the subject is not.
        let plate = original.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(),
            kCIInputMaskImageKey: mask.applyingFilter("CIColorInvert")
        ])
        let color = average(of: plate, extent: extent, context: context)
        let alpha = max(color.alpha, 0.0001)
        let plateColor = String(
            format: "extended-srgb:%.5f,%.5f,%.5f,1.00000",
            color.red / alpha, color.green / alpha, color.blue / alpha
        )

        let lifted = CIImage(cvPixelBuffer: liftedBuffer)
        guard let cgImage = context.createCGImage(lifted, from: lifted.extent),
              let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:]) else {
            return nil
        }

        return Split(subjectPNG: png, plateColor: plateColor, coverage: coverage)
    }

    private func average(of image: CIImage, extent: CGRect, context: CIContext)
        -> (red: Double, green: Double, blue: Double, alpha: Double) {
        let average = image.applyingFilter("CIAreaAverage", parameters: [
            kCIInputExtentKey: CIVector(cgRect: extent)
        ])
        var pixel = [Float](repeating: 0, count: 4)
        context.render(
            average,
            toBitmap: &pixel,
            rowBytes: 16,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBAf,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return (Double(pixel[0]), Double(pixel[1]), Double(pixel[2]), Double(pixel[3]))
    }
}
