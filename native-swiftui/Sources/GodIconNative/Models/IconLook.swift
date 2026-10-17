import AppKit
import Foundation

/// The three looks an Icon Composer icon is designed in, named as Icon
/// Composer names them. Default and Dark are also the app's light and dark
/// appearance; Mono sits on top of whichever is showing.
enum IconLook: String, CaseIterable, Identifiable {
    case standard = "Default"
    case dark = "Dark"
    case mono = "Mono"

    var id: String { rawValue }
}

/// Mono's versions, as System Settings › Appearance › Icon & widget style
/// offers them.
enum MonoStyle: String, CaseIterable, Identifiable {
    case tinted = "Tinted"
    case clear = "Clear"
    case clearDark = "Clear Dark"

    var id: String { rawValue }

    /// The ictool rendition to draw. Tinted follows the app's light/dark; Clear
    /// comes in a fixed light and a fixed dark.
    func rendition(isDark: Bool) -> String {
        switch self {
        case .tinted: isDark ? "TintedDark" : "TintedLight"
        case .clear: "ClearLight"
        case .clearDark: "ClearDark"
        }
    }
}

/// One place that decides what Space, the View menu and the Default / Dark /
/// Mono buttons do, so they can never disagree. State lives in UserDefaults,
/// where every @AppStorage reading it sees the change.
enum LookSwitcher {
    static let appearanceKey = "appearance"
    static let monoKey = "monoLook"
    static let monoStyleKey = "monoStyle"

    private static var defaults: UserDefaults { .standard }

    static var isMono: Bool { defaults.bool(forKey: monoKey) }

    static var monoStyle: MonoStyle {
        MonoStyle(rawValue: defaults.string(forKey: monoStyleKey) ?? "") ?? .tinted
    }

    static func current(isDark: Bool) -> IconLook {
        isMono ? .mono : (isDark ? .dark : .standard)
    }

    /// Where Space goes next. Icons with an Icon Composer document loop through
    /// all three looks; any other icon has no Mono, so it just flips light/dark.
    static func next(after look: IconLook, hasMono: Bool) -> IconLook {
        switch look {
        case .standard: .dark
        case .dark: hasMono ? .mono : .standard
        case .mono: .standard
        }
    }

    static func apply(_ look: IconLook) {
        switch look {
        case .standard:
            defaults.set(false, forKey: monoKey)
            defaults.set("light", forKey: appearanceKey)
        case .dark:
            defaults.set(false, forKey: monoKey)
            defaults.set("dark", forKey: appearanceKey)
        case .mono:
            // Mono keeps whatever light/dark is showing; Tinted follows it.
            defaults.set(true, forKey: monoKey)
        }
    }

    /// What Space does.
    static func advance(isDark: Bool, hasMono: Bool) {
        apply(next(after: current(isDark: isDark), hasMono: hasMono))
    }

    /// True when the app is currently drawn dark, including when it follows
    /// the system.
    @MainActor
    static var isDarkNow: Bool {
        switch defaults.string(forKey: appearanceKey) {
        case "dark": true
        case "light": false
        default: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }
}
