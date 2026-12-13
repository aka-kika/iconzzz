import AppKit

/// The colour of Mono › Tinted. By default it follows the Mac — System
/// Settings › Appearance › Icon & widget style › Tinted — so the preview
/// matches the Dock. Settings › Icon Composer can pin Graphite or a colour instead.
///
/// `ictool` takes the tint as `--tint-color` 0…1 around its own colour wheel
/// plus `--tint-strength`; it cannot make grey (strength 0 still leaves some
/// colour), so Graphite is rendered faintly and then desaturated here.
enum MonoTint {
    enum Choice: String, CaseIterable, Identifiable {
        case mac, graphite, custom
        var id: String { rawValue }
        var title: String {
            switch self {
            case .mac: "Same as the Mac"
            case .graphite: "Graphite"
            case .custom: "Colour"
            }
        }
    }

    static let choiceKey = "monoTintChoice"
    /// ictool's 0…1 tint value for `.custom`.
    static let customValueKey = "monoTintValue"
    /// Changes whenever the effective tint does; views include it in their
    /// render keys so the Tinted previews redraw.
    static let tagKey = "monoTintTag"

    /// What ictool gets for a Tinted rendition.
    struct Resolved: Equatable {
        /// nil: ictool's own default.
        var value: Double?
        var isGraphite: Bool

        var tag: String {
            if isGraphite { return "graphite" }
            if let value { return "tint" + String(format: "%.3f", value) }
            return "default"
        }

        var arguments: [String] {
            if isGraphite { return ["--tint-color", "0.5", "--tint-strength", "0"] }
            if let value { return ["--tint-color", String(format: "%.3f", value)] }
            return []
        }
    }

    static var choice: Choice {
        Choice(rawValue: UserDefaults.standard.string(forKey: choiceKey) ?? "") ?? .mac
    }

    static func resolve() -> Resolved {
        switch choice {
        case .graphite:
            return Resolved(value: nil, isGraphite: true)
        case .custom:
            let stored = UserDefaults.standard.object(forKey: customValueKey) as? Double
            return Resolved(value: stored ?? 0.62, isGraphite: false)
        case .mac:
            return macTint()
        }
    }

    /// Stores the current tag, so views watching it redraw. Call after a
    /// settings change and when the app comes back to the front (the Mac
    /// setting may have changed meanwhile).
    static func refresh() {
        let tag = resolve().tag
        if UserDefaults.standard.string(forKey: tagKey) != tag {
            UserDefaults.standard.set(tag, forKey: tagKey)
        }
    }

    // MARK: - The Mac's setting

    /// The name the Mac stores (`Graphite`, `Blue`, … or `Other`), nil when
    /// Tinted has never been set up.
    static var macTintName: String? {
        UserDefaults.standard.string(forKey: "AppleIconAppearanceTintColor")
    }

    static func macTint() -> Resolved {
        guard let name = macTintName else { return Resolved(value: nil, isGraphite: false) }
        if name == "Graphite" { return Resolved(value: nil, isGraphite: true) }
        guard let color = macColor(named: name) else { return Resolved(value: nil, isGraphite: false) }
        return Resolved(value: value(for: color), isGraphite: false)
    }

    private static func macColor(named name: String) -> NSColor? {
        switch name {
        case "Red": return .systemRed
        case "Orange": return .systemOrange
        case "Yellow": return .systemYellow
        case "Green": return .systemGreen
        case "Blue": return .systemBlue
        case "Purple": return .systemPurple
        case "Pink": return .systemPink
        case "Other": return customMacColor()
        default: return nil
        }
    }

    /// A picked colour is stored next to the name, as "r g b [a]".
    private static func customMacColor() -> NSColor? {
        for key in ["AppleIconAppearanceCustomTintColor", "AppleIconAppearanceTintColorCustom", "AppleIconAppearanceOtherTintColor"] {
            guard let text = UserDefaults.standard.string(forKey: key) else { continue }
            let parts = text.split(separator: " ").compactMap { Double($0) }
            if parts.count >= 3 {
                return NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)
            }
        }
        return nil
    }

    // MARK: - ictool's colour wheel

    /// Measured: the hue (HSB degrees) ictool renders for tint values 0, 0.02,
    /// … 0.98. Its wheel is not evenly spaced — greens and blues are squeezed.
    private static let wheel: [Double] = [
        4, 7, 11, 13, 16, 20, 22, 25, 29, 31, 33, 35, 36, 39, 41, 43, 45, 48, 53, 59,
        68, 76, 84, 93, 103, 113, 135, 156, 175, 193, 205, 216, 225, 234, 238, 240, 243, 247, 250, 255,
        259, 264, 270, 278, 290, 310, 327, 340, 351, 359,
    ]

    /// The ictool value that renders closest to this colour's hue.
    static func value(for color: NSColor) -> Double {
        let hue = (color.usingColorSpace(.sRGB)?.hueComponent ?? 0) * 360
        return value(forHue: hue)
    }

    static func value(forHue hue: Double) -> Double {
        if hue <= wheel[0] { return 0 }
        for i in 1..<wheel.count where hue <= wheel[i] {
            let t = (hue - wheel[i - 1]) / (wheel[i] - wheel[i - 1])
            return (Double(i - 1) + t) * 0.02
        }
        return 0.98
    }

    /// Roughly what a tint value looks like, for the Settings slider.
    static func displayColor(for value: Double) -> NSColor {
        let position = min(max(value, 0), 0.98) / 0.02
        let i = Int(position), t = position - Double(i)
        let hue = i + 1 < wheel.count ? wheel[i] + (wheel[i + 1] - wheel[i]) * t : wheel[i]
        return NSColor(hue: hue / 360, saturation: 0.45, brightness: 0.88, alpha: 1)
    }

    // MARK: - Graphite

    /// Takes the last trace of colour out of a faint tinted render.
    static func desaturate(pngAt url: URL) throws {
        guard let image = CIImage(contentsOf: url) else { return }
        let filter = CIFilter(name: "CIColorControls")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(0, forKey: kCIInputSaturationKey)
        guard let output = filter.outputImage else { return }
        let context = CIContext()
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let data = context.pngRepresentation(of: output, format: .RGBA8, colorSpace: space) else { return }
        try data.write(to: url, options: .atomic)
    }
}
