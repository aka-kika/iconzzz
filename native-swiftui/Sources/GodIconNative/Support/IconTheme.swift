import AppKit
import SwiftUI

/// The Design Ops Manual's default theme, Linen & Ink, light and dark (Kika,
/// 2026-12-12), with its blue-grey accent in place of the system blue. Six
/// colours per side; the rest is the ink over the paper at the manual's mixes.
/// Values from the manual's colors-themes tab, as in the Ops Manual app
/// (OpsTheme.swift) and reshelf (ShelfTheme.swift).
///
/// Icons are the one thing never shown on the warm paper: the grid, the big
/// preview, the crop view and the colour dots sit on `iconGround`, a plain
/// neutral grey, so an icon's own colours are not tinted by the paper.
enum IconTheme {
    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private static func pairNS(light: UInt32, dark: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { NSColor(hex: isDark($0) ? dark : light).withAlphaComponent(alpha) }
    }

    private static func pair(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: pairNS(light: light, dark: dark))
    }

    /// The ink over the paper at `amount`, as one solid colour (the manual's mixes).
    private static func mix(_ amount: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            let dark = isDark(appearance)
            let paper = NSColor(hex: dark ? 0x1E1F22 : 0xF0EEE9)
            let ink = NSColor(hex: dark ? 0xE6E4DF : 0x2B2B2E)
            return paper.blended(withFraction: amount, of: ink) ?? paper
        }
    }

    // MARK: The six colours

    static let nsPaper = pairNS(light: 0xF0EEE9, dark: 0x1E1F22)
    static let paper = Color(nsColor: nsPaper)
    static let ink = pair(light: 0x2B2B2E, dark: 0xE6E4DF)
    /// Bars, rings, filled marks, the picked look, the slider tracks.
    static let accent = pair(light: 0x7FA8C9, dark: 0x9CC1DC)
    /// Text in the accent, readable on the paper; also the fill of the one
    /// prominent button, so its label stays readable (white on the light
    /// accent is 2.4 : 1; on the link it is 6 : 1).
    static let link = pair(light: 0x3A6A91, dark: 0x9CC1DC)
    /// Labels on a link-filled button.
    static let onAccent = pair(light: 0xFFFFFF, dark: 0x1E1F22)

    // MARK: Mixes

    /// The sidebar: the ink over the paper at 0.04.
    static let sidebar = Color(nsColor: mix(0.04))
    /// Every divider and hairline: 0.14.
    static let line = Color(nsColor: mix(0.14))
    /// Body and row text: the ink at 0.85, never pure white.
    static let text = Color(nsColor: pairNS(light: 0x2B2B2E, dark: 0xE6E4DF, alpha: 0.85))
    static let muted = Color(nsColor: pairNS(light: 0x2B2B2E, dark: 0xE6E4DF, alpha: 0.74))
    /// The quietest text; a step stronger on the light paper.
    static let faint = Color(nsColor: NSColor(name: nil) { appearance in
        let dark = isDark(appearance)
        return NSColor(hex: dark ? 0xE6E4DF : 0x2B2B2E).withAlphaComponent(dark ? 0.46 : 0.54)
    })
    /// Soft fills: a row under the pointer, a quiet plate.
    static let soft = Color(nsColor: pairNS(light: 0x2B2B2E, dark: 0xE6E4DF, alpha: 0.06))
    /// A picked row or tile: the accent at the manual's selection mix.
    static let selection = accent.opacity(0.3)

    // MARK: Where icons sit

    /// A plain neutral grey, no warm or blue cast, close to the paper's
    /// lightness: the grid's ground, the preview's and the crop view's.
    static let nsIconGround = pairNS(light: 0xF2F2F2, dark: 0x1F1F1F)
    static let iconGround = Color(nsColor: nsIconGround)
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// The one prominent button (Save): the link colour with the manual's onAccent
/// label, rounded like the system's large button.
struct ProminentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(IconTheme.onAccent)
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .background(
                Capsule().fill(IconTheme.link.opacity(configuration.isPressed ? 0.82 : 1))
            )
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Capsule())
    }
}

/// The quiet partner of the prominent button (Close beside Save): the same
/// capsule and size, the soft ink mix for ground, the ink for the label.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(IconTheme.ink)
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .background(
                Capsule().fill(IconTheme.ink.opacity(configuration.isPressed ? 0.12 : 0.06)) // color.soft
            )
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Capsule())
    }
}

/// Puts the paper behind a whole window (Settings, About), title bar included.
struct WindowPaper: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { Self.configure(view.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        Self.configure(view.window)
    }

    /// As the Ops Manual's Settings window: a see-through title bar with no
    /// line under it, so the tab strip sits on the paper too.
    @MainActor static func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.backgroundColor = IconTheme.nsPaper
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
    }
}
