import Foundation
import Testing
@testable import GodIconNative

/// 0.9.0 moved Appearance into General and the Mono tint into the Icon
/// Composer tab. Kika's choices from 0.8 live under these keys; renaming one
/// would quietly reset her setting on update.
@Suite(.serialized)
struct SettingsKeysTests {
    private let keys = ["monoTintChoice", "monoTintValue", "monoTintTag", "appearance"]

    /// Runs `body` with the four keys set to `values`, then puts back what was there.
    private func withStored(_ values: [String: Any], _ body: () throws -> Void) rethrows {
        let defaults = UserDefaults.standard
        let saved = keys.map { ($0, defaults.object(forKey: $0)) }
        defer { for (key, value) in saved { defaults.set(value, forKey: key) } }
        for key in keys { defaults.removeObject(forKey: key) }
        for (key, value) in values { defaults.set(value, forKey: key) }
        try body()
    }

    @Test func theKeysKeepTheirNames() {
        #expect(MonoTint.choiceKey == "monoTintChoice")
        #expect(MonoTint.customValueKey == "monoTintValue")
        #expect(MonoTint.tagKey == "monoTintTag")
        #expect(LookSwitcher.appearanceKey == "appearance")
    }

    @Test func aCustomTintFromBeforeTheMoveStillApplies() {
        withStored(["monoTintChoice": "custom", "monoTintValue": 0.3]) {
            #expect(MonoTint.choice == .custom)
            #expect(MonoTint.resolve() == MonoTint.Resolved(value: 0.3, isGraphite: false))
            MonoTint.refresh()
            #expect(UserDefaults.standard.string(forKey: "monoTintTag") == "tint0.300")
        }
    }

    @Test func graphiteFromBeforeTheMoveStillApplies() {
        withStored(["monoTintChoice": "graphite"]) {
            #expect(MonoTint.resolve().isGraphite)
        }
    }

    @Test @MainActor func aPinnedAppearanceStillApplies() {
        withStored(["appearance": "dark"]) {
            #expect(LookSwitcher.isDarkNow)
        }
        withStored(["appearance": "light"]) {
            #expect(!LookSwitcher.isDarkNow)
        }
    }
}
