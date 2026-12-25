import XCTest

/// The widget's links, delivered by iOS (5.100.0, ADR-293, F-215;
/// screens/widget.md §Deep links): each `noteletter://app/…` URL is opened
/// through the SYSTEM — the path a widget tap takes, through Info.plist's
/// `CFBundleURLTypes` and the app delegate into go_router — never by pushing
/// a route from inside the app, which is what every frame of the screens does.
///
/// Each link is opened from the home screen with the app in the background,
/// so the app coming forward is the link's doing; and once more COLD, with the
/// app not running at all, where the link arrives with the window's scene
/// (ios/Runner/SceneDelegate.swift) before Dart has drawn a frame. iOS asks
/// *Open in "NoteLetter"?* only when another app is in front; if it asks, the
/// test presses Open.
///
/// **Requires** the app installed against the emulator stack and signed in as
/// the seed reader (`tool/emu_alt.sh up`, `tool/seed_read_aloud.py`,
/// `tool/dev.sh ios --no-resident`, then a signed-in hold). With
/// `TEST_RUNNER_WIDGET_LINKS_DIR` set, each landing is written there as a PNG.
final class WidgetLinkTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        // A confirmation left by an earlier open would be the one pressed.
        let stale = springboard.buttons["Cancel"]
        if stale.exists { stale.tap() }
    }

    private func open(_ link: String, shot name: String, cold: Bool = false) throws {
        guard #available(iOS 16.4, *) else { throw XCTSkip("XCUIDevice.system.open is iOS 16.4+") }
        if cold {
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "the app did not stop")
        } else {
            // From the home screen, where a widget is tapped: the app goes to
            // the background first, so coming forward is the link's doing.
            if app.state != .runningForeground { app.activate() }
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "the app did not leave the screen")
        }
        XCUIDevice.shared.system.open(URL(string: link)!)
        // From the home screen iOS opens the app directly, as for a widget;
        // the confirmation appears only when another app is in front.
        let confirm = springboard.buttons["Open"]
        if confirm.waitForExistence(timeout: 3) { confirm.tap() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "\(link) did not bring the app forward")
        sleep(cold ? 8 : 5)
        if let dir = ProcessInfo.processInfo.environment["WIDGET_LINKS_DIR"] {
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("link-\(name).png"))
        }
    }

    /// On screen, not merely in the tree: a route under the top one keeps its
    /// labels, so a bare existence check reads the screen behind.
    private func shows(_ text: String) -> Bool {
        let hit = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        return hit.waitForExistence(timeout: 10) && hit.isHittable
    }

    func testSearchOpensWithTheFieldFocused() throws {
        try open("noteletter://app/search", shot: "search")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10),
                      "Search opened without its field focused (focus=1)")
    }

    /// With a letter open: a sheet stands over the page a link changes, and
    /// Search once came up beneath it, the keyboard over the letter.
    func testSearchOverAnOpenLetter() throws {
        try open("noteletter://app/letters/latest", shot: "before-search", cold: true)
        XCTAssertTrue(shows("All letters"), "no letter to open Search over")
        try open("noteletter://app/search", shot: "search-over-letter")
        XCTAssertTrue(shows("Try searching for"), "Search is not on the screen")
        XCTAssertFalse(app.buttons["All letters"].exists, "the letter is still open")
    }

    func testListenOpensTheLatestLetterWithItsPlayer() throws {
        try open("noteletter://app/letters/latest?listen=1", shot: "listen")
        XCTAssertTrue(shows("The letter, read aloud"), "no player at the head of the letter")
        XCTAssertTrue(shows("On Quiet Rooms"), "not the seed's latest letter")
    }

    func testTheBodyOpensTheLatestLetter() throws {
        // Cold: the app's one player keeps the letter an earlier test started,
        // and an opened letter it holds shows its player (kit §45).
        try open("noteletter://app/letters/latest", shot: "latest", cold: true)
        XCTAssertTrue(shows("All letters"), "not an opened letter")
        XCTAssertTrue(shows("On Quiet Rooms"), "not the seed's latest letter")
        XCTAssertFalse(shows("The letter, read aloud"), "a plain open started the player")
    }

    func testAPassageOpensTheReaderAtIt() throws {
        try open("noteletter://app/reader/seed-doc-pdf-complete?p=seed-chunk-pdf-0", shot: "passage")
        // The canonical seed's PDF (seed_letters.py only borrows a book's title
        // for the letter): its first passage, and the reader's way back to the
        // letter the passage came from.
        XCTAssertTrue(shows("operating budget"), "not the linked passage")
        XCTAssertTrue(shows("To letter"), "the reader was not opened from a letter's passage")
    }

    func testColdSearch() throws {
        try open("noteletter://app/search", shot: "cold-search", cold: true)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10),
                      "Search opened cold without its field focused (focus=1)")
    }

    func testColdListen() throws {
        try open("noteletter://app/letters/latest?listen=1", shot: "cold-listen", cold: true)
        XCTAssertTrue(shows("The letter, read aloud"), "no player at the head of the letter")
        XCTAssertTrue(shows("On Quiet Rooms"), "not the seed's latest letter")
    }

    func testColdPassage() throws {
        try open("noteletter://app/reader/seed-doc-pdf-complete?p=seed-chunk-pdf-0",
                 shot: "cold-passage", cold: true)
        XCTAssertTrue(shows("operating budget"), "not the linked passage")
    }
}
