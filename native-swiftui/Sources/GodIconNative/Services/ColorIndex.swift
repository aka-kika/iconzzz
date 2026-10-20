import AppKit
import Foundation

/// One of an icon's main colours, in OKLCH — a perceptual space, so equal
/// steps of hue look equally different and "near" colours really look near.
struct ColorSwatch: Codable, Hashable {
    /// Lightness 0…1.
    let L: Double
    /// Chroma: 0 is grey; icon colours run to about 0.3.
    let C: Double
    /// Hue in degrees.
    let h: Double
    /// Share of the icon's visible pixels, 0…1.
    var weight: Double
    let hex: String

    /// Black, grey or white — no hue worth matching on.
    var isNeutral: Bool { C < 0.05 }
}

/// What the colour bar (or a clicked swatch) is searching for.
enum ColorQuery: Equatable {
    /// The slider: this colour and its neighbours, closest first.
    case free(position: Double)
    /// A swatch clicked in the inspector: icons whose main colour is exactly this.
    case precise(ColorSwatch)
}

/// Every icon's colour profile — its main colours and how much of the icon each
/// covers — and the matching the colour bar uses. Profiles are cached in
/// ~/Library/Caches keyed by each image's revision, so only new or changed
/// icons are ever analysed again (the whole library takes about 6 s).
enum ColorIndex {

    // MARK: - Slider geometry

    /// The left end of the slider is a grey ramp, for the many icons with no
    /// colour at all; the rest is the hue circle.
    static let neutralShare = 0.12

    static func isNeutral(_ position: Double) -> Bool { position < neutralShare }
    static func lightness(at position: Double) -> Double { 0.1 + position / neutralShare * 0.85 }
    static func hue(at position: Double) -> Double { (position - neutralShare) / (1 - neutralShare) * 360 }

    static func position(for swatch: ColorSwatch) -> Double {
        swatch.isNeutral
            ? min(neutralShare - 0.001, max(0, (swatch.L - 0.1) / 0.85 * neutralShare))
            : neutralShare + (1 - neutralShare) * swatch.h / 360
    }

    /// The colour shown at a slider position — also the knob colour.
    static func color(at position: Double) -> NSColor {
        isNeutral(position)
            ? oklch(lightness(at: position), 0, 0)
            : oklch(0.72, 0.13, hue(at: position))
    }

    // MARK: - Matching

    /// How far apart in OKLab lightness an exact swatch search still matches.
    static let preciseLightness = 0.18

    /// A score above zero means the icon matches; higher is closer.
    static func score(_ swatches: [ColorSwatch], for query: ColorQuery) -> Double {
        switch query {
        case .free(let position):
            if isNeutral(position) {
                let target = lightness(at: position)
                let neutral = swatches.filter(\.isNeutral)
                guard neutral.reduce(0, { $0 + $1.weight }) >= 0.4 else { return 0 }
                return neutral.reduce(0) { total, s in
                    let d = abs(s.L - target)
                    return d <= 0.25 ? total + s.weight * (1 - d / 0.25) : total
                }
            }
            let target = hue(at: position)
            let s = swatches.reduce(0.0) { total, s in
                guard s.C >= 0.05 else { return total }
                let d = hueDistance(s.h, target)
                return d <= 40 ? total + s.weight * s.C * (1 - d / 40) : total
            }
            return s > 0.002 ? s : 0

        case .precise(let wanted):
            if wanted.isNeutral {
                // An icon with no colour, mostly this dark or light.
                guard accent(of: swatches) == nil,
                      let main = swatches.filter(\.isNeutral).max(by: { $0.weight < $1.weight }) else { return 0 }
                let d = abs(main.L - wanted.L)
                return d <= 0.12 ? 1 - d : 0
            }
            // Its most vivid colour is this hue, about as light. A dark icon
            // with a blue glyph counts as blue: the glyph is what anyone would
            // call its colour. Navy and sky blue are not the same swatch.
            guard let a = accent(of: swatches) else { return 0 }
            let d = hueDistance(a.h, wanted.h)
            let l = abs(a.L - wanted.L)
            guard d <= 14, l <= Self.preciseLightness else { return 0 }
            return 1.01 - (d / 14 + l / Self.preciseLightness) / 2
        }
    }

    /// The colours worth showing for one icon: look-alikes merged (a
    /// gradient's four steps of blue are one blue), biggest first.
    static func distinct(_ swatches: [ColorSwatch], limit: Int = 5) -> [ColorSwatch] {
        var kept: [ColorSwatch] = []
        for swatch in swatches.sorted(by: { $0.weight > $1.weight }) where swatch.weight >= 0.04 {
            if let k = kept.firstIndex(where: { difference($0, swatch) < 0.09 }) {
                kept[k].weight += swatch.weight
            } else {
                kept.append(swatch)
            }
        }
        return Array(kept.prefix(limit))
    }

    /// Straight-line distance in OKLab — about 0.02 is just noticeable.
    static func difference(_ a: ColorSwatch, _ b: ColorSwatch) -> Double {
        let ra = a.h * .pi / 180, rb = b.h * .pi / 180
        let da = a.C * cos(ra) - b.C * cos(rb)
        let db = a.C * sin(ra) - b.C * sin(rb)
        return (pow(a.L - b.L, 2) + da * da + db * db).squareRoot()
    }

    /// The colour that gives an icon its character: the most vivid one, not the
    /// biggest. Nil for an icon that is only black, grey or white.
    static func accent(of swatches: [ColorSwatch]) -> ColorSwatch? {
        swatches
            .filter { $0.C >= 0.06 && $0.weight >= 0.03 }
            .max { $0.C * $0.weight.squareRoot() < $1.C * $1.weight.squareRoot() }
    }

    static func hueDistance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(d, 360 - d)
    }

    // MARK: - Analysis

    /// Main colours of an image: k-means (k = 6) in OKLab on a 48 × 48 copy,
    /// transparent pixels ignored, clusters under 3% dropped.
    static func analyse(_ url: URL, k: Int = 6) -> [ColorSwatch] {
        // CGImageSource, not NSImage: this runs on several threads at once.
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return [] }
        let n = 48
        var buffer = [UInt8](repeating: 0, count: n * n * 4)
        guard let context = CGContext(
            data: &buffer, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))

        var points: [(lab: SIMD3<Double>, rgb: SIMD3<Double>)] = []
        for i in stride(from: 0, to: buffer.count, by: 4) {
            let alpha = Double(buffer[i + 3]) / 255
            guard alpha > 0.6 else { continue }
            let rgb = SIMD3(Double(buffer[i]), Double(buffer[i + 1]), Double(buffer[i + 2])) / 255 / alpha
            points.append((oklab(rgb), rgb))
        }
        guard points.count > 20 else { return [] }

        let byLightness = points.sorted { $0.lab.x < $1.lab.x }
        var centres = (0..<k).map { byLightness[($0 * (byLightness.count - 1)) / max(k - 1, 1)].lab }
        var assignment = [Int](repeating: 0, count: points.count)
        for _ in 0..<12 {
            for (i, p) in points.enumerated() {
                var best = 0, bestDistance = Double.infinity
                for (j, c) in centres.enumerated() {
                    let d = p.lab - c
                    let distance = (d * d).sum()
                    if distance < bestDistance { bestDistance = distance; best = j }
                }
                assignment[i] = best
            }
            for j in 0..<k {
                let members = points.indices.filter { assignment[$0] == j }
                guard !members.isEmpty else { continue }
                centres[j] = members.reduce(SIMD3<Double>()) { $0 + points[$1].lab } / Double(members.count)
            }
        }

        var swatches: [ColorSwatch] = []
        for j in 0..<k {
            let members = points.indices.filter { assignment[$0] == j }
            let weight = Double(members.count) / Double(points.count)
            guard weight >= 0.03 else { continue }
            let c = centres[j]
            var h = atan2(c.z, c.y) * 180 / .pi
            if h < 0 { h += 360 }
            let rgb = members.reduce(SIMD3<Double>()) { $0 + points[$1].rgb } / Double(members.count)
            swatches.append(ColorSwatch(
                L: c.x, C: (c.y * c.y + c.z * c.z).squareRoot(), h: h, weight: weight,
                hex: String(format: "#%02X%02X%02X", Int(min(rgb.x, 1) * 255), Int(min(rgb.y, 1) * 255), Int(min(rgb.z, 1) * 255))
            ))
        }
        return swatches.sorted { $0.weight > $1.weight }
    }

    // MARK: - Cache

    struct Entry: Codable {
        let revision: String
        let swatches: [ColorSwatch]
    }

    static let cacheURL: URL = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("com.akakika.iconzzz", isDirectory: true)
        .appendingPathComponent("color-index.json")

    static func loadCache() -> [String: Entry] {
        guard let data = try? Data(contentsOf: cacheURL) else { return [:] }
        return (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
    }

    static func saveCache(_ cache: [String: Entry]) {
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(cache).write(to: cacheURL, options: .atomic)
    }

    // MARK: - Colour maths

    private static func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }

    static func oklab(_ rgb: SIMD3<Double>) -> SIMD3<Double> {
        let r = linear(min(rgb.x, 1)), g = linear(min(rgb.y, 1)), b = linear(min(rgb.z, 1))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return SIMD3(
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    static func oklch(_ L: Double, _ C: Double, _ h: Double) -> NSColor {
        let rad = h * .pi / 180, a = C * cos(rad), b = C * sin(rad)
        let l = pow(L + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(L - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(L - 0.0894841775 * a - 1.2914855480 * b, 3)
        func encode(_ x: Double) -> Double {
            let v = max(0, min(1, x))
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        return NSColor(
            srgbRed: encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            green: encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            blue: encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
            alpha: 1
        )
    }
}
