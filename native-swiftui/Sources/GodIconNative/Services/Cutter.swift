import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Copied unchanged from Kika's Photka (`kartina`, Shared/Library/Cutter.swift,
/// commit 14317ea, 13 Dec 2026) for iconzzz's Remove Background. Keep in step
/// with Photka's copy, not edited here.
///
/// Removes an image's background on the device. Background Off's cutter (its
/// `Cutter.swift`), last brought over on 2026-10-30 from its 1.0.4
/// (steps B and D, the color cut rules and the review fixes of 20 and 25 Oct; steps A and C were
/// reverted there on purpose). Kartina's own: a file goes in, and the cutout comes out at full size.
/// - A flat, digital background (a screenshot, an app window, a logo on one color) is cut by color:
///   pixel-sharp edges, soft shadows on that background go too, edge pixels keep exactly the
///   see-through they had. The background stops only at real edges, and each border side is
///   seeded only from its corners (a phone mockup cut off at the bottom keeps its screen).
/// - Vision looks too: the color cut is used only when its edges are sharp and it keeps all that
///   Vision is sure of (a cat on a black studio wall keeps its dark fur).
/// - A window, card or icon on a busy background: Vision finds it, and its own edges make a crisp
///   rounded rectangle, cut along them.
/// - Anything else (photos, people, pets): Vision's subject, its edge laid on the photo's lines.
/// - A screenshot of a window or panel on a busy background, where Vision gives nothing: the
///   biggest window shape is cut out with its own round corners (Kika, 2026-10-13, a menu bar
///   popover gave "No clear subject found").
enum Cutter {
    enum CutError: Error, LocalizedError {
        case unreadable, noSubject
        var errorDescription: String? {
            switch self {
            case .unreadable: "This image can't be opened."
            case .noSubject: "No clear subject found. Try an image with a person, pet or object in front."
            }
        }
    }

    /// Which way the cut was made, for the tests and the check tool.
    enum Method: String, Sendable { case flatColor = "flat color", vision, panel = "window shape", shape = "sharp shape" }

    /// A finished cut: the cutout, which way it was made, and where it sits in the image, in the image's
    /// pixels from the top-left corner. The whole image, except for a window or sharp shape, which is
    /// cropped to the shape.
    struct Cut: Sendable {
        let image: CGImage
        let method: Method
        let frame: CGRect
    }

    /// Long side the cut itself works on. A 12 MP photo is cut at full size; a 48 MP one is cut
    /// smaller so memory stays calm, and its cut is then laid on the full-size photo (`fullSize`).
    static let maxPixels = 4096
    /// The most a cutout comes out at: a 48 MP iPhone photo (8064 px) keeps its full size
    /// (Kika's pick, 2026-10-24, 5171). Bigger ones come out at this long side.
    static let maxOutputPixels = 8192

    private static let context = CIContext()
    private static let outputSpace = CGColorSpace(name: CGColorSpace.displayP3)!

    /// The whole job: image in, PNG data with a transparent background out. `frame`: where the PNG
    /// sits on the image, as shares of it (a window or sharp shape is cropped to the shape).
    static func cutout(_ url: URL) async throws -> (png: Data, method: Method, frame: CGRect) {
        let small = try load(url)
        let made = try await cut(small)
        let image = fullSize(made, of: small, from: url) ?? made.image
        guard let png = encodePNG(image) else { throw CutError.noSubject }
        let w = CGFloat(small.width), h = CGFloat(small.height)
        return (png, made.method, CGRect(x: made.frame.minX / w, y: made.frame.minY / h, width: made.frame.width / w, height: made.frame.height / h))
    }

    /// The long side of the image as it stands (camera rotation does not change it).
    static func longSide(_ url: URL) -> Int? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return max(w, h)
    }

    /// A photo bigger than `maxPixels`: the cut made on the smaller copy (`small`) is scaled up and
    /// laid on the photo itself, so the cutout has the photo's own pixels at full size. A cut cropped
    /// to a shape is laid on that part of the photo. Nil when the photo was cut at full size already,
    /// or it cannot be read again.
    static func fullSize(_ made: Cut, of small: CGImage, from url: URL) -> CGImage? {
        guard let side = longSide(url), side > max(small.width, small.height),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(side, maxOutputPixels),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let part = part(of: photo, smallSize: CGSize(width: small.width, height: small.height), frame: made.frame) else { return nil }
        return laid(made.image, on: part)
    }

    /// The part of the full-size photo that `frame` marks on the smaller copy.
    static func part(of photo: CGImage, smallSize: CGSize, frame: CGRect) -> CGImage? {
        guard frame != CGRect(origin: .zero, size: smallSize) else { return photo }
        let sx = CGFloat(photo.width) / smallSize.width, sy = CGFloat(photo.height) / smallSize.height
        return photo.cropping(to: CGRect(x: frame.minX * sx, y: frame.minY * sy, width: frame.width * sx, height: frame.height * sy).integral)
    }

    /// The cut's see-through, scaled to `photo`'s size, as the photo's own see-through.
    static func laid(_ cut: CGImage, on photo: CGImage) -> CGImage? {
        let full = CIImage(cgImage: photo)
        // The cut's alpha as a gray mask: white where it keeps the photo.
        let alpha = CIImage(cgImage: cut).applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
        let sx = CGFloat(photo.width) / CGFloat(cut.width), sy = CGFloat(photo.height) / CGFloat(cut.height)
        // Scaled with its edge pixels carried on past the edge: the Lanczos scale read transparent
        // there and faded the rim where the subject meets the photo's edge (c206).
        let mask = alpha.clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .cropped(to: full.extent)
        let out = full.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: mask,
        ])
        return context.createCGImage(out, from: full.extent, format: .RGBA8, colorSpace: outputSpace)
    }

    /// Decodes the image upright (camera rotation applied) and no larger than `maxPixels`.
    static func load(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw CutError.unreadable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CutError.unreadable
        }
        return image
    }

    static func encodePNG(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// The whole cut: by color on a flat background, else Vision's subject, else the biggest window shape.
    /// Vision always looks too: a photo on a black or white studio wall has a flat border as well, and
    /// there the color cut would eat dark fur that Vision is sure of (the cat on black, 2026-10-14) or
    /// keep a dark rim of the soft edge (a hand on black). Such photos take Vision's path.
    @concurrent static func cut(_ image: CGImage) async throws -> Cut {
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        // Vision and the color cut run at the same time; the color cut's leftover check with Vision's
        // subject runs once both are there, only for a sharp-edged graphic.
        // A newer pick cancels this one: each stage stops early and the cut throws CancellationError, so
        // two heavy cuts never run side by side (the color cut gives nil when it stopped; review 20 Oct).
        async let vision: Result<CGImage, Error> = { do { return .success(try await mask(for: image)) } catch { return .failure(error) } }()
        var scene = flatScene(image)
        let first = scene.flatMap { flatCut($0) }
        try Task.checkCancellation()
        // The color cut with Vision's subject starts again from this one's background. Only a
        // sharp-edged graphic gets that far, so anything else lets it go now, while Vision still works.
        if first?.softEdges != false { scene = nil }
        var mask: CGImage?
        var visionError: Error?
        switch await vision {
        case .success(let m): mask = m
        case .failure(let e): visionError = e
        }
        try Task.checkCancellation()
        // Only when the edges are sharp. Soft edges with a flat border are a photo on a plain wall, where a
        // color cut without Vision's say can be garbage; then the window shape or "no subject" (review 20 Oct).
        if let first, !first.softEdges {
            // Without Vision (no subject, or no Vision at all as in the Simulator): the color cut.
            guard let mask else { return Cut(image: first.image, method: .flatColor, frame: whole) }
            // With Vision: only when the color cut keeps all Vision is sure of.
            let judged = scene
            let flat = scene.flatMap { flatCut($0, vision: mask) }
            scene = nil
            try Task.checkCancellation()
            if let flat, !flat.softEdges, keepsSubject(flat.image, sureOf: mask, scene: judged) {
                return Cut(image: flat.image, method: .flatColor, frame: whole)
            }
        }
        // A window, card or icon on a busy background: Vision found it, and its own edges make a crisp
        // rounded rectangle. Cut along them instead of Vision's soft edge (Kika's poster, 1.0.4).
        if first == nil, let mask, let shape = shapeCut(image, mask: mask) {
            try Task.checkCancellation()
            return Cut(image: shape.image, method: .shape, frame: shape.frame)
        }
        if let mask, let out = await compose(image, mask: mask) {
            try Task.checkCancellation()
            return Cut(image: out, method: .vision, frame: whole)
        }
        try Task.checkCancellation()
        // Nothing from Vision: no subject, Vision itself failed, or the cutout couldn't be made. A window
        // shape is still worth a try before giving up (review 25 Oct).
        if let panel = panelCut(image) {
            try Task.checkCancellation()
            return Cut(image: panel.image, method: .panel, frame: panel.frame)
        }
        throw visionError ?? CutError.noSubject
    }

    /// True when the color cut keeps what Vision is sure is the subject. Screenshots and graphics
    /// lose none of it (0.00% on all of Kika's test images); a cat on a black wall loses 1.5%.
    /// A pixel the cut clears that has the background's own color (in the JPEG-cleaned copy) is not
    /// counted as lost (within twice the background's own noise, so a picture saved again as JPEG or WEBP still
    /// counts), as long as the two cuts agree on the rest (the cut keeps little that Vision calls
    /// background): Vision's subject often reaches into a gap of background inside a graphic (the slot
    /// between a pen's clip and its body, Kika 2026-10-25), and the color cut is right to clear it. A
    /// screenshot of a whole screen, where the color cut keeps buttons and bars Vision leaves out, keeps
    /// Vision's cut as before (A/B over all test pictures, 25 Oct).
    static func keepsSubject(_ flat: CGImage, sureOf mask: CGImage, scene: FlatScene? = nil) -> Bool {
        guard let cut = Pixels(flat), mask.width == cut.width, mask.height == cut.height else { return false }
        var vision = [UInt8](repeating: 0, count: mask.width * mask.height)
        let drawn = vision.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: mask.width, height: mask.height, bitsPerComponent: 8,
                                      bytesPerRow: mask.width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(mask, in: CGRect(x: 0, y: 0, width: mask.width, height: mask.height))
            return true
        }
        guard drawn else { return false }
        var sure = 0, lost = 0, backgroundColored = 0, kept = 0, keptOutside = 0
        for i in vision.indices {
            let clear = cut.bytes[i * 4 + 3] == 0
            if !clear { kept += 1; if vision[i] < 25 { keptOutside += 1 } }
            guard vision[i] >= 230 else { continue }
            sure += 1
            guard clear else { continue }
            if let scene, distance(scene.s.color(i), scene.bg) <= 2 * scene.near { backgroundColored += 1 } else { lost += 1 }
        }
        if Double(keptOutside) > Double(kept) * 0.15 { lost += backgroundColored }
        return Double(lost) <= Double(sure) * 0.002
    }

    // MARK: Flat backgrounds (the sharp-edge fix)

    /// Border pixels this close to the background color (largest channel difference, 0-255) count as it.
    static let flatTolerance = 6
    /// Share of border pixels that must be the background color for the image to count as flat.
    /// A photo's "white" studio wall has grain and falloff and stays below this.
    static let flatShare = 0.85

    /// A pixel buffer, 4 bytes a pixel (RGBA, premultiplied), rows top to bottom, in the image's own
    /// color space (an iPhone screenshot is Display P3; sRGB would clip its colors).
    struct Pixels {
        var width: Int
        var height: Int
        var bytes: [UInt8]
        let space: CGColorSpace

        init?(_ image: CGImage) {
            width = image.width
            height = image.height
            space = if let own = image.colorSpace, own.model == .rgb, own.supportsOutput { own }
                    else { CGColorSpace(name: CGColorSpace.sRGB)! }
            bytes = [UInt8](repeating: 0, count: width * height * 4)
            let ok = bytes.withUnsafeMutableBytes { [width, height, space] buf -> Bool in
                guard let ctx = CGContext(data: buf.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            if !ok { return nil }
        }

        func color(_ i: Int) -> SIMD4<Int32> {
            let o = i * 4
            return SIMD4(Int32(bytes[o]), Int32(bytes[o + 1]), Int32(bytes[o + 2]), Int32(bytes[o + 3]))
        }

        /// The pixels as 4-byte colors, for the long loops (`wide` turns one into numbers to add up).
        func withColors<R>(_ body: (UnsafeBufferPointer<SIMD4<UInt8>>) -> R) -> R {
            bytes.withUnsafeBufferPointer { $0.withMemoryRebound(to: SIMD4<UInt8>.self, body) }
        }
    }

    static func distance(_ a: SIMD4<Int32>, _ b: SIMD4<Int32>) -> Int32 {
        let d = a &- b
        return max(max(abs(d.x), abs(d.y)), max(abs(d.z), abs(d.w)))
    }

    /// The same distance between two 4-byte colors.
    static func distance(_ a: SIMD4<UInt8>, _ b: SIMD4<UInt8>) -> Int32 {
        Int32((pointwiseMax(a, b) &- pointwiseMin(a, b)).max())
    }

    static func wide(_ c: SIMD4<UInt8>) -> SIMD4<Int32> { SIMD4<Int32>(truncatingIfNeeded: c) }

    /// The background color when the image's border is one flat color, else nil.
    static func flatBackground(_ px: Pixels) -> SIMD4<Int32>? {
        let w = px.width, h = px.height
        guard w >= 8, h >= 8 else { return nil }
        var border: [Int] = []
        border.reserveCapacity(2 * (w + h))
        for x in 0..<w { border.append(x); border.append((h - 1) * w + x) }
        for y in 1..<(h - 1) { border.append(y * w); border.append(y * w + w - 1) }
        // The median of each channel: the subject touching one edge does not move it.
        var channels = [[Int32]](repeating: [], count: 4)
        for i in border { let c = px.color(i); for k in 0..<4 { channels[k].append(c[k]) } }
        let median = SIMD4<Int32>(
            channels[0].sorted()[border.count / 2], channels[1].sorted()[border.count / 2],
            channels[2].sorted()[border.count / 2], channels[3].sorted()[border.count / 2])
        let close = border.reduce(0) { $0 + (distance(px.color($1), median) <= Int32(flatTolerance) ? 1 : 0) }
        if Double(close) / Double(border.count) >= flatShare { return median }
        return flatSides(px)
    }

    /// A window that runs off two sides of a screenshot covers half the border (Kika's Mac and Shopify
    /// windows, 2026-10-14). Then two whole sides of one and the same color are enough; no photo of
    /// Kika's test set has that.
    static func flatSides(_ px: Pixels) -> SIMD4<Int32>? {
        let w = px.width, h = px.height
        let sides: [[Int]] = [Array(0..<w), (0..<w).map { (h - 1) * w + $0 }, (0..<h).map { $0 * w }, (0..<h).map { $0 * w + w - 1 }]
        var flat: [SIMD4<Int32>] = []
        for side in sides {
            var channels = [[Int32]](repeating: [], count: 4)
            for i in side { let c = px.color(i); for k in 0..<4 { channels[k].append(c[k]) } }
            let median = SIMD4<Int32>(channels[0].sorted()[side.count / 2], channels[1].sorted()[side.count / 2],
                                      channels[2].sorted()[side.count / 2], channels[3].sorted()[side.count / 2])
            let close = side.reduce(0) { $0 + (distance(px.color($1), median) <= Int32(flatTolerance) ? 1 : 0) }
            if Double(close) / Double(side.count) >= 0.95 { flat.append(median) }
        }
        for a in flat.indices {
            let same = flat.filter { distance($0, flat[a]) <= Int32(flatTolerance) }
            if same.count >= 2 { return flat[a] }
        }
        return nil
    }

    /// What both color cuts of a picture share (the one without Vision's subject and the one with it):
    /// the pixels, the JPEG-cleaned copy, the walls and the background found from the border. Made
    /// once; the cut with Vision's subject starts from it again instead of doing it all a second time.
    /// Memory (review 20 Oct): the pixels were 16 bytes each, every step made twice, and a 4096 px
    /// screenshot needed about 930 MB; now 4 bytes a pixel and one bool a pixel for each mark.
    struct FlatScene {
        let px: Pixels
        /// The JPEG-cleaned copy.
        let s: Pixels
        let bg: SIMD4<Int32>
        let near: Int32
        let bgSum: Double
        let wall: [Bool]
        let like: [Bool]
        let isBG: [Bool]
    }

    /// Cuts by color when the background is flat; nil when it is not (then Vision does it).
    /// `softEdges`: the edges fade over several pixels, as in a photo, where Vision's edge is better.
    /// Redesigned after the team review of 2026-10-14 (`docs/cutter-review/2026-10-14/`): the background
    /// stops only at real edges, measured in 2D on a JPEG-cleaned copy, never at a step size, a distance
    /// or a darkest point; leftovers are judged with Vision's subject (`vision`) when there is one.
    /// Also nil when the task is cancelled: it looks between stages and every 256 rows (review 20 Oct).
    static func flatCut(_ image: CGImage, vision: CGImage? = nil) -> (image: CGImage, softEdges: Bool)? {
        flatScene(image).flatMap { flatCut($0, vision: vision) }
    }

    /// The first half of the color cut: the background, from the border inward. Nil when the background
    /// is not flat (or the task is cancelled).
    static func flatScene(_ image: CGImage) -> FlatScene? {
        guard let px = Pixels(image), let bg = flatBackground(px), !Task.isCancelled else { return nil }
        let w = px.width, h = px.height, n = w * h
        guard w >= 8, h >= 8 else { return nil }
        let s = despeckle(px)
        guard !Task.isCancelled else { return nil }

        // How noisy the background is (a PNG: 0-1, a JPEG: a few levels), measured on the border.
        // Every tolerance below is a multiple of it instead of a number fitted to one picture.
        var steps: [Int32] = []
        for x in 1..<w { steps.append(distance(s.color(x), s.color(x - 1))); steps.append(distance(s.color((h - 1) * w + x), s.color((h - 1) * w + x - 1))) }
        for y in 1..<h { steps.append(distance(s.color(y * w), s.color((y - 1) * w))); steps.append(distance(s.color(y * w + w - 1), s.color((y - 1) * w + w - 1))) }
        steps.sort()
        let noise = steps[steps.count * 3 / 4]
        let near = max(8, 3 * noise), wallStep = max(16, 6 * noise)

        // An edge is a real one when the colors two pixels apart, across the pixel, differ by more than
        // `wallStep` in any of four directions. A soft shadow or a gradient changes far more slowly.
        // A 1 px line (a card's thin border) is a wall too: on the original picture it stands out from
        // both sides; the JPEG-cleaned copy would have smoothed it away.
        // The outermost rows count too (neighbors past the edge are the edge pixel itself): a run along
        // the border must stop at a window that runs off it (Kika's Mac window).
        var wall = [Bool](repeating: false, count: n)
        s.withColors { s in px.withColors { o in wall.withUnsafeMutableBufferPointer { wall in
            for y in 0..<h {
                if y % 256 == 0, Task.isCancelled { break }
                for x in 0..<w {
                    let i = y * w + x
                    for (dx, dy) in [(1, 0), (0, 1), (1, 1), (-1, 1)] {
                        let a = min(max(y - dy, 0), h - 1) * w + min(max(x - dx, 0), w - 1)
                        let b = min(max(y + dy, 0), h - 1) * w + min(max(x + dx, 0), w - 1)
                        if distance(s[a], s[b]) > wallStep { wall[i] = true; break }
                        if a != i, b != i, distance(o[i], o[a]) > wallStep, distance(o[i], o[b]) > wallStep,
                           distance(o[a], o[b]) * 2 < wallStep { wall[i] = true; break }
                    }
                }
            }
        } } }
        guard !Task.isCancelled else { return nil }

        // Background-like: the background color, or a shade or tint of it (a shadow, a vignette, a lighter
        // or darker band): the same color scaled, within `near`, and not too far from it.
        let bgD = SIMD3<Double>(Double(bg.x), Double(bg.y), Double(bg.z))
        let bgSum = bgD.sum()
        func backgroundLike(_ c: SIMD4<Int32>) -> Bool {
            if distance(c, bg) <= near { return true }
            guard abs(c.w - bg.w) <= 2, bgSum > 0, distance(c, bg) <= 160 else { return false }
            let cD = SIMD3<Double>(Double(c.x), Double(c.y), Double(c.z))
            let k = cD.sum() / bgSum
            guard k <= 1.25 else { return false }
            let off = cD - k * bgD
            return max(abs(off.x), max(abs(off.y), abs(off.z))) <= Double(near)
        }

        let like = s.withColors { s in (0..<n).map { backgroundLike(wide(s[$0])) } }

        // 1. The background: joined to the border, background-like, never crossing a wall. Each side is
        //    seeded only from its corners inward (a light screen boxed in by a phone's frame at the
        //    bottom edge is the subject's inside), through background and its shadows.
        var isBG = [Bool](repeating: false, count: n)
        var queue: [Int32] = []
        queue.reserveCapacity(n / 4)
        func seedSide(_ count: Int, _ index: (Int) -> Int) {
            for (start, end, by) in [(0, count, 1), (count - 1, -1, -1)] {
                for k in stride(from: start, to: end, by: by) {
                    let i = index(k)
                    // A run starts on the background color itself (a dark window covering a corner is a
                    // shade of a gray background too, Kika's Mac window), then may go on through shadow.
                    guard !wall[i], k == start ? distance(s.color(i), bg) <= near : like[i] else { break }
                    if !isBG[i] { isBG[i] = true; queue.append(Int32(i)) }
                }
            }
        }
        seedSide(w) { $0 }
        seedSide(w) { (h - 1) * w + $0 }
        seedSide(h) { $0 * w }
        seedSide(h) { $0 * w + w - 1 }
        var head = 0
        while head < queue.count {
            if head % 65536 == 0, Task.isCancelled { return nil }
            let i = Int(queue[head]), x = i % w, y = i / w
            head += 1
            for (j, inside) in [(i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)] {
                guard inside, !isBG[j], !wall[j], like[j], distance(s.color(j), s.color(i)) <= near else { continue }
                isBG[j] = true
                queue.append(Int32(j))
            }
        }
        queue = []
        // The wall pixels right at the background's edge that are background-like themselves (the far
        // side of a shadow's ring, JPEG dust on a corner) go with it when they lean toward the background.
        for _ in 0..<2 {
            var flip: [Int] = []
            for y in 1..<(h - 1) {
                for x in 1..<(w - 1) {
                    let i = y * w + x
                    guard !isBG[i], like[i] else { continue }
                    let around = (isBG[i - 1] ? 1 : 0) + (isBG[i + 1] ? 1 : 0) + (isBG[i - w] ? 1 : 0) + (isBG[i + w] ? 1 : 0)
                    if around >= 3 { flip.append(i) }
                }
            }
            for i in flip { isBG[i] = true }
        }
        guard !Task.isCancelled else { return nil }
        return FlatScene(px: px, s: s, bg: bg, near: near, bgSum: bgSum, wall: wall, like: like, isBG: isBG)
    }

    /// The second half of the color cut: leftovers (judged with Vision's subject when there is one,
    /// hard shadows without it), then the edge.
    static func flatCut(_ scene: FlatScene, vision: CGImage? = nil) -> (image: CGImage, softEdges: Bool)? {
        let px = scene.px, s = scene.s, bg = scene.bg, near = scene.near, bgSum = scene.bgSum
        let wall = scene.wall, like = scene.like
        var isBG = scene.isBG
        let w = px.width, h = px.height, n = w * h

        // 2. Leftovers Vision calls background: a part of the kept picture that Vision gives nothing to,
        //    that is background-like and smooth inside (a decoration behind mockups, a hard shadow block,
        //    a dot) goes. A part with its own detail stays (a phone that Vision skipped for the cat on its
        //    screen), and without Vision nothing is dropped.
        if let vision, let sure = gray(vision), vision.width == w, vision.height == h {
            var seen = [Bool](repeating: false, count: n)
            // The part being judged, marked here and cleared after (a Set of a big part took far more).
            var inPart = [Bool](repeating: false, count: n)
            for start in 0..<n where !isBG[start] && !seen[start] && sure[start] < 26 {
                if Task.isCancelled { return nil }
                var part = [Int32(start)], next = 0
                seen[start] = true
                inPart[start] = true
                while next < part.count {
                    let i = Int(part[next]), x = i % w, y = i / w
                    next += 1
                    for dy in -1...1 { for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                        let j = ny * w + nx
                        if !isBG[j] && !seen[j] && sure[j] < 26 { seen[j] = true; inPart[j] = true; part.append(Int32(j)) }
                    } }
                }
                // Detail inside: walls more than 2 px away from the part's own outline.
                var alike = 0, detail = 0
                for p in part {
                    let i = Int(p)
                    if like[i] { alike += 1 }
                    guard wall[i] else { continue }
                    let x = i % w, y = i / w
                    var rim = false
                    for dy in -2...2 where !rim { for dx in -2...2 where !rim {
                        let nx = x + dx, ny = y + dy
                        if nx < 0 || ny < 0 || nx >= w || ny >= h || !inPart[ny * w + nx] { rim = true }
                    } }
                    if !rim { detail += 1 }
                }
                var drop = alike * 10 >= part.count * 9 && detail * 100 <= part.count
                // A small piece standing alone, far from everything else kept (a decorative dot), goes too.
                // A caption's letter has its neighbors close by and stays.
                if !drop && part.count <= n / 2000 {
                    let reach = max(12, min(w, h) / 40)
                    var alone = true
                    for p in part where alone {
                        let x = Int(p) % w, y = Int(p) / w
                        for dy in stride(from: -reach, through: reach, by: 2) where alone {
                            for dx in stride(from: -reach, through: reach, by: 2) {
                                let nx = x + dx, ny = y + dy
                                guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                                let j = ny * w + nx
                                if !isBG[j] && !inPart[j] { alone = false; break }
                            }
                        }
                    }
                    drop = alone
                }
                for p in part { inPart[Int(p)] = false; if drop { isBG[Int(p)] = true } }
            }
        }

        // Without Vision: a hard shadow. A smooth part, darker than the background and of its color,
        //    lying between the background and something that is not background-like (the window that
        //    casts it), and thin (a shadow is a strip beside what casts it; a dark window's inside is wide
        //    and open, Kika's dashboard), goes with its own outline. A gray card on its own touches only
        //    background: it stays.
        if vision == nil {
            var seen = [Bool](repeating: false, count: n)
            func darker(_ i: Int) -> Bool { let c = s.color(i); return like[i] && Double(c.x + c.y + c.z) < bgSum - Double(near) }
            // How deep inside such a darker part each pixel sits (city-block distance to its outline).
            var depth = [Int32](repeating: 0, count: n)
            for i in 0..<n where !isBG[i] && !wall[i] && darker(i) { depth[i] = Int32.max / 2 }
            for y in 0..<h { for x in 0..<w where depth[y * w + x] > 0 {
                let i = y * w + x
                depth[i] = min(depth[i], (x > 0 ? depth[i - 1] : 0) + 1, (y > 0 ? depth[i - w] : 0) + 1)
            } }
            guard !Task.isCancelled else { return nil }
            for y in stride(from: h - 1, through: 0, by: -1) { for x in stride(from: w - 1, through: 0, by: -1) where depth[y * w + x] > 0 {
                let i = y * w + x
                depth[i] = min(depth[i], (x < w - 1 ? depth[i + 1] : 0) + 1, (y < h - 1 ? depth[i + w] : 0) + 1)
            } }
            let thin = Int32(max(8, min(w, h) / 50))
            for start in 0..<n where !isBG[start] && !seen[start] && !wall[start] && darker(start) {
                if Task.isCancelled { return nil }
                var part = [Int32(start)], next = 0
                seen[start] = true
                while next < part.count {
                    let i = Int(part[next]), x = i % w, y = i / w
                    next += 1
                    for (j, inside) in [(i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)] {
                        guard inside, !isBG[j], !seen[j], !wall[j], darker(j) else { continue }
                        seen[j] = true
                        part.append(Int32(j))
                    }
                }
                guard part.count >= 16, part.allSatisfy({ depth[Int($0)] <= thin }) else { continue }
                // Its outline: the wall pixels around it that are darker background-like too.
                var touchesBG = false, touchesSubject = false
                var outline: [Int32] = []
                for p in part {
                    let x = Int(p) % w, y = Int(p) / w
                    for dy in -3...3 { for dx in -3...3 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                        let j = ny * w + nx
                        if isBG[j] { touchesBG = true }
                        else if !like[j] { touchesSubject = true }
                        else if wall[j] && abs(dx) <= 2 && abs(dy) <= 2 && !seen[j] { seen[j] = true; outline.append(Int32(j)) }
                    } }
                }
                if touchesBG && touchesSubject { for i in part { isBG[Int(i)] = true }; for i in outline { isBG[Int(i)] = true } }
            }
        }

        let bgCount = isBG.reduce(0) { $0 + ($1 ? 1 : 0) }
        guard bgCount > 0, bgCount < n - n / 200, !Task.isCancelled else { return nil }

        // 3. The edge: only kept pixels touching the background are mixes (the background is never
        //    brought back). Each gets the see-through it really had: how far it sits from the background
        //    just outside toward the subject color just inside, and lighter than the background means none.
        var band = [Bool](repeating: false, count: n)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                guard !isBG[i] else { continue }
                var touches = false
                for dy in -1...1 where !touches { for dx in -1...1 where !touches {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0, ny >= 0, nx < w, ny < h, isBG[ny * w + nx] { touches = true }
                } }
                band[i] = touches
            }
        }
        // Written straight into the picture's own memory: no second copy for the finished image.
        guard let canvas = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                     space: px.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              canvas.bytesPerRow == w * 4, let data = canvas.data else { return nil }
        let out = data.bindMemory(to: UInt8.self, capacity: n * 4)
        px.bytes.withUnsafeBufferPointer { out.update(from: $0.baseAddress!, count: n * 4) }
        for y in 0..<h {
            if y % 256 == 0, Task.isCancelled { return nil }
            for x in 0..<w {
                let i = y * w + x, o = i * 4
                if isBG[i] { out[o] = 0; out[o + 1] = 0; out[o + 2] = 0; out[o + 3] = 0; continue }
                guard band[i] else { continue }
                var bSum = SIMD4<Double>(repeating: 0), bN = 0.0
                var fSum = SIMD4<Double>(repeating: 0), fN = 0.0
                var strongest = SIMD4<Double>(repeating: 0), strongestD: Int32 = -1
                for dy in -2...2 { for dx in -2...2 {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                    let j = ny * w + nx
                    let c = SIMD4<Double>(s.color(j))
                    if isBG[j] { bSum += c; bN += 1 }
                    else if !band[j] { fSum += c; fN += 1 }
                    else { let d = distance(s.color(j), bg); if d > strongestD { strongestD = d; strongest = c } }
                } }
                let p = SIMD4<Double>(px.color(i))
                // The background right outside, and the subject right inside. A 1-2 px line has no solid
                // pixel: its strongest pixel nearby stands for the full-strength line color.
                let b = bN > 0 ? bSum / bN : SIMD4<Double>(bg)
                let f = fN > 0 ? fSum / fN : (strongestD >= 0 ? strongest : p)
                let fb = f - b, pb = p - b
                let len = (fb * fb).sum()
                var a = 1.0
                if len > 9 {
                    let t = (pb * fb).sum() / len
                    let off = pb - t * fb
                    let miss = max(max(abs(off.x), abs(off.y)), max(abs(off.z), abs(off.w)))
                    // On the line from background to subject color: a mix. Off it (a window's own dark
                    // border): solid. Past the background, away from the subject (JPEG rim): background.
                    if miss <= Double(near) + 6 { a = t < 1.05 ? min(max(t, 0), 1) : 1 }
                }
                if a < 0.05 { out[o] = 0; out[o + 1] = 0; out[o + 2] = 0; out[o + 3] = 0; continue }
                if a >= 0.999 { continue }
                // Unmix the background out of the edge color, so no light or dark rim is left.
                let fg = (p - (1 - a) * b) / a
                let alpha = a * f.w / 255
                for k in 0..<3 { out[o + k] = UInt8(min(max(fg[k] / max(f.w, 1) * 255 * alpha, 0), 255).rounded()) }
                out[o + 3] = UInt8(min(max(alpha * 255, 0), 255).rounded())
            }
        }
        let soft = softEdges(px, bg: bg) { out[$0 * 4 + 3] == 0 }
        guard let made = canvas.makeImage(), !Task.isCancelled else { return nil }
        return (made, soft)
    }

    /// A JPEG-cleaned copy: each channel kept within the middle three of its 3x3 neighborhood. One- and
    /// two-pixel JPEG ringing goes; straight and round edges stay where they are (Argon, 2026-10-14).
    /// All four channels are sorted at once with a fixed network of min/max steps (fast enough for 12 MP).
    static func despeckle(_ px: Pixels) -> Pixels {
        let w = px.width, h = px.height
        var out = px
        // The 25 compare-exchange steps that sort 9 values.
        let network: [(Int, Int)] = [(0, 1), (3, 4), (6, 7), (1, 2), (4, 5), (7, 8), (0, 1), (3, 4), (6, 7), (0, 3), (3, 6),
                                     (0, 3), (1, 4), (4, 7), (1, 4), (2, 5), (5, 8), (2, 5), (1, 3), (5, 7), (2, 6), (4, 6),
                                     (2, 4), (2, 3), (5, 6)]
        px.withColors { c in
            out.bytes.withUnsafeMutableBufferPointer { ob in ob.withMemoryRebound(to: SIMD4<UInt8>.self) { o in
                withUnsafeTemporaryAllocation(of: SIMD4<UInt8>.self, capacity: 9) { v in
                    for y in 0..<h {
                        // Cancelled: the rest is left as it was; the caller looks again and stops.
                        if y % 256 == 0, Task.isCancelled { break }
                        let rows = (max(0, y - 1) * w, y * w, min(h - 1, y + 1) * w)
                        for x in 0..<w {
                            let xs = (max(0, x - 1), x, min(w - 1, x + 1))
                            v[0] = c[rows.0 + xs.0]; v[1] = c[rows.0 + xs.1]; v[2] = c[rows.0 + xs.2]
                            v[3] = c[rows.1 + xs.0]; v[4] = c[rows.1 + xs.1]; v[5] = c[rows.1 + xs.2]
                            v[6] = c[rows.2 + xs.0]; v[7] = c[rows.2 + xs.1]; v[8] = c[rows.2 + xs.2]
                            for (a, b) in network {
                                let lo = pointwiseMin(v[a], v[b]), hi = pointwiseMax(v[a], v[b])
                                v[a] = lo; v[b] = hi
                            }
                            let me = c[rows.1 + x]
                            var kept = pointwiseMin(pointwiseMax(me, v[3]), v[5])
                            kept.w = me.w
                            o[rows.1 + x] = kept
                        }
                    }
                }
            } }
        }
        return out
    }

    /// A grayscale image's bytes, rows top to bottom.
    static func gray(_ image: CGImage) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height)
        let ok = bytes.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return ok ? bytes : nil
    }

    /// True when most edges take 3 or more pixels to reach the subject's color: a photo's lens blur,
    /// fur or an old feathered cutout. Screenshots and graphics are 0.6 at most, photos 0.9 and up
    /// (Kika's test images, 2026-10-14).
    static func softEdges(_ px: Pixels, bg: SIMD4<Int32>, clear: (Int) -> Bool) -> Bool {
        let w = px.width, h = px.height
        guard w > 16, h > 16 else { return false }
        var soft = 0, all = 0
        for y in 8..<(h - 8) {
            if y % 256 == 0, Task.isCancelled { return false }
            for x in 8..<(w - 8) {
                let i = y * w + x
                guard !clear(i) else { continue }
                for d in [1, -1, w, -w] where clear(i - d) {
                    // Walk in from the edge until the color is 90% of the way to the subject 6 px in.
                    let far = distance(px.color(i + 6 * d), bg)
                    guard far > 60 else { continue }
                    var k = 0
                    while k < 7, distance(px.color(i + k * d), bg) * 10 < far * 9 { k += 1 }
                    all += 1
                    if k >= 3 { soft += 1 }
                }
            }
        }
        // Too few edges strong enough to measure is no proof of softness: Kika's dark Mac window on gray
        // has one (2026-10-20). Kika's soft photos have at least one for every 10 px of width plus height.
        return all * 20 >= w + h && Double(soft) > Double(all) * 0.8
    }

    // MARK: Windows and panels (screenshots Vision finds no subject in)

    /// The biggest window, sheet, card or popover in the image, cut out on its own with its round
    /// corners, and where it sits (pixels, top-left origin); nil when there is none (at least 15% of
    /// the image, not the whole of it).
    static func panelCut(_ image: CGImage) -> (image: CGImage, frame: CGRect)? {
        guard let px = Pixels(image), let found = biggestRectangle(image) else { return nil }
        let rect = refine(found, in: px)
        guard rect.width >= 16, rect.height >= 16 else { return nil }
        let radius = cornerRadius(rect, in: px)
        let w = Int(rect.width), h = Int(rect.height)
        guard let part = image.cropping(to: rect),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: px.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Half a pixel in, so the line where the window meets the background does not stay as a rim.
        let shape = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: 0.5, dy: 0.5)
        ctx.addPath(CGPath(roundedRect: shape, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        ctx.draw(part, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let made = ctx.makeImage() else { return nil }
        return (made, CGRect(x: rect.minX, y: rect.minY, width: CGFloat(w), height: CGFloat(h)))
    }

    /// Vision's rectangles, the biggest one in pixels (top-left origin).
    static func biggestRectangle(_ image: CGImage, smallest: Double = 0.15) -> CGRect? {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 8
        request.minimumAspectRatio = 0.1
        request.maximumAspectRatio = 1
        request.minimumSize = 0.2
        request.quadratureTolerance = 15
        request.minimumConfidence = 0.5
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let w = Double(image.width), h = Double(image.height)
        let frame = CGRect(x: 0, y: 0, width: w, height: h)
        // A tilted rectangle's box can reach past the picture's edge: kept inside it, or reading
        // its pixels would run off the end (a crash, found in Kartina by Argon's review 2026-10-16).
        let rects = (request.results ?? []).map { r -> CGRect in
            let b = r.boundingBox
            return CGRect(x: (b.minX * w).rounded(), y: ((1 - b.maxY) * h).rounded(),
                          width: (b.width * w).rounded(), height: (b.height * h).rounded()).intersection(frame)
        }.filter { !$0.isNull && !$0.isEmpty }
        let area = w * h
        return rects
            .filter { $0.width * $0.height >= area * smallest && $0.width * $0.height <= area * 0.97 }
            .max { $0.width * $0.height < $1.width * $1.height }
    }

    /// Each side moved (up to 10 px) to the strongest color step, where the window really ends
    /// (Vision fits its box inside round corners, a few pixels short of the window's edge).
    static func refine(_ box: CGRect, in px: Pixels) -> CGRect {
        let w = px.width, h = px.height
        // Only pixels inside the picture are read, whatever box comes in.
        let r = box.intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
        guard !r.isNull, r.width >= 2, r.height >= 2 else { return .zero }
        func step(row y: Int, from x0: Int, to x1: Int) -> Int32 {
            guard y > 0, y < h else { return -1 }
            var sum: Int32 = 0
            for x in stride(from: x0, to: x1, by: 2) { sum += distance(px.color(y * w + x), px.color((y - 1) * w + x)) }
            return sum
        }
        func step(column x: Int, from y0: Int, to y1: Int) -> Int32 {
            guard x > 0, x < w else { return -1 }
            var sum: Int32 = 0
            for y in stride(from: y0, to: y1, by: 2) { sum += distance(px.color(y * w + x), px.color(y * w + x - 1)) }
            return sum
        }
        // The middle 60% of each side: corners and a popover's arrow stay out of it.
        let x0 = Int(r.minX + r.width * 0.2), x1 = Int(r.maxX - r.width * 0.2)
        let y0 = Int(r.minY + r.height * 0.2), y1 = Int(r.maxY - r.height * 0.2)
        func best(_ start: Int, _ score: (Int) -> Int32) -> Int {
            (start - 10...start + 10).max { score($0) < score($1) } ?? start
        }
        let top = best(Int(r.minY)) { step(row: $0, from: x0, to: x1) }
        let bottom = best(Int(r.maxY)) { step(row: $0, from: x0, to: x1) }
        let left = best(Int(r.minX)) { step(column: $0, from: y0, to: y1) }
        let right = best(Int(r.maxX)) { step(column: $0, from: y0, to: y1) }
        let out = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        return out.intersection(CGRect(x: 0, y: 0, width: w, height: h))
    }

    /// The round corners' radius: how far in along the diagonal each corner turns into the window,
    /// the middle of the four (a popover's arrow or a cut-off corner does not decide it).
    static func cornerRadius(_ r: CGRect, in px: Pixels, share: CGFloat = 1.0 / 6) -> CGFloat {
        let w = px.width
        let x0 = Int(r.minX), y0 = Int(r.minY), x1 = Int(r.maxX) - 1, y1 = Int(r.maxY) - 1
        let limit = Int(min(r.width, r.height) * share)
        // Inside: the window's own color just in from each side's middle; outside: just beyond the corner.
        func median(_ cs: [SIMD4<Int32>]) -> SIMD4<Int32> {
            func m(_ k: Int) -> Int32 { cs.map { $0[k] }.sorted()[cs.count / 2] }
            return SIMD4(m(0), m(1), m(2), m(3))
        }
        let mx = (x0 + x1) / 2, my = (y0 + y1) / 2
        let inside = median([px.color((y0 + 3) * w + mx), px.color((y1 - 3) * w + mx), px.color(my * w + x0 + 3), px.color(my * w + x1 - 3)])
        var steps: [Int] = []
        for (cx, cy, dx, dy) in [(x0, y0, 1, 1), (x1, y0, -1, 1), (x0, y1, 1, -1), (x1, y1, -1, -1)] {
            let outsideX = cx - dx, outsideY = cy - dy
            guard outsideX >= 0, outsideY >= 0, outsideX < px.width, outsideY < px.height else { continue }
            let outside = px.color(outsideY * w + outsideX)
            var k = 0
            while k < limit {
                let c = px.color((cy + dy * k) * w + cx + dx * k)
                if distance(c, inside) < distance(c, outside) { break }
                k += 1
            }
            steps.append(k)
        }
        guard !steps.isEmpty else { return 0 }
        let s = Double(steps.sorted()[steps.count / 2])
        // On a round corner of radius r the arc is r(1 - 1/sqrt 2) in along the diagonal.
        return CGFloat(min(s / (1 - 1 / 2.squareRoot()), Double(limit)))
    }

    // MARK: Sharp shapes on busy backgrounds (1.0.4)

    /// Vision's subject, when it is a crisp rounded rectangle (an app icon, a window, a card): the rectangle
    /// found in and around Vision's box, each side moved to the picture's own strongest step, cut with its
    /// own round corners. Nil unless they all agree: Vision covers most of the shape, Vision's subject hardly
    /// reaches past it (a person holding a phone is not the phone) and has no second thing beside it, the
    /// corners match Vision's outline, and every side is a real step on most of its middle (a soft or
    /// ragged outline is not a shape). Photos of products stay on Vision's path (A/B, 25 Oct).
    static func shapeCut(_ image: CGImage, mask: CGImage) -> (image: CGImage, frame: CGRect)? {
        guard let px = Pixels(image), let sure = gray(mask), mask.width == px.width, mask.height == px.height,
              let (blob, member) = biggestPart(sure, w: px.width, h: px.height), !Task.isCancelled else { return nil }
        let w = px.width, h = px.height
        // Two guesses at the shape: Vision's biggest part, each side moved to the picture's strongest step;
        // and Vision's rectangles in a crop a little bigger than that part.
        var guesses = [refine(blob, in: px)]
        let pad = CGFloat(Int(max(blob.width, blob.height)) / 8)
        let area = blob.insetBy(dx: -pad, dy: -pad).intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
        if let crop = image.cropping(to: area), let found = biggestRectangle(crop, smallest: 0.3) {
            guesses.append(refine(found.offsetBy(dx: area.minX, dy: area.minY), in: px))
        }
        for rect in guesses where rect.width >= 32 && rect.height >= 32 {
            let radius = cornerRadius(rect, in: px, share: 1.0 / 3)
            // The shape as a mask, to compare with Vision's subject.
            var inside = [UInt8](repeating: 0, count: w * h)
            let drawn = inside.withUnsafeMutableBytes { buf -> Bool in
                guard let c = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                c.setFillColor(gray: 1, alpha: 1)
                c.addPath(CGPath(roundedRect: CGRect(x: rect.minX, y: CGFloat(h) - rect.maxY, width: rect.width, height: rect.height),
                                 cornerWidth: radius, cornerHeight: radius, transform: nil))
                c.fillPath()
                return true
            }
            guard drawn, !Task.isCancelled else { return nil }
            var shape = 0, covered = 0, past = 0, other = 0
            for i in 0..<(w * h) {
                if inside[i] >= 128 { shape += 1; if sure[i] >= 128 { covered += 1 } } else if sure[i] >= 128 { past += 1; if !member[i] { other += 1 } }
            }
            // The corners: Vision's own outline there against the shape's round corners (a box photographed
            // from above has a top face, a sharp-cornered box no round corners).
            var cornerBoth = 0, cornerEither = 0
            let k = Int(max(radius, 8))
            for (cx, cy) in [(Int(rect.minX), Int(rect.minY)), (Int(rect.maxX) - k, Int(rect.minY)), (Int(rect.minX), Int(rect.maxY) - k), (Int(rect.maxX) - k, Int(rect.maxY) - k)] {
                for y in max(0, cy)..<min(h, cy + k) { for x in max(0, cx)..<min(w, cx + k) {
                    let a = inside[y * w + x] >= 128, b = sure[y * w + x] >= 128
                    if a && b { cornerBoth += 1 }
                    if a || b { cornerEither += 1 }
                } }
            }
            let corners = cornerEither > 0 ? Double(cornerBoth) / Double(cornerEither) : 0
            // Vision covers most of the shape (80%: in a JPEG it bites into an icon), the shape is most of
            // Vision's subject (70%), Vision sees no other thing beside it (a perfume box with its bottle: the
            // bottle would go), the corners match Vision's own outline (a photographed box has a top face or
            // square corners), and every side is a real step.
            guard shape > 0, covered * 10 >= shape * 8, past * 7 <= shape * 3, other * 20 <= shape, corners >= 0.85,
                  crispSides(rect, in: px) else { continue }
            guard let part = image.cropping(to: rect) else { return nil }
            let cw = Int(rect.width), ch = Int(rect.height)
            var bytes = [UInt8](repeating: 0, count: cw * ch * 4)
            let made: CGImage? = bytes.withUnsafeMutableBytes { buf in
                guard let ctx = CGContext(data: buf.baseAddress, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: cw * 4,
                                          space: px.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                // On the shape's own outline: straight sides stay solid (Argon, 25 Oct).
                ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: cw, height: ch), cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.clip()
                ctx.draw(part, in: CGRect(x: 0, y: 0, width: cw, height: ch))
                // The outline pixels are a mix of the shape and the old background: they take the color
                // from 2 px inside, so no rim of the background stays (and none is brought back).
                let source = buf.bindMemory(to: UInt8.self)
                let copy = Array(source)
                for y in 0..<ch { for x in 0..<cw {
                    let i = (y * cw + x) * 4
                    guard copy[i + 3] > 0 else { continue }
                    let nearX = x < 2 || x >= cw - 2, nearY = y < 2 || y >= ch - 2
                    var edge = nearX || nearY
                    if !edge {
                        for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where copy[((y + dy) * cw + x + dx) * 4 + 3] == 0 { edge = true }
                    }
                    guard edge else { continue }
                    let sx = min(max(x + (x < cw / 2 ? 2 : -2), 0), cw - 1), sy = min(max(y + (y < ch / 2 ? 2 : -2), 0), ch - 1)
                    let j = (sy * cw + sx) * 4
                    guard copy[j + 3] == 255 else { continue }
                    let a = Int(copy[i + 3])
                    for k in 0..<3 { source[i + k] = UInt8(Int(copy[j + k]) * a / 255) }
                } }
                return ctx.makeImage()
            }
            guard let made else { return nil }
            return (made, CGRect(x: rect.minX, y: rect.minY, width: CGFloat(cw), height: CGFloat(ch)))
        }
        return nil
    }

    /// The box of Vision's biggest connected part (8 neighbors, sure pixels only), and which pixels are in it.
    static func biggestPart(_ sure: [UInt8], w: Int, h: Int) -> (box: CGRect, member: [Bool])? {
        guard let found = biggestPartBox(sure, w: w, h: h) else { return nil }
        var member = [Bool](repeating: false, count: w * h)
        var queue = [Int32(found.seed)]; member[found.seed] = true
        var next = 0
        while next < queue.count {
            let i = Int(queue[next]), x = i % w, y = i / w
            next += 1
            for dy in -1...1 { for dx in -1...1 where dx != 0 || dy != 0 {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                let j = ny * w + nx
                if sure[j] >= 128 && !member[j] { member[j] = true; queue.append(Int32(j)) }
            } }
        }
        return (found.box, member)
    }

    static func biggestPartBox(_ sure: [UInt8], w: Int, h: Int) -> (box: CGRect, seed: Int)? {
        var seen = [Bool](repeating: false, count: w * h)
        var best: (count: Int, box: CGRect, seed: Int)?
        var queue = [Int32]()
        for start in 0..<(w * h) where sure[start] >= 128 && !seen[start] {
            seen[start] = true
            queue.removeAll(keepingCapacity: true); queue.append(Int32(start))
            var next = 0, minX = w, minY = h, maxX = 0, maxY = 0
            while next < queue.count {
                let i = Int(queue[next]), x = i % w, y = i / w
                next += 1
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                for dy in -1...1 { for dx in -1...1 where dx != 0 || dy != 0 {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                    let j = ny * w + nx
                    if sure[j] >= 128 && !seen[j] { seen[j] = true; queue.append(Int32(j)) }
                } }
            }
            if queue.count > (best?.count ?? 0) {
                best = (queue.count, CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1), start)
            }
        }
        return best.map { ($0.box, $0.seed) }
    }

    /// Every side is a real step: across the side (2 px out, and 2 to 6 px in, past an icon's light rim)
    /// the colors differ clearly on at least 60% of the side's middle.
    static func crispSides(_ r: CGRect, in px: Pixels) -> Bool {
        let w = px.width, h = px.height
        let x0 = Int(r.minX), y0 = Int(r.minY), x1 = Int(r.maxX) - 1, y1 = Int(r.maxY) - 1
        func side(_ points: [(Int, Int, Int, Int)]) -> Bool {
            var strong = 0, total = 0
            for (ox, oy, ix, iy) in points {
                guard ox >= 0, oy >= 0, ox < w, oy < h else { continue }
                total += 1
                // The inward direction, one pixel at a time, from the 2 px point.
                let sx = (ix - ox).signum(), sy = (iy - oy).signum()
                let out = px.color(oy * w + ox)
                for k in 0...4 {
                    let x = ix + sx * k, y = iy + sy * k
                    guard x >= 0, y >= 0, x < w, y < h else { break }
                    if distance(out, px.color(y * w + x)) > 24 { strong += 1; break }
                }
            }
            return total > 0 && strong * 10 >= total * 6
        }
        let xs = Array(stride(from: x0 + (x1 - x0) / 5, to: x1 - (x1 - x0) / 5, by: 3))
        let ys = Array(stride(from: y0 + (y1 - y0) / 5, to: y1 - (y1 - y0) / 5, by: 3))
        return side(xs.map { ($0, y0 - 2, $0, y0 + 2) }) && side(xs.map { ($0, y1 + 2, $0, y1 - 2) })
            && side(ys.map { (x0 - 2, $0, x0 + 2, $0) }) && side(ys.map { (x1 + 2, $0, x1 - 2, $0) })
    }

    // MARK: Photos (the Vision path, unchanged)

    /// A grayscale mask the size of the photo: white where the subject is, black for the background.
    @concurrent static func mask(for image: CGImage) async throws -> CGImage {
        // Vision's subject model can't be stopped halfway, so a cut already cancelled never starts it.
        try Task.checkCancellation()
        let handler = ImageRequestHandler(image)
        guard let observation = try await handler.perform(GenerateForegroundInstanceMaskRequest()),
              !observation.allInstances.isEmpty else { throw CutError.noSubject }
        try Task.checkCancellation()
        let buffer = try observation.generateScaledMask(for: observation.allInstances, scaledToImageFrom: handler)
        let mask = CIImage(cvPixelBuffer: buffer)
        guard let gray = context.createCGImage(mask, from: mask.extent, format: .L8,
                                               colorSpace: CGColorSpaceCreateDeviceGray()) else {
            throw CutError.noSubject
        }
        return gray
    }

    /// The subject over a transparent background: Vision's mask with its edge laid onto the photo's lines,
    /// the photo borders repaired, and the edge colors cleaned so no halo of the old background stays.
    @concurrent static func compose(_ image: CGImage, mask: CGImage) async -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let photo = CIImage(cgImage: image)
        let extent = photo.extent
        let shortSide = min(extent.width, extent.height)
        let vision = repairBorders(CIImage(cgImage: mask), extent: extent, band: max(6, (shortSide * 0.004).rounded(.up)))
        // Vision's mask, made small again and grown back to full size along the photo's own lines: where
        // the photo has a clean edge (a tube, a bottle, a bike) the cut is crisp; where it is soft (fur,
        // curls) it stays soft. Replaced the 1 px pull-in and feather of 2026-10-01 (Kika's phone test of a
        // product photo, 2026-10-14: "why does it make the blur?").
        let small = vision.applyingFilter("CILanczosScaleTransform", parameters: [
            "inputScale": min(1, 768 / max(extent.width, extent.height)), "inputAspectRatio": 1])
        let matte = photo.applyingFilter("CIEdgePreserveUpsampleFilter", parameters: [
            "inputSmallImage": small, "inputSpatialSigma": 3, "inputLumaSigma": 0.15,
        ]).cropped(to: extent)

        let subject = cleanEdgeColors(photo, vision: vision, radius: shortSide * 0.006, extent: extent)
        let cut = subject.applyingFilter("CIBlendWithRedMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(),
            kCIInputMaskImageKey: matte,
        ])
        return context.createCGImage(cut, from: extent, format: .RGBA8, colorSpace: outputSpace)
    }

    private static func repairBorders(_ mask: CIImage, extent: CGRect, band: CGFloat) -> CIImage {
        mask.cropped(to: extent.insetBy(dx: band, dy: band)).clampedToExtent().cropped(to: extent)
    }

    /// The outer, mostly see-through rim still holds some of the old background (a light halo on dark,
    /// a dark one on light). Only that rim takes its color from the nearby subject; everything Vision is
    /// at least 60% sure of keeps its own pixels, so the edge stays as sharp as the photo.
    private static func cleanEdgeColors(_ photo: CIImage, vision: CIImage, radius: CGFloat, extent: CGRect) -> CIImage {
        // Spread the colors of the sure-subject pixels outward: blur them with their coverage as alpha,
        // then divide it back out (unpremultiply), which leaves a weighted average of nearby subject color.
        let core = remap(vision, from: 0.85, to: 0.98)
        let spread = photo
            .applyingFilter("CIBlendWithRedMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(),
                kCIInputMaskImageKey: core,
            ])
            .clampedToExtent()
            .applyingGaussianBlur(sigma: radius)
            .cropped(to: extent)
            .unpremultiplyingAlpha()
            .settingAlphaOne(in: extent)
        return photo.applyingFilter("CIBlendWithRedMask", parameters: [
            kCIInputBackgroundImageKey: spread,
            kCIInputMaskImageKey: remap(vision, from: 0.1, to: 0.6),
        ])
    }

    /// Stretches the matte so `low` becomes fully clear and `high` fully solid.
    private static func remap(_ matte: CIImage, from low: CGFloat, to high: CGFloat) -> CIImage {
        let k = 1 / (high - low)
        return matte.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: -low * k, y: -low * k, z: -low * k, w: 0),
        ]).applyingFilter("CIColorClamp")
    }
}
