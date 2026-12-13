import Foundation
import Testing
@testable import GodIconNative

/// Apple's icon shape (0.9.0): the default Round is the macOS 26 shape,
/// measured from the icons the system draws; the shape before macOS 26 stays
/// reachable as a second stop; crops at the old default follow, once.
struct RoundnessTests {
    @Test func theDefaultIsTheMeasuredMacOS26Shape() {
        #expect(CropSettings.appleRoundness == 0.26)
        #expect(CropSettings().roundness == CropSettings.appleRoundness)
        #expect(CropSettings.default.roundness == CropSettings.appleRoundness)
        #expect(CropSettings.default.isDefault)
    }

    @Test func bothAppleShapesSitInsideTheSlider() {
        #expect(CropSettings.appleShapes.count == 2)
        for shape in CropSettings.appleShapes {
            #expect(CropSettings.roundnessRange.contains(shape.value), "\(shape.label)")
        }
        #expect(abs(CropSettings.macOS15Roundness - 0.225) < 0.0005)
    }

    private func decode(_ json: String) throws -> IconMetadata {
        try JSONDecoder().decode(IconMetadata.self, from: Data(json.utf8))
    }

    @Test func cropsAtTheOldDefaultFollowTheNewOne() throws {
        let old = CropSettings.macOS15Roundness
        let metadata = try decode("""
        {"names":{},"crops":{
          "plain":  {"zoom":1,"offsetX":0,"offsetY":0,"roundness":\(old)},
          "zoomed": {"zoom":1.4,"offsetX":12,"offsetY":0,"roundness":\(old)},
          "own":    {"zoom":1,"offsetX":0,"offsetY":0,"roundness":0.15}
        }}
        """)
        #expect(metadata.crops["plain"] == nil) // nothing left to store
        #expect(metadata.crops["zoomed"]?.roundness == CropSettings.appleRoundness)
        #expect(metadata.crops["zoomed"]?.zoom == 1.4)
        #expect(metadata.crops["own"]?.roundness == 0.15) // chosen by hand: kept
    }

    @Test func theMoveHappensOnceSoTheOldStopCanBeChosenLater() throws {
        var metadata = IconMetadata.empty
        metadata.crops["retro"] = CropSettings(zoom: 1, offsetX: 0, offsetY: 0, roundness: CropSettings.macOS15Roundness)
        let data = try JSONEncoder().encode(metadata)
        let again = try JSONDecoder().decode(IconMetadata.self, from: data)
        #expect(again.crops["retro"]?.roundness == CropSettings.macOS15Roundness)
        #expect(again.extras["roundDefault"] == nil) // a known key, not an extra
    }
}
