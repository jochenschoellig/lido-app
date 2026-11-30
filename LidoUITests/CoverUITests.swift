import XCTest

/// The pool cover (M5) with demo data only: nothing is ever sent to a real controller.
/// The summer demo starts with "open" as the last button pressed, the winter demo with "close". Run on the iPhone 18 Pro simulator.
final class CoverUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ scenario: String) {
        app.launchArguments = ["-demoScenario", scenario, "-coverTravel", "4"] + XCUIApplication.german
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            usleep(200_000)
        }
        return condition()
    }

    private func openCard() {
        let tile = element("tile.cover")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.tap()
        XCTAssertTrue(element("cover.state").waitForExistence(timeout: 3))
    }

    private var state: String { element("cover.state").label }

    func testClosingNeedsHolding() {
        launch("summer")
        openCard()
        XCTAssertEqual(state, "Offen")
        XCTAssertEqual(element("cover.detail").label, "Zeitpunkt unbekannt")
        XCTAssertTrue(element("cover.open").isEnabled, "the end position is never reported")

        // A tap or a short press does nothing.
        let close = element("cover.close")
        close.tap()
        close.press(forDuration: 0.8)
        usleep(1_000_000)
        XCTAssertEqual(state, "Offen")

        // Holding long enough closes; after the estimated travel time the cover is closed.
        close.press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(3) { self.state == "Schließt …" }, state)
        XCTAssertTrue(element("cover.stop").exists)
        XCTAssertTrue(waitUntil(10) { self.state == "Geschlossen" }, state)
        XCTAssertTrue(element("cover.detail").label.hasPrefix("seit "), element("cover.detail").label)
    }

    /// Stopping sends the same direction again; the cover is then partly open.
    func testStopWorksWithOneTap() {
        launch("winter")
        openCard()
        XCTAssertEqual(state, "Geschlossen")
        element("cover.open").press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(3) { self.state == "Öffnet …" }, state)

        let stop = element("cover.stop")
        XCTAssertTrue(stop.waitForExistence(timeout: 2))
        stop.tap()
        XCTAssertTrue(waitUntil(3) { self.state == "Teilweise offen" }, state)
        XCTAssertFalse(stop.exists)
        XCTAssertTrue(element("cover.open").isEnabled)
        XCTAssertTrue(element("cover.close").isEnabled)
    }

    /// A press from another device counts like one from this app: the same direction while it moves stops it.
    /// The stop button is only offered for this app's own movement.
    func testPressFromAnotherDeviceStopsTheMovement() {
        app.launchArguments = ["-demoScenario", "winter", "-coverTravel", "30", "-coverOtherDevice", "8"]
            + XCUIApplication.german
        app.launch()
        openCard()
        element("cover.open").press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(3) { self.state == "Öffnet …" }, state)
        XCTAssertTrue(waitUntil(10) { self.state == "Teilweise offen" }, state)
        XCTAssertFalse(element("cover.stop").exists)
    }
}
