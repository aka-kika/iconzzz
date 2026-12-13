import Testing
@testable import GodIconNative

/// The three states the Apple Intelligence controls follow (0.9.0): never on
/// this Mac (hidden), not yet (greyed, with the reason), ready (live).
struct AIAvailabilityTests {
    @Test func aMacThatCanNeverRunItHidesTheControls() {
        let never = RenameSuggestionService.Availability.unsupported
        #expect(!never.isPossible)
        #expect(!never.isReady)
        #expect(never.explanation != nil) // Settings and About still say why
    }

    @Test func notYetGreysThemWithTheReason() {
        let notYet = RenameSuggestionService.Availability.unavailable("Turn Apple Intelligence on in System Settings.")
        #expect(notYet.isPossible)
        #expect(!notYet.isReady)
        #expect(notYet.explanation == "Turn Apple Intelligence on in System Settings.")
    }

    @Test func readyShowsThemLive() {
        let ready = RenameSuggestionService.Availability.ready
        #expect(ready.isPossible)
        #expect(ready.isReady)
        #expect(ready.explanation == nil)
    }
}
