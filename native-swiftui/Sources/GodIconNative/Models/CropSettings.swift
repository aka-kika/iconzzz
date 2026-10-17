import Foundation

struct CropSettings: Equatable, Codable {
    var zoom: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0
    var roundness: Double = CropSettings.appleHIGRoundness

    /// Apple's icon grid: a 185.4 pt continuous corner radius on the 824 pt icon
    /// body of the 1024 pt canvas. Verified against the macOS 27 system icons
    /// (Notes, Reminders, Maps, Music), whose alpha masks best-fit a continuous
    /// radius of 0.218–0.221 of the body width.
    ///
    /// iconzzz crops full-bleed — the artwork fills the whole canvas instead of
    /// sitting on an 824 pt plate — so the same ratio applies to the canvas.
    static let appleHIGRoundness = 185.4 / 824.0

    /// The slider range. The HIG value sits comfortably inside it.
    static let roundnessRange = 0.08...0.34

    static let `default` = CropSettings()

    /// Close enough to the defaults that there is nothing worth storing.
    var isDefault: Bool {
        abs(zoom - 1) < 0.0005
            && abs(offsetX) < 0.5
            && abs(offsetY) < 0.5
            && abs(roundness - Self.appleHIGRoundness) < 0.0005
    }

    /// A fresh crop for an icon: pan and zoom reset, roundness carried over.
    /// Pan and zoom are baked into the saved PNG, so they must start clean;
    /// roundness is a property of the icon and should survive.
    static func fresh(roundness: Double) -> CropSettings {
        CropSettings(zoom: 1, offsetX: 0, offsetY: 0, roundness: roundness)
    }
}
