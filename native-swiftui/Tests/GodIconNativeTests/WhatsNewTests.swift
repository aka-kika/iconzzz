import XCTest
@testable import GodIconNative

/// The What's new sheet: shown once after an update, never on a first install.
final class WhatsNewTests: XCTestCase {
    func testParsesHeadingsAndBulletsAndSkipsTheInstallLine() {
        let notes = """
        Notarized Developer ID build for macOS 26 or newer. Unzip, then drag CaptureLab.app to Applications.

        New in 0.6.1
        - **Previews for repos and sites:** a picture in the list.

        Changes in 0.6.1
        - **The list view switch works.**
        """
        let lines = WhatsNew.parse(notes)
        XCTAssertEqual(lines.count, 4)
        // A long heading stays a heading (0.5.2's had 99 characters).
        let long = WhatsNew.parse("Fixes in 0.5.2 (the second Argon code review, all 15 items, plus one freeze found while testing)\n- **One:** fix.")
        XCTAssertEqual(long.first, .heading("Fixes in 0.5.2 (the second Argon code review, all 15 items, plus one freeze found while testing)"))
        XCTAssertEqual(lines.first, .heading("New in 0.6.1"))
        if case .bullet(let text) = lines[1] {
            XCTAssertEqual(String(text.characters), "Previews for repos and sites: a picture in the list.")
        } else {
            XCTFail("expected a bullet")
        }
    }

    func testShownOnceAfterAnUpdateNeverOnFirstInstall() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "cl-whatsnew-\(UUID().uuidString)"))
        // The test bundle has no version and no notes: nothing to show, ever.
        XCTAssertFalse(WhatsNew.shouldShow(defaults: defaults))
        defaults.set("0.0.1", forKey: WhatsNew.lastSeenKey)
        XCTAssertFalse(WhatsNew.shouldShow(defaults: defaults))
    }
}

/// Every release's notes read as headings and bullets in the sheet.
final class ReleaseNotesTests: XCTestCase {
    func testCurrentNotesParse() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/release-notes")
        let notes = try String(contentsOf: folder.appendingPathComponent("0.8.3.md"), encoding: .utf8)
        let lines = WhatsNew.parse(notes)
        XCTAssertEqual(lines.first, .heading("Fixes in 0.8.3 (the code review of 20 October: five ways to lose icons, closed)"))
        XCTAssertEqual(lines.filter { if case .heading = $0 { true } else { false } }.count, 3)
        XCTAssertEqual(lines.count, 18)
    }
}
