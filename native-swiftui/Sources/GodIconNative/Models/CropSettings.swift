import Foundation

struct CropSettings: Equatable, Codable {
    var zoom: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0
    var roundness: Double = CropSettings.appleRoundness

    /// Apple's icon shape on macOS 26 and later: a continuous corner radius of
    /// 0.26 of the icon body (214 px on the 824 px body of a 1024 px icon).
    /// Measured 2026-12-12 on macOS 27.0 and 27.3: the icons the system
    /// draws for Notes, Reminders, Music, Maps and Calendar
    /// (`NSWorkspace.icon(forFile:)` at 1024 px, solid body 824 x 824) fit a
    /// SwiftUI continuous rounded rectangle best at 0.2600, searched in steps of
    /// 0.0005: 146 pixels of a million off, the same for all five. Circular
    /// corners fit worse. (The old .icns files inside app bundles still carry
    /// the shape before macOS 26.)
    ///
    /// iconzzz crops full-bleed — the artwork fills the whole canvas instead of
    /// sitting on an 824 pt plate — so the same ratio applies to the canvas.
    static let appleRoundness = 0.26

    /// Apple's icon grid before macOS 26: a 185.4 pt continuous radius on the
    /// 824 pt body (0.225). Icons made for macOS 15 and earlier still want it,
    /// so the Round slider keeps it as a second stop.
    static let macOS15Roundness = 185.4 / 824.0

    /// The two Apple shapes, as stops on the Round slider and in its menu.
    static let appleShapes: [(label: String, value: Double)] = [
        ("macOS 26 and later", appleRoundness),
        ("macOS 15 and earlier", macOS15Roundness),
    ]

    /// The slider range. Both Apple shapes sit inside it.
    static let roundnessRange = 0.08...0.34

    static let `default` = CropSettings()

    /// Close enough to the defaults that there is nothing worth storing.
    var isDefault: Bool {
        abs(zoom - 1) < 0.0005
            && abs(offsetX) < 0.5
            && abs(offsetY) < 0.5
            && abs(roundness - Self.appleRoundness) < 0.0005
    }

    /// A fresh crop for an icon: pan and zoom reset, roundness carried over.
    /// Pan and zoom are baked into the saved PNG, so they must start clean;
    /// roundness is a property of the icon and should survive.
    static func fresh(roundness: Double) -> CropSettings {
        CropSettings(zoom: 1, offsetX: 0, offsetY: 0, roundness: roundness)
    }
}
